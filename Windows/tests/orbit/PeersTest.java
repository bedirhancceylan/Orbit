package orbit;

import java.util.*;
import java.awt.Point;
import java.nio.file.*;
import java.util.concurrent.*;
import java.util.function.*;
import static orbit.PeerWire.*;

/** Local transport only. The test never resolves a host or opens a live connection. */
public final class PeersTest {
    static class Hub implements Peers.Relay {
        Hub other;
        Set<String> channels=Set.of();
        BiConsumer<String,String> receive;
        Consumer<Boolean> online;
        String last,route;
        int posts;
        // This in-memory hub delivers directly. Service parsing and replay
        // boundaries are exercised independently by PeerEventTest.
        long arrival=1;
        public Peers.ServiceTime serviceTime(){return new Peers.ServiceTime(1,++arrival);}
        public void listen(Set<String> names,BiConsumer<String,String> receive,Consumer<Boolean> online){
            this.channels=names;this.receive=receive;this.online=online;
            online.accept(!names.isEmpty());
        }
        public CompletableFuture<Boolean> post(String t,String body){
            assert t.length()==36&&body.length()==92;
            posts++;last=body;route=t;
            if(other.channels.contains(t))other.receive.accept(t,body);
            return CompletableFuture.completedFuture(true);
        }
    }
    static void check(boolean b){if(!b)throw new AssertionError();}
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("orbit-presence");
        try{
            long[] now={1700000000000L};
            Hub a=new Hub(),b=new Hub();a.other=b;b.other=a;
            Peers.View[] v=new Peers.View[2];
            var left=new PeerStore(Files.createDirectory(root.resolve("left")));
            var right=new PeerStore(Files.createDirectory(root.resolve("right")));
            Peers one=new Peers(left,a,()->now[0],x->v[0]=x);
            Peers two=new Peers(right,b,()->now[0],x->v[1]=x);
            check(a.channels.isEmpty()&&b.channels.isEmpty());
            one.refresh(WORK);
            check(a.posts==0);
            one.begin("","");
            String invitation=v[0].invitation();
            two.begin(invitation+"?", "A");check(b.posts==0);
            two.begin(invitation,"A");check(v[0].code().equals(v[1].code())&&v[0].code().length()==6);
            check(v[0].friends().isEmpty()&&v[1].friends().isEmpty());
            one.accept("B");
            check(!v[0].friends().get(0).sharing()&&!v[1].friends().get(0).sharing());
            UUID id=v[0].friends().get(0).id();
            check(v[1].friends().get(0).state()==CLEAR);
            one.sharing(id,true);
            check(v[1].friends().get(0).state()==WORK);
            String replay=a.last;
            int n=a.posts;
            now[0]+=239000;one.refresh(WORK);check(a.posts==n);
            now[0]+=1001;one.refresh(WORK);check(a.posts==n+1);
            one.refresh(BREAK);check(v[1].friends().get(0).state()==BREAK);
            b.online.accept(false);check(v[1].friends().get(0).state()==CLEAR);
            b.online.accept(true);one.refresh(CLEAR);
            b.receive.accept(a.route,replay);check(v[1].friends().get(0).state()==CLEAR);
            now[0]+=1000;one.refresh(WORK);
            now[0]+=301000;two.refresh(CLEAR);check(v[1].friends().get(0).state()==CLEAR);
            one.sharing(id,false);
            check(v[1].friends().get(0).state()==CLEAR);
            one.stop().join();
            one=new Peers(left,a,()->now[0],x->v[0]=x);
            check(v[0].friends().get(0).id().equals(id)&&!v[0].friends().get(0).sharing());
            one.sharing(id,true);
            for(int i=0;i<240;i++){now[0]+=1000;one.refresh(i%2==0?WORK:BREAK);}
            check(a.posts==212&&v[0].remaining()==0);
            one.remove(id);
            check(a.posts==213&&v[0].friends().isEmpty()&&v[1].friends().isEmpty());
            check(!left.read().containsValue("B"));
            two.begin("","");now[0]+=610000;two.refresh(CLEAR);check(v[1].end()==0);
            try(Board board=new Board(root)){
                var pom=new Board.Item("pomodoro",new Point(0,0));
                pom.content.setProperty("time.start",""+now[0]);
                pom.content.setProperty("time.state","running");
                pom.content.setProperty("time.phase","1");board.items.add(pom);
                check(Nearby.sample(board,now[0])==BREAK);
                check(Nearby.sample(board,now[0]+320000)==CLEAR);
                for(String kind:Cards.time){
                    var item=new Board.Item(kind,new Point(0,0));
                    item.content.setProperty("time.start",""+now[0]);item.content.setProperty("time.state","running");
                    board.items.add(item);check(Nearby.sample(board,now[0])==WORK);
                    item.content.setProperty("time.state","paused");check(Nearby.sample(board,now[0])==BREAK);
                    board.items.remove(item);
                }
            }
            System.out.println("Yakınlar · approval, opt-in, focus priority, break, clear, expiry, replay, quota, reload and removal passed");
        }finally{
            try(var paths=Files.walk(root)){for(Path p:paths.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(p);}
        }
    }
}
