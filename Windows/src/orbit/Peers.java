package orbit;

import java.util.*;
import java.util.concurrent.*;
import java.util.function.*;
import static orbit.PeerWire.*;

/** All methods run on one event loop. The renderer gets only immutable snapshots. */
final class Peers {
    record ServiceTime(long opened,long message){
        static final ServiceTime NONE=new ServiceTime(0,0);
        boolean fresh(){return opened>0&&message>opened;}
    }
    interface Relay {
        void listen(Set<String> routes,BiConsumer<String,String> receive,Consumer<Boolean> online);
        default boolean canPost(){return true;}
        default ServiceTime serviceTime(){return ServiceTime.NONE;}
        default boolean reconnected(){return false;}
        default void resume(long boundary){}
        CompletableFuture<Boolean> post(String topic,String message);
    }
    record Person(UUID id,String name,boolean sharing,int state,boolean approved,int outgoing,
                  long acknowledged,boolean sendFailed) {
        Person(UUID id,String name,boolean sharing,int state){this(id,name,sharing,state,sharing,CLEAR,0,false);}
    }
    record View(List<Person> friends,String invitation,String code,boolean issuer,long end,
                boolean online,String notice,int remaining,boolean unavailable,boolean reconnected,
                boolean unsaved){
        int allowed(){return (int)friends.stream().filter(Person::sharing).count();}
    }
    private static final class Contact {
        final UUID id;
        final String alias;
        final byte[] key;
        final boolean issuer;
        final Channel in,out;
        boolean sharing,approved;
        // The most recently acknowledged state is separate from a pending request.
        long seen,sent,liveUntil,revision,retryAt;
        // Volatile receive context. Only the original replay cursor is saved.
        long activeAt,serviceSecond;
        void disconnected(){
            incoming=CLEAR;activeAt=0;serviceSecond=0;
        }
        void receive(Frame frame,ServiceTime time,boolean visible){
            seen=frame.at();
            if(frame.kind()==CLEAR||!visible){
                incoming=CLEAR;activeAt=0;
                if(time.fresh())serviceSecond=Math.max(serviceSecond,time.message());
                return;
            }
            // A late older event cannot erase a newer confirmed state, move
            // its expiry forward, or override a verified withdrawal.
            if(time.message()>0&&time.message()<serviceSecond)return;
            if(!time.fresh()){
                incoming=CLEAR;activeAt=0;return;
            }
            serviceSecond=time.message();incoming=frame.kind();activeAt=frame.at();
        }
        int incoming=CLEAR,outgoing=CLEAR,inFlight,retryKind;
        Contact(UUID id,String alias,byte[] key,boolean issuer)throws Exception {
            this.id=id;this.alias=clean(alias);this.key=key;this.issuer=issuer;
            in=new Channel(key,issuer?"ba":"ab");out=new Channel(key,issuer?"ab":"ba");
        }
    }
    private static final class Pending {
        final byte[] t;
        final Exchange pair;
        final boolean issuer;
        final Channel join;
        byte[] shared;
        Channel in,out;
        String check="";
        String alias;
        boolean confirming,requested;
        Pending(byte[] ticket,String name,long now)throws Exception{
            pair=new Exchange();issuer=ticket==null;
            t=issuer?pair.invite(now):ticket;
            join=new Channel(t,"join");
            if(!issuer){alias=clean(name);match(Arrays.copyOfRange(t,20,52));}
        }
        void match(byte[] other)throws Exception{
            shared=pair.agreement(t,other);
            check=code(shared);in=new Channel(shared,issuer?"ba":"ab");out=new Channel(shared,issuer?"ab":"ba");
        }
    }
    static final String LOCAL_REMOVAL="Son durum karşı tarafta kısa süre görünebilir.";
    static final String PAUSED="Kayıt yapılamıyor.\nPaylaşım, kayıt düzelene kadar herkes için durdu.";
    static final String WITHHELD="Paylaşım durdu. Değişiklik henüz kaydedilemedi, yeniden deneniyor.\n"+
        "Orbit kapansa bile paylaşım kapalı kalır.";
    static final String EXPOSED="Paylaşım durdu ama disk hiçbir kaydı kabul etmiyor.\n"+
        "Boş alanı kontrol et ve Orbit’i açık tut.\nŞimdi kapanırsa eski izin geri gelebilir.";
    static final String RESTORED="Orbit son değişikliği kaydedemeden kapandı.\n"+
        "Paylaşım herkes için kapalı. Kişileri kontrol et, istediğine yeniden aç.";
    private static final long LIFETIME=300_000L;
    private final List<Contact> people=new ArrayList<>();
    private final List<Long> attempts=new ArrayList<>();
    private final PeerStore store;
    private final Relay relay;
    private final LongSupplier clock;
    private final Consumer<View> render;
    private final Set<CompletableFuture<Boolean>> pendingPosts=new HashSet<>();
    private Pending pending;
    private String notice="";
    private int state=CLEAR;
    private boolean online,failed,closing,protectedSession;
    // Memory is ahead of the pair file. Withdrawals still leave at once, but no
    // status does: a permission in the file must not outlive its withdrawal.
    private boolean unsaved,withheld,exposed,restored;
    private Set<UUID> stored=Set.of();
    private int saveWait,saveStep;
    private Set<UUID> permitted(){
        var ids=new HashSet<UUID>();
        for(Contact c:people)if(c.sharing)ids.add(c.id);
        return ids;
    }
    private long reconnectUntil,sampledAt,validUntil;
    // The UI samples at one-second intervals. An unattended gap cannot be
    // treated as a new sample when a socket reconnects or consent changes.
    private boolean current(long now){
        return state!=CLEAR&&now>=sampledAt&&now-sampledAt<=5000&&now<validUntil;
    }
    private long last;
    private View previous;
    Peers(PeerStore store,Relay relay,LongSupplier clock,Consumer<View> render) {
        this.store=store;this.relay=relay;this.clock=clock;this.render=render;
        try{
            withheld=store.withheld();
            Properties saved=store.read();
            last=Long.parseLong(saved.getProperty("last","0"));
            for(String t:saved.getProperty("use","").split(","))if(!t.isBlank())attempts.add(Long.parseLong(t));
            if(attempts.size()>220)throw new IllegalArgumentException();
            for(String id:saved.getProperty("list","").split(","))if(!id.isBlank()){
                if(people.size()==3)throw new IllegalArgumentException();
                Contact p=new Contact(UUID.fromString(id),saved.getProperty(id+".alias"),
                    store.unwrap(saved.getProperty(id+".key")),Boolean.parseBoolean(saved.getProperty(id+".issuer")));
                p.sharing=Boolean.parseBoolean(saved.getProperty(id+".share"));
                p.approved=p.sharing||Boolean.parseBoolean(saved.getProperty(id+".approved"));
                // The mark does not say who was withdrawn. A missing permission can be given again.
                if(withheld)p.sharing=false;
                p.seen=Long.parseLong(saved.getProperty(id+".seen","0"));
                p.liveUntil=Math.min(clock.getAsLong()+LIFETIME,Long.parseLong(saved.getProperty(id+".until","0")));
                people.add(p);
            }
            stored=permitted();
            settle(clock.getAsLong());
            if(withheld){restored=true;save();}
        }catch(Exception error){people.clear();block();}
        subscribe();update();
    }
    /** Times taken while the clock stood far ahead would silence both directions until that
        day. Nothing valid is more than 30 seconds ahead, so start again from the clock. */
    private void settle(long now){
        long limit=now+30_000L;
        if(last>limit)last=now;
        // Used messages still count for one more day.
        attempts.replaceAll(t->t>limit?now:t);
        if(reconnectUntil>limit)reconnectUntil=0;
        for(Contact c:people){
            if(c.seen>limit)c.seen=now;
            if(c.activeAt>limit){c.incoming=CLEAR;c.activeAt=0;}
            if(c.sent>limit){c.sent=0;c.outgoing=CLEAR;}
            if(c.retryAt>limit+60_000L)c.retryAt=now;
            c.liveUntil=Math.min(c.liveUntil,limit+LIFETIME);
        }
    }
    private void block(){
        failed=true;
        notice="Yerel kayıt açılamadı. Paylaşım durdu.";
        relay.listen(Set.of(),this::receive,this::connection);
    }
    private boolean save(){
        if(failed)return false;
        try{
            Properties p=new Properties();
            p.setProperty("use",String.join(",",attempts.stream().map(String::valueOf).toList()));
            p.setProperty("last",Long.toString(last));
            p.setProperty("list",String.join(",",people.stream().map(c->c.id.toString()).toList()));
            for(Contact c:people){
                p.setProperty(c.id+".alias",c.alias);
                p.setProperty(c.id+".key",store.wrap(c.key));
                p.setProperty(c.id+".issuer",String.valueOf(c.issuer));
                p.setProperty(c.id+".share",String.valueOf(c.sharing));
                p.setProperty(c.id+".approved",String.valueOf(c.approved));
                p.setProperty(c.id+".seen",String.valueOf(c.seen));
                if(c.liveUntil>0)p.setProperty(c.id+".until",Long.toString(c.liveUntil));
            }
            store.write(p);
            stored=permitted();unsaved=withheld=exposed=false;
            return true;
        }catch(Exception error){
            boolean revoked=withheld||exposed||!permitted().containsAll(stored);
            withheld=revoked&&store.withhold();
            exposed=revoked&&!withheld;
            if(!unsaved){unsaved=true;saveStep=1;saveWait=1;}
            update();return false;
        }
    }
    static String clean(String value){
        String name=value.strip();
        if(name.isEmpty()||name.codePointCount(0,name.length())>28||name.codePoints().anyMatch(Character::isISOControl))
            throw new IllegalArgumentException();
        return name;
    }
    private void subscribe(){
        var routes=new LinkedHashSet<String>();
        for(Contact p:people)routes.add(p.in.topic);
        if(pending!=null)routes.add(pending.in==null?pending.join.topic:pending.in.topic);
        if(!failed&&!closing)relay.listen(routes,this::receive,this::connection);
    }
    private void connection(boolean connected){
        boolean resumed=connected&&!online;
        online=connected;
        if(!online){
            validUntil=0;reconnectUntil=0;
            for(Contact c:people)c.disconnected();
        }
        if(resumed&&!failed&&!closing){
            long now=clock.getAsLong();
            if(!protectedSession&&relay.reconnected()&&!people.isEmpty())reconnectUntil=now+7000;
            request(now);
            for(Contact c:List.copyOf(people)){
                c.retryAt=0;
                publish(c,now);
            }
        }
        update();
    }
    // A join first waits for its reply channel to open. Do not charge an
    // offline attempt, or send a request again on each socket reconnect.
    private void request(long now){
        Pending p=pending;
        if(p==null||p.issuer||p.requested||!online||now>=expiry(p.t)||!relay.canPost())return;
        p.requested=true;
        send(p.join,REQUEST,p.pair.raw(),ok->{
            if(!ok&&p==pending){pending=null;subscribe();update();}
        });
    }
    private String shown(){
        return failed?notice:exposed?EXPOSED:withheld?WITHHELD:unsaved?PAUSED:restored?RESTORED:notice;
    }
    private void update(){
        long now=clock.getAsLong();
        attempts.removeIf(t->now-t>=86400000L);
        var list=people.stream().map(p->new Person(p.id,p.alias,p.sharing,
            online&&!failed&&!protectedSession&&p.activeAt+LIFETIME>now?p.incoming:CLEAR,p.approved,
            online&&!failed&&!protectedSession&&p.sharing&&current(now)&&p.outgoing==state&&now-p.sent<LIFETIME
                &&p.retryKind==0?p.outgoing:CLEAR,
            !failed&&!protectedSession&&p.sharing&&current(now)?p.sent:0,p.retryKind!=0)).toList();
        boolean issuer=pending!=null&&pending.issuer;
        View v=new View(list,issuer&&pending.in==null?"orbit1-"+format(pending.t):"",
            pending==null?"":pending.check,issuer,pending==null?0:expiry(pending.t),
            online,shown(),Math.max(0,212-attempts.size()),failed,online&&!protectedSession&&now<reconnectUntil,unsaved);
        if(!v.equals(previous)){previous=v;render.accept(v);}
    }
    void begin(String invite,String name){
        if(failed || pending!=null || people.size()>=3 || closing || unsaved&&!save())return;
        notice="";
        long now=clock.getAsLong();
        try{
            Pending p=new Pending(invite.isBlank()?null:ticket(invite.strip(),now),name,now);
            pending=p;subscribe();request(now);
        }catch(Exception e){notice="Adı ve davetin süresini kontrol et.";}
        update();
    }
    void cancel(){
        Pending p=pending;
        if(p==null||p.confirming)return;
        pending=null;notice="";
        if(p.out!=null&&(p.issuer||p.requested))send(p.out,p.issuer?NO:REMOVE,null,b->{});
        subscribe();update();
    }
    void accept(String name){
        Pending p=pending;
        if(p==null||!p.issuer||p.shared==null||p.confirming||clock.getAsLong()>=expiry(p.t))return;
        try{p.alias=clean(name);}catch(Exception e){notice="En fazla 28 karakterlik bir ad yaz.";update();return;}
        p.confirming=true;notice="";
        send(p.out,YES,null,ok->{
            p.confirming=false;
            if(p==pending && ok && clock.getAsLong()<expiry(p.t))add(p);
            update();
        });
    }
    private void add(Pending p){
        try{
            people.add(new Contact(UUID.randomUUID(),p.alias,p.shared,p.issuer));
            pending=null;notice="Eklendi. Durumunu paylaşmak için paylaşımı aç.";
            save();subscribe();
        }catch(Exception error){notice="Eşleştirme tamamlanamadı.";}
    }
    void sharing(UUID id,boolean enabled){
        for(Contact p:people)if(p.id.equals(id)&&p.sharing!=enabled&&!failed){
            boolean asked=p.approved;
            p.sharing=enabled;p.approved|=enabled;notice="";restored=false;
            if(!enabled)withdraw(p);
            // A permission that cannot be saved is not given. A withdrawal counts
            // from now on, whatever the disk says.
            if(!save()&&enabled){p.sharing=false;p.approved=asked;}
            for(Contact c:List.copyOf(people))if(c==p||unsaved)publish(c,clock.getAsLong());
            break;
        }
        update();
    }
    private void withdraw(Contact c){
        c.sent=0;c.outgoing=CLEAR;
        if(c.liveUntil>clock.getAsLong()&&(!online||!relay.canPost()))notice=LOCAL_REMOVAL;
    }
    void stopSharing(){
        if(failed||closing)return;
        notice="";
        for(Contact c:people)if(c.sharing){c.sharing=false;withdraw(c);}
        save();
        for(Contact c:List.copyOf(people))publish(c,clock.getAsLong());
        update();
    }
    void protection(boolean value){protection(value,false,System.nanoTime());}
    void protection(boolean value,boolean wake,long boundary){
        if(closing||failed||protectedSession==value&&(value||!wake))return;
        protectedSession=value;
        reconnectUntil=0;
        for(Contact c:people){
            c.disconnected();withdraw(c);
        }
        // Only a fresh sample after unlocking may advertise a live state.
        refresh(CLEAR);
        if(!value&&(!people.isEmpty()||pending!=null))relay.resume(boundary);
    }
    void remove(UUID id){
        for(Contact p:List.copyOf(people))if(p.id.equals(id)){
            people.remove(p);notice="Arkadaşlıktan çıkarıldı.";
            save();
            // Revoke the local key first. Changing subscriptions closes the
            // current socket, so submit the one removal notice before that.
            send(p.out,REMOVE,null,ok->{if(!ok&&!failed)notice=LOCAL_REMOVAL;});
            subscribe();
        }
        update();
    }
    private void receive(String route,String message){
        if(failed||closing)return;
        long now=clock.getAsLong();
        try{
            Pending p=pending;
            if(p!=null&&now<expiry(p.t)){
                if(p.in==null&&route.equals(p.join.topic)){
                    Frame f=p.join.open(message,now,0);
                    p.match(f.publicKey());subscribe();
                }else if(p.in!=null&&route.equals(p.in.topic)){
                    Frame f=p.in.open(message,now,0);
                    if(!p.issuer&&f.kind()==YES)add(p);
                    else if(f.kind()==REMOVE||f.kind()==NO){
                        pending=null;notice="Davet kapatıldı.";subscribe();
                    }
                }
            }
            for(Contact c:List.copyOf(people))if(route.equals(c.in.topic)){
                Frame f=c.in.open(message,now,c.seen);
                if(f.kind()==REMOVE){
                    people.remove(c);notice="Arkadaşlık sona erdi.";save();subscribe();
                }else if(f.kind()>=WORK){
                    c.receive(f,relay.serviceTime(),!protectedSession&&online);save();
                }
            }
        }catch(Exception ignored){/* Invalid, expired or replayed envelope. */}
        update();
    }
    private void send(Channel channel,int kind,byte[] pub,Consumer<Boolean> done){
        send(channel,kind,pub,null,done);
    }
    private void send(Channel channel,int kind,byte[] pub,Contact tracking,Consumer<Boolean> done){
        if(!online||!relay.canPost()){
            if(!failed)notice="Bağlantı kurulunca tekrar dene.";
            done.accept(false);return;
        }
        long now=clock.getAsLong();
        settle(now);
        attempts.removeIf(t->now-t>=86400000L);
        boolean ending=kind==REMOVE||kind==CLEAR||kind==NO;
        if(failed||attempts.size()>=(ending?220:212)){
            if(!failed)notice="Günlük paylaşım sınırına ulaştın.";
            done.accept(false);return;
        }
        try{
            last=Math.max(now,last+1);
            String packet=channel.seal(kind,last,pub);
            attempts.add(now);
            // A lost response does not prove that the relay rejected a live
            // status. Retain only its expiry so it can still be withdrawn.
            long live=tracking==null?0:tracking.liveUntil;
            if(tracking!=null&&kind!=CLEAR)tracking.liveUntil=last+LIFETIME;
            if(!save()&&!ending){
                // Nothing was sent. Keep the budget and the previous expiry.
                attempts.remove(attempts.size()-1);
                if(tracking!=null)tracking.liveUntil=live;
                done.accept(false);return;
            }
            var task=relay.post(channel.topic,packet);
            pendingPosts.add(task);
            task.whenComplete((ok,error)->{
                pendingPosts.remove(task);
                boolean sent=error==null&&Boolean.TRUE.equals(ok);
                if(!sent&&tracking==null&&!failed)notice="İleti gönderilemedi.";
                done.accept(sent);update();
            });
        }catch(Exception e){notice="İleti gönderilemedi.";done.accept(false);}
    }
    private void publish(Contact c,long now){
        int target=c.sharing&&!protectedSession&&!unsaved?state:CLEAR;
        if(target!=CLEAR&&!current(now))return;
        if(c.inFlight!=0&&c.inFlight!=target){++c.revision;c.inFlight=0;c.outgoing=CLEAR;}
        if(c.retryKind!=target||target==CLEAR&&c.liveUntil<=now)c.retryKind=0;
        if(target==CLEAR){c.sent=0;c.outgoing=CLEAR;}
        if(!online||failed||!relay.canPost())return;
        if(c.inFlight==target||c.retryKind==target&&now<c.retryAt)return;
        if(target==CLEAR&&c.liveUntil<=now)return;
        if(c.inFlight==0&&c.retryKind==0&&target==c.outgoing&&target!=CLEAR&&now-c.sent<240_000L)return;
        // New intent supersedes an in-flight heartbeat. A late callback must
        // never restore it after pause, opt-out or removal.
        long revision=++c.revision;
        c.inFlight=target;c.retryKind=0;
        send(c.out,target,null,c,ok->{
            if(c.revision!=revision||!people.contains(c))return;
            c.inFlight=0;
            if(ok){
                c.outgoing=target;c.sent=target==CLEAR?0:now;
                if(target==CLEAR){c.liveUntil=0;save();}
            }else{
                if(target==CLEAR&&!failed)notice=LOCAL_REMOVAL;
                c.retryKind=target;c.retryAt=clock.getAsLong()+60_000L;
            }
        });
    }
    void refresh(int activity){refresh(activity,clock.getAsLong(),Long.MAX_VALUE);}
    void refresh(int activity,long observed,long until){
        if(failed||closing)return;
        if(unsaved&&--saveWait<=0&&!save()){saveStep=Math.min(30,saveStep*2);saveWait=saveStep;}
        long now=clock.getAsLong();
        settle(now);
        sampledAt=observed;validUntil=until;
        // An invitation lasts ten minutes. A later end was set by a wrong clock.
        if(pending!=null&&(now>=expiry(pending.t)||expiry(pending.t)>now+660_000L)){pending=null;notice="Davetin süresi doldu.";subscribe();}
        state=protectedSession?CLEAR:activity;
        request(now);
        for(Contact c:List.copyOf(people))publish(c,now);
        update();
    }
    CompletableFuture<Void> stop(){
        if(unsaved)save();
        closing=true;
        state=CLEAR;
        for(Contact c:people)publish(c,clock.getAsLong());
        relay.listen(Set.of(),this::receive,this::connection);
        return CompletableFuture.allOf(pendingPosts.toArray(CompletableFuture[]::new));
    }
}
