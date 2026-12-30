package orbit;

import java.nio.file.*;
import java.util.*;
import java.util.function.*;
import java.util.concurrent.CompletableFuture;
import javax.swing.SwingUtilities;
import static orbit.PeerWire.*;

/** Network-free integration test. Relay.events is the actual WebSocket JSON
 * decoder. Device clocks, service clock and delivery order are independent. */
public final class PeerEventTest {
    static final long OPEN=1_800_000_010L;
    static long tick=1_800_000_000_000L;
    static int old,equal,fresh,ambiguous,clears,heartbeats;
    static void check(boolean ok,String msg){if(!ok)throw new AssertionError(msg);}
    static String time(String raw){return raw==null?"":",\"time\":"+raw;}
    static String opening(String raw){return "{\"event\":\"open\""+time(raw)+"}";}
    static String message(String route,String body,String raw){
        return "{\"event\":\"message\",\"topic\":\""+route+"\",\"message\":\""+body+"\""+time(raw)+"}";
    }
    static final class Device implements Peers.Relay {
        final PeerStore store;
        final long skew;
        Peers peers;
        Peers.View view;
        Device other;
        Set<String> routes=Set.of();
        BiConsumer<String,String> reader;
        Consumer<Boolean> online;
        final PeerRelay.Events events=new PeerRelay.Events();
        int epoch,posts,subscriptions,renewals;
        long initiated=1;
        public void resume(long boundary){
            if(routes.isEmpty()||events.startedAfter(boundary))return;
            renewals++;initiated=boundary;reset(false);
        }
        boolean hold,delayOpen;
        String stamp,packet;
        String opening=""+OPEN;
        Device(Path root,long offset)throws Exception{
            skew=offset;store=new PeerStore(Files.createTempDirectory(root,"device-"));restart();
        }
        void restart(){peers=new Peers(store,this,()->tick+skew,v->view=v);}
        int state(){return view.friends().get(0).state();}
        void share(boolean on){peers.sharing(view.friends().get(0).id(),on);}
        public Peers.ServiceTime serviceTime(){return events.time();}
        public boolean reconnected(){return events.reconnected();}
        public void listen(Set<String> channels,BiConsumer<String,String> deliver,Consumer<Boolean> notify){
            routes=Set.copyOf(channels);reader=deliver;online=notify;subscriptions++;
            reset(false);
        }
        void reset(boolean retry){
            events.reset(++epoch,retry);online.accept(false);
            if(!routes.isEmpty()){events.attempting(initiated);if(!delayOpen)event(opening(opening));}
        }
        void event(String line){events.accept(epoch,line,routes,reader,online);}
        public CompletableFuture<Boolean> post(String topic,String body){
            posts++;check(body.length()==92&&topic.length()==36,"transport length changed");
            packet=message(topic,body,stamp);if(!hold)other.event(packet);
            return CompletableFuture.completedFuture(true);
        }
        void pair(Device guest){
            other=guest;guest.other=this;tick+=1000;
            peers.begin("","");tick+=1000;
            guest.peers.begin(view.invitation(),"A");tick+=1000;
            check(!view.code().isEmpty()&&view.code().equals(guest.view.code()),"join accepted");
            peers.accept("B");tick+=1000;
            check(view.friends().size()==1&&guest.view.friends().size()==1,"accepted");
            check(view.allowed()==0&&guest.view.allowed()==0&&!guest.view.reconnected(),"starts private");
        }
        void stop(){peers.stop().join();}
    }
    private static void caseAt(Device a,Device b,int mode,boolean senderFirst,String raw,int kind,int expected){
        tick+=1000;
        if(mode==2)b.peers.protection(true);
        a.hold=senderFirst;a.stamp=raw;
        if(senderFirst)a.peers.refresh(kind);
        if(mode==1)b.restart();else b.reset(true);
        if(mode==2)b.peers.protection(false);
        if(senderFirst){a.hold=false;b.event(a.packet);}else a.peers.refresh(kind);
        check(b.state()==expected,"status under skew "+a.skew+" mode "+mode+" time "+raw);
        int before=a.posts;
        a.stamp=null;tick+=100;a.peers.refresh(CLEAR);
        check(a.posts==before+1&&b.state()==CLEAR,"missing time cannot block clear");clears++;
    }
    private static void matrix(Path root,long skew)throws Exception{
        var a=new Device(root,skew);var b=new Device(root,0);a.pair(b);a.share(true);
        int requests=a.posts,initial=a.subscriptions;
        for(int mode=0;mode<3;mode++)for(boolean senderFirst:new boolean[]{false,true}){
            for(int kind:new int[]{WORK,BREAK}){
                caseAt(a,b,mode,senderFirst,""+(OPEN-1),kind,CLEAR);old++;
                caseAt(a,b,mode,senderFirst,""+OPEN,kind,CLEAR);equal++;
                caseAt(a,b,mode,senderFirst,""+(OPEN+1),kind,kind);fresh++;
                caseAt(a,b,mode,senderFirst,null,kind,CLEAR);ambiguous++;
            }
        }
        check(a.posts-requests==96&&a.subscriptions==initial&&b.posts==1,"only requested packets, no probes");
        // Same-second delivery is deliberately neutral, not counted as a success.
        b.reset(true);a.stamp=""+OPEN;tick+=1000;a.peers.refresh(WORK);check(b.state()==CLEAR,"same second");
        check(b.view.reconnected(),"network recovery hint");
        tick+=239999;a.stamp=""+(OPEN+240);a.peers.refresh(WORK);b.peers.refresh(CLEAR);
        check(b.state()==CLEAR&&!b.view.reconnected(),"not promoted by waiting");
        tick++;a.peers.refresh(WORK);check(b.state()==WORK,"240 s renewal");heartbeats++;
        a.stop();b.stop();
    }
    private static void controls(Path root)throws Exception{
        var a=new Device(root,0);var b=new Device(root,0);
        a.opening=null;b.opening=null;
        a.pair(b);a.share(true);a.stamp=""+(OPEN+2);a.peers.refresh(WORK);
        check(b.state()==CLEAR,"missing opening is neutral");
        b.opening=""+OPEN;b.reset(true);tick+=1000;a.peers.refresh(BREAK);check(b.state()==BREAK,"fresh break");
        String old=a.packet;tick+=1000;a.stamp="\"bad\"";a.peers.refresh(CLEAR);
        check(b.state()==CLEAR,"clear without usable service time");
        String clear=a.packet;b.event(old);check(b.state()==CLEAR,"no resurrection");
        tick+=1000;a.stamp=""+(OPEN+4);a.peers.refresh(WORK);
        b.event(clear);check(b.state()==WORK,"old clear cannot overwrite");
        tick+=1000;a.stamp=""+(OPEN+3);a.peers.refresh(BREAK);
        check(b.state()==WORK,"older service event cannot erase newer activity");
        tick+=1000;a.stamp=null;a.peers.remove(a.view.friends().get(0).id());
        check(b.view.friends().isEmpty(),"removal with no time");
        a.stop();b.stop();
        var issuer=new Device(root,0);var joiner=new Device(root,0);
        issuer.other=joiner;joiner.other=issuer;
        issuer.stamp=""+(OPEN-1);joiner.stamp="false";issuer.peers.begin("","");
        tick+=1000;joiner.peers.begin(issuer.view.invitation(),"A");tick+=1000;
        issuer.peers.cancel();check(joiner.view.end()==0&&joiner.view.friends().isEmpty(),"decline survives old time");
        issuer.stop();joiner.stop();
    }
    static void protect(Device b,Nearby.Guard guard,boolean sleep,boolean hidden,long mark){
        boolean wake=guard.change(sleep,hidden,mark);
        b.peers.protection(guard.protectedSession(),wake,mark);
    }
    private static void wake(Path root)throws Exception{
        var a=new Device(root,0);var b=new Device(root,0);
        var guard=new Nearby.Guard();
        protect(b,guard,true,false,1);check(b.renewals==0,"no contact");
        a.pair(b);a.share(true);a.stamp=""+(OPEN+1);a.peers.refresh(WORK);
        check(b.state()==WORK,"initial live state");
        var id=b.view.friends().get(0).id();
        long mark=10_000_000_000L;
        protect(b,guard,true,true,mark++);
        protect(b,guard,false,true,mark++);
        b.reset(true);int prior=b.epoch;
        protect(b,guard,true,false,mark++);
        tick+=1000;a.stamp=""+(OPEN+58);a.hold=true;a.peers.refresh(BREAK);
        check(b.state()==CLEAR&&b.renewals==0,"wake while locked");
        b.opening=""+(OPEN+63);
        protect(b,guard,false,false,mark++);protect(b,guard,true,false,mark++);
        check(b.renewals==1&&b.state()==CLEAR&&!b.view.reconnected(),"one replacement after both release");
        b.events.accept(prior,opening(""+(OPEN+55)),b.routes,b.reader,b.online);
        b.events.accept(prior,a.packet,b.routes,b.reader,b.online);
        b.event(a.packet);check(b.state()==CLEAR,"old arrival must not survive wake");
        tick+=1000;a.hold=false;a.stamp=""+(OPEN+63);a.peers.refresh(WORK);
        check(b.state()==CLEAR,"same second after wake");
        tick+=1000;a.stamp=""+(OPEN+64);a.peers.refresh(BREAK);
        check(b.state()==BREAK,"fresh after wake");
        check(b.view.allowed()==0&&id.equals(b.view.friends().get(0).id()),"receiver-only friendship retained");
        // A wake without an earlier sleep event is a boundary, duplicate notifications are not.
        mark+=7_000_000_000L;protect(b,guard,true,false,mark++);
        protect(b,guard,true,false,mark++);
        check(b.state()==CLEAR&&b.renewals==2,"standalone wake coalesced");
        protect(b,guard,true,true,mark++);
        b.initiated=mark+1;b.reset(true);
        protect(b,guard,true,false,mark++);
        check(b.renewals==2,"automatic attempt initiated after return is reused");
        protect(b,guard,false,true,mark++);b.opening=null;
        protect(b,guard,false,false,mark++);check(b.renewals==3,"missing open time does not spin");
        for(int n=0;n<10;n++)b.peers.refresh(CLEAR);
        check(b.renewals==3&&b.state()==CLEAR,"no polling");
        a.stop();b.stop();
        protect(b,guard,true,false,mark+8_000_000_000L);
        check(b.renewals==3,"no restart during shutdown");
    }
    private static void heldBreak(Path root)throws Exception{
        var a=new Device(root,0);var b=new Device(root,0);a.pair(b);a.share(true);
        a.stamp=""+(OPEN+5);a.peers.refresh(WORK);check(b.state()==WORK,"05 work");
        int oldEpoch=b.epoch;b.peers.protection(true);
        tick+=2000;a.hold=true;a.stamp=""+(OPEN+7);a.peers.refresh(BREAK);
        String delayed=a.packet;
        tick+=5000;b.delayOpen=true;b.peers.protection(false);
        check(b.renewals==1&&b.epoch!=oldEpoch&&!b.view.online(),"12 old socket replaced");
        b.events.accept(oldEpoch,delayed,b.routes,b.reader,b.online);
        check(b.state()==CLEAR,"12 never saw the delayed break");
        tick+=1000;b.event(opening(""+(OPEN+13)));
        b.event(delayed);check(b.state()==CLEAR,"13 cached break is not live");
        tick+=1000;a.hold=false;a.stamp=""+(OPEN+14);a.peers.refresh(WORK);
        check(b.state()==WORK&&b.renewals==1,"14 first real work");
        b.events.accept(oldEpoch,delayed,b.routes,b.reader,b.online);
        check(b.state()==WORK,"stale callback cannot update the new session");
        a.stop();b.stop();
    }
    private static void invalid(Path root)throws Exception{
        var a=new Device(root,0);var b=new Device(root,0);a.pair(b);a.share(true);
        for(String bad:new String[]{null,"null","true","-1","0","1.5","1800000010123","\"1800000012\"","{}","[]","1e9999"}){
            b.opening=bad;b.reset(true);
            a.stamp=""+(OPEN+2);tick+=1000;a.peers.refresh(WORK);
            check(b.state()==CLEAR,"invalid opening");tick+=1000;a.peers.refresh(CLEAR);
            b.opening=""+OPEN;b.reset(true);a.stamp=bad;tick+=1000;a.peers.refresh(BREAK);
            check(b.state()==CLEAR,"invalid message");tick+=1000;a.peers.refresh(CLEAR);
        }
        b.reset(true);b.event(opening(""+(OPEN+1)));
        a.stamp=""+(OPEN+5);tick+=1000;a.peers.refresh(WORK);
        check(b.state()==CLEAR,"contradictory opening");tick+=1000;a.peers.refresh(CLEAR);
        int previous=b.epoch;b.reset(true);
        a.hold=true;tick+=1000;a.peers.refresh(WORK);
        b.events.accept(previous,a.packet,b.routes,b.reader,b.online);
        check(b.state()==CLEAR,"old socket ignored");
        b.event(a.packet);check(b.state()==WORK,"correct socket");
        b.peers.protection(true);b.peers.protection(false);check(b.state()==CLEAR,"wake clears");
        a.hold=false;tick+=1000;a.stamp=""+(OPEN+6);a.peers.refresh(BREAK);
        check(b.state()==BREAK,"new socket next measured second");
        b.reset(true);tick+=1000;a.hold=true;a.peers.refresh(WORK);
        tick+=301000;b.event(a.packet);check(b.state()==CLEAR,"service time cannot repair expired wire data");
        a.stop();b.stop();
    }
    public static void main(String[] args)throws Exception{
        var root=Files.createTempDirectory("peer-events-");
        try{
            for(long skew:new long[]{-30000,-15000,-1000,0,1000,15000,30000})matrix(root,skew);
            controls(root);invalid(root);wake(root);heldBreak(root);
            SwingUtilities.invokeAndWait(()->{
                Ui.activate(Ui.Mode.EN);check("No current status".equals(NearbyCard.state(CLEAR)),"English neutral");
                Ui.activate(Ui.Mode.TR);check("Güncel durum yok".equals(NearbyCard.state(CLEAR)),"Turkish neutral");
            });
            System.out.printf(Locale.ROOT,"Relay events · old hidden %d, same-second withheld %d, new visible %d, missing neutral %d, clear %d, renewals %d, held break 05/07/12/13/14 passed%n",
                old,equal,fresh,ambiguous,clears,heartbeats);
        }finally{
            try(var files=Files.walk(root)){for(var p:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(p);}
        }
    }
}
