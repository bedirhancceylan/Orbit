package orbit;

import java.nio.file.*;
import java.util.*;
import java.util.concurrent.CompletableFuture;
import java.util.function.*;
import static orbit.PeerWire.*;

/** One device's clock stood 400 days ahead and is right again. In-memory endpoints, no real clock. */
public final class PeerClockTest {
    private static final long FAR=400L*86_400_000L;
    private static final List<Device> devices=new ArrayList<>();
    private static final List<String[]> sent=new ArrayList<>();
    private static long now=1_700_000_000_000L;
    private static void check(boolean ok,String detail){if(!ok)throw new AssertionError(detail);}
    private static final class Device implements Peers.Relay {
        final PeerStore store;
        long ahead,arrival=1;
        int posts;
        boolean failing;
        Set<String> channels=Set.of();
        BiConsumer<String,String> receive;
        Peers peers;
        Peers.View view;
        Device(Path root)throws Exception{
            store=new PeerStore(Files.createDirectory(root.resolve("device"+devices.size())));devices.add(this);start();
        }
        void start(){peers=new Peers(store,this,()->now+ahead,v->view=v);}
        public Peers.ServiceTime serviceTime(){return new Peers.ServiceTime(1,++arrival);}
        public void listen(Set<String> routes,BiConsumer<String,String> reader,Consumer<Boolean> listener){
            channels=Set.copyOf(routes);receive=reader;listener.accept(!channels.isEmpty());
        }
        public CompletableFuture<Boolean> post(String topic,String body){
            posts++;if(failing)return CompletableFuture.completedFuture(false);
            sent.add(new String[]{topic,body});deliver(topic,body);
            return CompletableFuture.completedFuture(true);
        }
        void pair(Device other){
            peers.begin("","");other.peers.begin(view.invitation(),"Ada");peers.accept("Kişi "+view.friends().size());
        }
        UUID id(int index){return view.friends().get(index).id();}
        int sees(){return view.friends().get(0).state();}
    }
    private static void deliver(String topic,String body){
        for(Device d:List.copyOf(devices))if(d.channels.contains(topic))d.receive.accept(topic,body);
    }
    private static Device[] group(Path root)throws Exception{
        var a=new Device(root);var b=new Device(root);var c=new Device(root);a.pair(b);a.pair(c);
        now+=1000;return new Device[]{a,b,c};
    }
    private static void sender(Path root)throws Exception{
        var g=group(root);var a=g[0];var b=g[1];var c=g[2];
        a.ahead=FAR;a.peers.sharing(a.id(0),true);a.peers.refresh(WORK);
        check(b.sees()==CLEAR,"a time 400 days ahead is refused");
        a.ahead=0;now+=1000;a.peers.refresh(WORK);
        check(b.sees()==WORK&&c.sees()==CLEAR,"heard again at once");
        check(a.view.friends().get(0).acknowledged()==now,"no last time in the future");
        int posts=a.posts;now+=1000;a.peers.refresh(WORK);check(a.posts==posts,"one renewal is enough");
        now+=1000;a.peers.refresh(CLEAR);check(b.sees()==CLEAR,"withdrawn");
        var old=new ArrayList<>(sent);Collections.reverse(old);old.addAll(sent);
        for(var packet:old)deliver(packet[0],packet[1]);
        check(b.sees()==CLEAR&&c.sees()==CLEAR,"late and doubled messages stay dead");
        now+=1000;a.peers.remove(a.id(0));check(b.view.friends().isEmpty(),"removal arrives");
    }
    private static void saved(Path root)throws Exception{
        var g=group(root);var a=g[0];var b=g[1];var c=g[2];UUID first=a.id(0);
        a.peers.sharing(first,true);
        // As an earlier build left it, with both directions far ahead.
        Properties p=a.store.read();String far=Long.toString(now+FAR);
        p.setProperty("last",far);p.setProperty("use",String.join(",",Collections.nCopies(5,far)));
        p.setProperty(first+".seen",far);a.store.write(p);
        a.start();check(a.view.remaining()==207,"used messages still count");
        now+=1000;a.peers.refresh(WORK);check(b.sees()==WORK&&c.sees()==CLEAR,"heard after a restart");
        b.peers.sharing(b.id(0),true);b.peers.refresh(BREAK);
        check(a.view.friends().get(0).state()==BREAK,"hears after a restart");
        now+=86_400_000L;a.peers.refresh(CLEAR);check(a.view.remaining()==212,"the budget returns after a day");
    }
    private static void everyone(Path root)throws Exception{
        var g=group(root);var a=g[0];var b=g[1];
        for(var d:g)d.ahead=FAR;
        a.peers.sharing(a.id(0),true);int first=sent.size();a.peers.refresh(WORK);check(b.sees()==WORK,"same wrong day");
        a.peers.begin("","");check(a.view.end()>now+FAR,"invitation");
        for(var d:g)d.ahead=0;
        b.peers.refresh(CLEAR);check(b.sees()==CLEAR,"a status from the future is not shown");
        now+=1000;a.peers.refresh(BREAK);check(b.sees()==BREAK,"new messages count");
        check(a.view.end()==0,"an invitation from the future is over");
        deliver(sent.get(first)[0],sent.get(first)[1]);check(b.sees()==BREAK&&g[2].sees()==CLEAR,"the old one does not");
    }
    private static void retry(Path root)throws Exception{
        var g=group(root);var a=g[0];
        a.peers.sharing(a.id(0),true);a.ahead=FAR;a.failing=true;a.peers.refresh(WORK);
        a.ahead=0;a.failing=false;
        for(int i=0;i<61;i++){now+=1000;a.peers.refresh(WORK);}
        check(g[1].sees()==WORK,"a failed attempt does not wait 400 days");
    }
    public static void main(String[] args)throws Exception{
        var root=Files.createTempDirectory("nearby-clock-");
        try{
            sender(root);saved(root);everyone(root);retry(root);
            System.out.println("Yakınlar · clock far ahead, restart, both directions, retry and late messages passed");
        }finally{
            try(var paths=Files.walk(root)){for(Path p:paths.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(p);}
        }
    }
}
