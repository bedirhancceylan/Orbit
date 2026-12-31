package orbit;

import java.io.IOException;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.CompletableFuture;
import java.util.function.*;
import static orbit.PeerWire.*;

/** A withdrawn permission stays withdrawn, whatever the disk does. Local time and in-memory endpoints only. */
public final class PeerWithdrawalTest {
    private static final List<Device> devices=new ArrayList<>();
    private static final List<String[]> sent=new ArrayList<>();
    private static long now=1_700_000_000_000L;
    private static void check(boolean ok,String detail){if(!ok)throw new AssertionError(detail);}
    private static final class Device implements Peers.Relay {
        final Path home;
        PeerStore store;
        Set<String> channels=Set.of();
        BiConsumer<String,String> receive;
        Consumer<Boolean> status;
        boolean refusing,unmarkable,available=true;
        int posts;
        long arrival=1;
        CompletableFuture<Boolean> delayed;
        Peers peers;
        Peers.View view;
        Device(Path root)throws Exception{
            home=Files.createDirectory(root.resolve("device"+devices.size()));devices.add(this);start();
        }
        /** A new run. The previous one ended without another write. */
        void start(){
            store=new PeerStore(home){
                @Override void write(Properties p)throws IOException{if(refusing)throw new IOException("full");super.write(p);}
                @Override boolean withhold(){return !unmarkable&&super.withhold();}
            };
            peers=new Peers(store,this,()->now,v->view=v);
        }
        public Peers.ServiceTime serviceTime(){return new Peers.ServiceTime(1,++arrival);}
        public void listen(Set<String> routes,BiConsumer<String,String> reader,Consumer<Boolean> listener){
            channels=Set.copyOf(routes);receive=reader;status=listener;listener.accept(available&&!channels.isEmpty());
        }
        public CompletableFuture<Boolean> post(String topic,String body){
            posts++;sent.add(new String[]{topic,body});deliver(topic,body);
            var next=delayed;delayed=null;
            return next!=null?next:CompletableFuture.completedFuture(true);
        }
        void connect(boolean online){available=online;status.accept(online);}
        void pair(Device other){
            peers.begin("","");other.peers.begin(view.invitation(),"Ada");peers.accept("Kişi "+view.friends().size());
        }
        UUID id(int index){return view.friends().get(index).id();}
        boolean sharing(int index){return view.friends().get(index).sharing();}
        int sees(){return view.friends().get(0).state();}
        boolean stored(UUID id)throws IOException{return Boolean.parseBoolean(store.read().getProperty(id+".share"));}
        /** A plain file takes the place of the folder, so nothing below it can change. */
        void away(boolean value)throws IOException{
            Path other=home.resolveSibling(home.getFileName()+".away");
            if(value){Files.move(home,other);Files.createFile(home);}
            else{Files.delete(home);Files.move(other,home);}
        }
        Path mark(){return home.resolveSibling(home.getFileName()+".nearby-off");}
    }
    private static void deliver(String topic,String body){
        for(Device d:List.copyOf(devices))if(d.available&&d.channels.contains(topic))d.receive.accept(topic,body);
    }
    private static void seconds(int count,Device a,Device... others){
        for(int i=0;i<count;i++){now+=1000;a.peers.refresh(WORK);for(Device d:others)d.peers.refresh(CLEAR);}
    }
    private static Device[] group(Path root,boolean both)throws Exception{
        var a=new Device(root);var b=new Device(root);var c=new Device(root);
        a.pair(b);a.pair(c);
        a.peers.sharing(a.id(0),true);if(both)a.peers.sharing(a.id(1),true);
        a.peers.refresh(WORK);
        check(b.sees()==WORK&&c.sees()==(both?WORK:CLEAR),"only the permitted friend");
        return new Device[]{a,b,c};
    }
    private static void restart(Path root)throws Exception{
        var g=group(root,false);var a=g[0];var b=g[1];var c=g[2];UUID first=a.id(0);
        // The last status is still on its way when the permission is withdrawn.
        var late=new CompletableFuture<Boolean>();a.delayed=late;now+=1000;a.peers.refresh(BREAK);
        int posts=a.posts;a.refusing=true;now+=1000;
        a.peers.sharing(first,false);late.complete(true);
        check(a.posts==posts+1&&b.sees()==CLEAR,"withdrawal leaves at once");
        check(a.view.unsaved()&&a.view.notice().equals(Peers.WITHHELD),"marked for the next start");
        var old=new ArrayList<>(sent);Collections.reverse(old);old.addAll(sent);
        for(var packet:old)deliver(packet[0],packet[1]);
        seconds(300,a,b,c);
        check(a.posts==posts+1&&b.sees()==CLEAR&&c.sees()==CLEAR,"nothing is shared again in this run");
        check(a.stored(first),"the file still holds the old permission");
        // Orbit ended here. The disk works again.
        a.refusing=false;a.start();
        check(!a.sharing(0)&&!a.sharing(1)&&a.view.friends().get(0).approved(),"next start shares nothing");
        check(a.view.notice().equals(Peers.RESTORED)&&!a.view.unsaved(),"and says so");
        check(!a.stored(first)&&!a.store.withheld(),"off is saved, the mark is gone");
        posts=a.posts;seconds(300,a,b,c);
        check(a.posts==posts&&b.sees()==CLEAR&&c.sees()==CLEAR,"silent after the restart");
        a.peers.sharing(first,true);
        check(b.sees()==WORK&&c.sees()==CLEAR&&a.view.notice().isEmpty(),"a new choice works");
        a.start();check(a.sharing(0)&&!a.sharing(1),"and is kept");
    }
    private static void others(Path root)throws Exception{
        var g=group(root,true);var a=g[0];var b=g[1];var c=g[2];UUID first=a.id(0);
        a.refusing=true;now+=1000;a.peers.sharing(first,false);
        check(b.sees()==CLEAR&&c.sees()==CLEAR&&a.view.friends().get(1).outgoing()==CLEAR,"paused for everyone");
        int remaining=a.view.remaining();seconds(100,a,b,c);
        check(a.view.remaining()==remaining,"trying again costs no message");
        a.refusing=false;seconds(31,a,b,c);
        check(!a.view.unsaved()&&a.view.notice().isEmpty()&&!a.stored(first)&&!a.store.withheld(),"saved by itself");
        check(b.sees()==CLEAR&&c.sees()==WORK,"only the remaining permission returns");
        a.start();check(!a.sharing(0)&&a.sharing(1),"the other choice was not lost");
    }
    private static void folder(Path root)throws Exception{
        var g=group(root,true);var a=g[0];
        a.away(true);now+=1000;a.peers.stopSharing();
        check(a.view.notice().equals(Peers.WITHHELD)&&Files.exists(a.mark())&&Files.size(a.mark())==0,"mark beside the folder");
        check(g[1].sees()==CLEAR&&g[2].sees()==CLEAR,"withdrawn from both");
        a.away(false);a.start();
        check(a.view.friends().size()==2&&a.view.allowed()==0&&!Files.exists(a.mark()),"off after the restart");
    }
    private static void nothing(Path root)throws Exception{
        var g=group(root,false);var a=g[0];UUID first=a.id(0);
        a.refusing=a.unmarkable=true;
        now+=1000;a.peers.sharing(first,false);
        check(a.view.notice().equals(Peers.EXPOSED)&&g[1].sees()==CLEAR,"off now, and honest about the next start");
        a.peers.sharing(first,true);
        check(!a.sharing(0)&&a.view.notice().equals(Peers.EXPOSED),"an unsaved permission is not given");
        // This is what remains, and why the text does not promise more.
        check(a.stored(first)&&!a.store.withheld(),"nothing could be written");
        a.refusing=a.unmarkable=false;seconds(31,a,g[1],g[2]);
        check(!a.view.unsaved()&&!a.stored(first),"saved as soon as the disk allows");
    }
    private static void removal(Path root)throws Exception{
        var g=group(root,false);var a=g[0];
        a.refusing=true;now+=1000;a.peers.sharing(a.id(1),true);
        check(!a.sharing(1)&&!a.view.friends().get(1).approved()&&a.view.notice().equals(Peers.PAUSED)
            &&!a.store.withheld(),"no mark without a withdrawal");
        a.peers.remove(a.id(0));
        check(g[1].view.friends().isEmpty()&&a.store.withheld(),"removal is sent and marked");
        a.refusing=false;a.start();
        check(a.view.friends().size()==2&&a.view.allowed()==0,"a returning friend has no permission");
        a.peers.sharing(a.id(1),true);a.peers.refresh(WORK);check(g[2].sees()==WORK,"new permission");
        // Offline at first: the withdrawal waits for the connection, not for the disk.
        a.connect(false);a.refusing=true;now+=1000;a.peers.sharing(a.id(1),false);a.connect(true);
        check(g[2].sees()==CLEAR&&a.view.unsaved(),"withdrawn on reconnect while the disk still refuses");
    }
    public static void main(String[] args)throws Exception{
        var root=Files.createTempDirectory("nearby-withdrawal-");
        try{
            restart(root);others(root);folder(root);nothing(root);removal(root);
            for(String text:List.of(Peers.PAUSED,Peers.WITHHELD,Peers.EXPOSED,Peers.RESTORED))
                check(Strings.EN.get(text)!=null&&text.split("\n").length==Strings.EN.get(text).split("\n").length,"both languages");
            System.out.println("Yakınlar · withdrawal, refusing disk, marks, restart, removal and late messages passed");
        }finally{
            try(var paths=Files.walk(root)){for(Path p:paths.sorted(Comparator.reverseOrder()).toList()){
                p.toFile().setWritable(true);Files.deleteIfExists(p);
            }}
        }
    }
}
