package orbit;

import java.awt.Point;
import java.nio.file.*;
import java.util.*;

/** An invented workspace for the update rehearsal, written and read by the classes of the installed Orbit itself.
 * seed HOME | dump HOME */
public final class Profile {
    private static final long MINUTE=60_000;
    public static void main(String[] args)throws Exception{
        Path home=Path.of(args[1]);
        if(args[0].equals("seed"))seed(home);else dump(home);
    }
    private static void seed(Path home)throws Exception{
        long now=System.currentTimeMillis(),day=86_400_000L;
        var history=new TimeHistory(Files.createDirectories(home));
        history.save(new TimeHistory.Entry("a",now-2*day,now-2*day+50*MINUTE,"CS 301"));
        history.save(new TimeHistory.Entry("b",now-day,now-day+35*MINUTE,"CS 310"));
        try(var board=new Board(home)){
            var timer=new Board.Item("timer",new Point(24,24));
            timer.content.setProperty("time.m0",Long.toString(90*MINUTE));
            new TimeModel("timer",timer.content,null).toggle(now);
            var paused=new Board.Item("timer",new Point(24,204));paused.locked=true;
            var clock=new TimeModel("timer",paused.content,null);clock.toggle(now-2*MINUTE);clock.toggle(now);
            var note=new Board.Item("note",new Point(24,384));note.content.setProperty("text","Kütüphane kartını yenile");
            board.items.addAll(List.of(timer,paused,note));
            board.save(board.snapshot());
        }
    }
    /** Everything a person would miss. Places, texts, counters and history, one line each, in a fixed order. */
    private static void dump(Path home)throws Exception{
        var lines=new TreeSet<String>();
        try(var board=new Board(home)){
            for(var item:board.items){
                String key=item.kind+" "+item.id;
                lines.add(key+" at "+item.preferredFrame().x+","+item.preferredFrame().y+" locked "+item.locked);
                for(String name:new TreeSet<>(item.content.stringPropertyNames()))lines.add(key+" "+name+"="+item.content.getProperty(name));
            }
        }
        Path history=home.resolve("focus-history.tsv");
        if(Files.exists(history))for(String line:Files.readAllLines(history))lines.add("history "+line.replace('\t','|'));
        System.out.println(String.join("\n",lines));
    }
}
