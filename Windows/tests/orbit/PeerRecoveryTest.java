package orbit;

import java.awt.Dimension;
import java.awt.Rectangle;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.CompletableFuture;
import java.util.function.*;
import javax.swing.*;
import static orbit.PeerWire.*;

/** Local time, a private store and four in-memory endpoints. No network or user profiles. */
public final class PeerRecoveryTest {
    private static final List<Endpoint> devices=new ArrayList<>();
    private static long now=1_700_000_000_000L;
    private static void check(boolean ok,String detail){if(!ok)throw new AssertionError(detail);}
    private static final class Endpoint implements Peers.Relay {
        final PeerStore store;
        Set<String> channels=Set.of();
        BiConsumer<String,String> receive;
        Consumer<Boolean> status;
        int posts;
        String route,packet;
        boolean available=true,cooling,failNext;
        CompletableFuture<Boolean> delayed;
        Peers peers;
        Peers.View view;
        Endpoint(Path root)throws Exception{
            store=new PeerStore(Files.createDirectory(root.resolve("test"+devices.size())));
            devices.add(this);start();
        }
        void start(){peers=new Peers(store,this,()->now,v->view=v);}
        // This in-memory hub delivers directly. Service parsing and replay
        // boundaries are exercised independently by PeerEventTest.
        long arrival=1;
        public Peers.ServiceTime serviceTime(){return new Peers.ServiceTime(1,++arrival);}
        public void listen(Set<String> routes,BiConsumer<String,String> reader,Consumer<Boolean> listener){
            channels=Set.copyOf(routes);receive=reader;status=listener;
            status.accept(false);if(available&&!channels.isEmpty())status.accept(true);
        }
        public boolean canPost(){return !cooling;}
        public CompletableFuture<Boolean> post(String topic,String body){
            check(available&&!cooling,"offline post");posts++;
            route=topic;packet=body;
            if(failNext){failNext=false;return CompletableFuture.completedFuture(false);}
            for(Endpoint endpoint:devices)if(endpoint.available&&endpoint.channels.contains(topic))endpoint.receive.accept(topic,body);
            var next=delayed;delayed=null;
            return next!=null?next:CompletableFuture.completedFuture(true);
        }
        void connect(boolean online){available=online;status.accept(online&&!channels.isEmpty());}
        void pair(Endpoint other){
            now+=1100;peers.begin("","");
            int before=other.posts;
            other.connect(false);other.peers.begin(view.invitation(),"Sınıf arkadaşı");
            check(before==other.posts&&other.view.remaining()==212,"join waits for socket");
            other.connect(true);check(other.posts==before+1&&!view.code().isBlank(),"join sent once");
            other.connect(false);other.connect(true);check(other.posts==before+1,"no duplicate join");
            peers.accept("Ders "+view.friends().size());
        }
        void share(boolean value){for(var person:view.friends())peers.sharing(person.id(),value);}
        int state(){return view.friends().get(0).state();}
    }
    private static void recover(Path root)throws Exception{
        var a=new Endpoint(root);var b=new Endpoint(root);var c=new Endpoint(root);var d=new Endpoint(root);
        a.peers.refresh(WORK);
        check(a.posts==0&&a.channels.isEmpty(),"no contacts, no sharing");
        a.pair(b);a.pair(c);a.pair(d);a.peers.begin("","");
        check(a.view.friends().size()==3&&a.view.end()==0,"three contacts maximum");
        a.peers.refresh(WORK);
        check(a.posts==3&&b.state()==CLEAR&&c.state()==CLEAR&&d.state()==CLEAR,"sharing starts off");
        UUID first=a.view.friends().get(0).id();
        a.peers.sharing(first,true);
        check(b.state()==WORK&&c.state()==CLEAR&&d.state()==CLEAR,"one opt-in");
        a.share(true);now+=9000;
        a.connect(false);a.peers.refresh(BREAK);a.peers.refresh(CLEAR);a.peers.refresh(WORK);a.peers.refresh(BREAK);
        int count=a.posts;
        now+=1000;a.connect(true);
        check(a.posts==count+3&&b.state()==BREAK&&c.state()==BREAK&&d.state()==BREAK,"only latest sent");
        a.connect(false);a.share(false);
        count=a.posts;now+=1000;a.connect(true);
        check(a.posts==count+3&&b.state()==CLEAR&&c.state()==CLEAR&&d.state()==CLEAR,"withdraw after reconnect");
        a.peers.refresh(WORK);a.peers.sharing(first,true);
        now+=1000;a.failNext=true;a.peers.sharing(first,false);
        check(b.state()==WORK,"simulated failed clear");
        count=a.posts;a.peers.refresh(CLEAR);check(a.posts==count,"no busy retry");
        now+=1000;a.connect(false);a.connect(true);
        check(a.posts==count+1&&b.state()==CLEAR,"failed clear retried on reconnect");
        a.cooling=true;count=a.posts;int quota=a.view.remaining();
        a.peers.refresh(WORK);a.share(true);now+=1000;a.peers.refresh(BREAK);
        check(a.posts==count&&a.view.remaining()==quota,"server cooldown does not burn quota");
        a.cooling=false;a.peers.refresh(WORK);check(b.state()==WORK,"resume after cooldown");
        a.connect(false);count=a.posts;quota=a.view.remaining();
        for(int i=0;i<75*60;i++){now+=1000;a.peers.refresh(WORK);}
        check(a.view.remaining()==quota&&a.posts==count,"75 minutes offline, three contacts");
        a.share(false);a.connect(true);b.peers.refresh(CLEAR);
        check(a.posts==count&&b.state()==CLEAR,"expired presence needs no clear");
        a.peers.refresh(WORK);
        var late=new CompletableFuture<Boolean>();a.delayed=late;a.peers.sharing(first,true);
        check(b.state()==WORK,"live packet in flight");
        now+=1000;a.peers.sharing(first,false);late.complete(true);
        count=a.posts;now+=1000;a.peers.refresh(WORK);
        check(b.state()==CLEAR&&a.posts==count,"late success cannot revive an opt-out");
        a.peers.sharing(first,true);check(b.state()==WORK,"before offline shutdown");
        a.connect(false);a.peers.sharing(first,false);a.peers.stop().join();a.start();
        count=a.posts;now+=4000;a.connect(true);
        check(a.posts==count+1&&b.state()==CLEAR,"withdraw across short restart");
        a.peers.refresh(WORK);a.peers.sharing(first,true);now+=1000;a.connect(false);
        count=a.posts;a.peers.remove(first);
        check(a.view.friends().size()==2&&a.view.notice().equals(Peers.LOCAL_REMOVAL),"offline removal notice");
        check(!a.store.read().containsKey(first+".key"),"key revoked immediately");
        a.connect(true);now+=301_000;b.peers.refresh(CLEAR);a.peers.refresh(WORK);
        check(a.posts==count&&b.state()==CLEAR,"no further posts to removed contact, remote expires");
        a.failNext=true;a.peers.remove(a.view.friends().get(0).id());
        check(a.view.notice().equals(Peers.LOCAL_REMOVAL),"failed removal receipt visible");
        a.peers.remove(a.view.friends().get(0).id());
        check(d.view.friends().isEmpty()&&a.channels.isEmpty(),"connected removal before unsubscribe");
        for(Endpoint device:devices)device.peers.stop().join();
    }
    private static void permission(Path root)throws Exception{
        var a=new Endpoint(root);var b=new Endpoint(root);var c=new Endpoint(root);var d=new Endpoint(root);
        a.pair(b);a.pair(c);a.pair(d);
        var first=a.view.friends().get(0);
        check(!first.approved()&&a.view.allowed()==0&&NearbyCard.permission(a.view.friends()).equals("Paylaşım kapalı"),"explicit choice");
        b.peers.refresh(BREAK);b.share(true);
        check(a.state()==BREAK&&a.view.allowed()==0,"incoming does not change permissions");
        a.peers.sharing(first.id(),true);
        check(a.view.allowed()==1&&a.view.friends().get(0).acknowledged()==0,"permission is not a post");
        a.peers.refresh(WORK);
        var sent=a.view.friends().get(0);
        check(sent.approved()&&sent.acknowledged()==now&&sent.outgoing()==WORK&&sent.state()==BREAK,"local and incoming differ");
        now+=240_000;a.failNext=true;a.peers.refresh(WORK);
        var failed=a.view.friends().get(0);
        check(failed.acknowledged()==sent.acknowledged()&&failed.sendFailed()&&failed.outgoing()==CLEAR
            &&Nearby.localStatus(failed,true).equals("Gönderilemedi"),"failure survives older success");
        a.peers.protection(true);
        int count=a.posts;
        check(a.state()==CLEAR&&b.state()==CLEAR,"lock clears in both directions");
        a.connect(false);a.peers.refresh(WORK);a.connect(true);
        check(a.posts==count&&a.view.allowed()==1,"no queued activity on reconnect while locked");
        a.peers.protection(false);
        check(a.state()==CLEAR&&b.state()==CLEAR&&a.posts==count,"unlock needs new sample");
        a.peers.refresh(WORK);a.share(true);
        check(b.state()==WORK&&c.state()==WORK&&d.state()==WORK&&a.view.allowed()==3,"all enabled separately");
        a.connect(false);
        check(a.view.allowed()==3&&Nearby.localStatus(a.view.friends().get(0),false).equals("Çevrimdışı"),"permissions survive disconnect");
        a.peers.stopSharing();a.start();
        check(a.view.allowed()==0&&a.view.friends().stream().allMatch(Peers.Person::approved),"stop all persists, no automatic opt-in");
        a.connect(true);count=a.posts;
        check(b.state()==CLEAR&&c.state()==CLEAR&&d.state()==CLEAR,"offline withdrawal");
        now+=240000;a.peers.refresh(WORK);
        check(a.posts==count,"no post after stop all");
        a.peers.sharing(first.id(),true);a.connect(false);
        a.peers.refresh(CLEAR);a.connect(true);
        check(a.view.friends().get(0).acknowledged()==0&&b.state()==CLEAR,"pause clears timestamp");
        for(Endpoint e:List.of(a,b,c,d))e.peers.stop().join();
    }
    private static void sendSample(Endpoint from,Board board){
        var activity=Nearby.activity(board,now);
        from.peers.refresh(activity.state(),now,activity.until());
    }
    private static void simultaneous(Path root)throws Exception{
        var a=new Endpoint(root);var b=new Endpoint(root);a.pair(b);
        try(Board board=new Board(root.resolve("simultaneous"))){
            var focus=Ink.item("ink.pomodoro",new java.awt.Point());
            var one=Ink.item("ink.timer",new java.awt.Point());
            var two=Ink.item("stopwatch",new java.awt.Point());
            focus.content.setProperty("time.phase","1");one.content.setProperty("time.duration0","3000");
            for(var x:List.of(focus,one,two)){
                x.content.setProperty("time.state","running");x.content.setProperty("time.start",""+now);
            }
            board.items.add(focus);board.items.add(one);sendSample(a,board);
            check(b.state()==CLEAR,"no consent");a.share(true);
            check(b.state()==WORK,"work outranks break");
            int sent=a.posts;
            for(int n=0;n<50;n++){
                board.items.add(two);sendSample(a,board);
                board.items.remove(two);sendSample(a,board);
            }
            check(a.posts==sent&&b.state()==WORK,"stopping a second watch is silent");
            check(Nearby.activity(board,now).until()==now+3000,"remaining timer controls local validity");
            now+=3000;sendSample(a,board);
            check(a.posts==sent+1&&b.state()==BREAK,"last work ends on running break");
            focus.content.setProperty("time.state","idle");now+=100;sendSample(a,board);
            check(a.posts==sent+2&&b.state()==CLEAR,"only one withdrawal");
        }
        a.peers.stop().join();b.peers.stop().join();
    }
    private static void stress(Path root)throws Exception{
        var a=new Endpoint(root);var b=new Endpoint(root);a.pair(b);a.share(true);
        now+=1000;a.connect(false);int before=a.posts;
        a.peers.refresh(WORK);
        now+=301000;a.connect(true);
        check(a.posts==before&&b.state()==CLEAR,"reconnected sender replayed stale offline work");
        a.connect(false);a.peers.refresh(WORK,now,now+300);now+=300;a.connect(true);
        check(a.posts==before&&b.state()==CLEAR,"timer expired before reconnect");
        a.peers.refresh(BREAK,now-6000,Long.MAX_VALUE);
        check(a.posts==before&&b.state()==CLEAR,"queued sample after wake");
        a.peers.refresh(WORK);
        check(a.posts==before+1&&b.state()==WORK,"fresh activity");
        now+=239999;a.peers.refresh(WORK);
        check(a.posts==before+1,"no duplicate heartbeat");
        now++;a.peers.refresh(WORK);check(a.posts==before+2,"240 second heartbeat");
        now+=299999;b.peers.refresh(CLEAR);check(b.state()==WORK,"before expiry");
        now++;b.peers.refresh(CLEAR);check(b.state()==CLEAR,"300 second expiry");
        b.connect(false);now+=500;a.peers.refresh(BREAK);
        now+=1000;a.peers.refresh(CLEAR);now+=1000;b.connect(true);
        check(b.state()==CLEAR,"disconnect clears the previous local status");
        now+=1000;a.peers.refresh(WORK);check(b.state()==WORK,"fresh work after reconnect");
        b.peers.protection(true);check(b.state()==CLEAR,"sleep hides status");
        now+=1000;a.peers.refresh(BREAK);String topic=a.route,old=a.packet;
        now+=1000;b.peers.protection(false);b.receive.accept(topic,old);check(b.state()==CLEAR,"sleep replay");
        a.peers.protection(true);a.connect(false);a.peers.refresh(WORK);a.start();now+=601000;
        before=a.posts;a.connect(true);
        check(a.posts==before&&b.state()==CLEAR&&a.view.allowed()==1,"restart restores permission only");
        a.peers.refresh(WORK);check(b.state()==WORK,"fresh sample after restart");
        a.peers.stop().join();b.peers.stop().join();
    }
    private static void layout(){
        var area=new Rectangle(-900,12,800,580);
        check(Nearby.fit(new Dimension(484,730),area,17).equals(new Dimension(501,580)),"work-area height");
        check(Nearby.fit(new Dimension(434,350),area,17).equals(new Dimension(474,350)),"ordinary fit");
        JPanel body=new JPanel(),info=new JPanel();
        body.setPreferredSize(new Dimension(404,390));info.setPreferredSize(new Dimension(400,174));
        var pane=Nearby.scroll(body,info);pane.setSize(445,430);Cards.layout(pane);
        check(pane.getVerticalScrollBar().isVisible()&&!pane.getHorizontalScrollBar().isVisible(),"visible vertical scroll");
        pane.getVerticalScrollBar().setValue(1000);
        check(pane.getViewport().getViewRect().getMaxY()>=info.getY()+info.getHeight(),"details reachable");
    }
    public static void main(String[] args)throws Exception{
        var root=Files.createTempDirectory("nearby-recovery-");
        try{
            simultaneous(root);stress(root);recover(root);permission(root);SwingUtilities.invokeAndWait(PeerRecoveryTest::layout);
            System.out.println("Yakınlar · three friends, disconnect, expiry, cooldown, late replies, restart, removal and layout passed");
        }finally{
            try(var paths=Files.walk(root)){for(Path p:paths.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(p);}
        }
    }
}
