package orbit;

import java.awt.Point;
import java.nio.file.*;
import java.util.*;
import javax.swing.*;
import static orbit.PeerWire.*;
import static orbit.ToolsTest.check;

/** All catalogue designs, no network, system account or real timers. */
public class PresenceSourcesTest {
    private static final long NOW=1_800_000_000_000L;
    private static final Set<String> clocks=Set.of("ink.timer","timer","ink.pomodoro","pomodoro","stopwatch");
    private static Board.Item running(String key,long now){
        var item=Ink.item(key,new Point(0,0));
        item.content.setProperty("time.state","running");item.content.setProperty("time.start",""+now);
        return item;
    }
    private static void sources(Board b){
        check(Ink.catalog.size()==47,"catalog count");
        int eligible=0;
        for(String key:Ink.catalog){
            b.items.clear();
            var item=running(key,NOW);
            // Deliberately add timer-shaped fields to unrelated cards.
            item.content.setProperty(TaskFocus.KEY+"until",""+(NOW+100000));
            b.items.add(item);
            var saved=b.snapshot();
            check(Nearby.sample(b,NOW)==(clocks.contains(key)?WORK:CLEAR),"kind "+key);
            check(saved.equals(b.snapshot()),"passive sample");
            if(clocks.contains(key)){
                eligible++;item.compact=true;item.locked=true;
                check(Nearby.sample(b,NOW+1000)==WORK,"layout "+key);
                item.content.setProperty("time.state","idle");
                check(Nearby.sample(b,NOW+1000)==CLEAR,"pause "+key);
                item.content.setProperty("time.state","done");
                check(Nearby.sample(b,NOW+1000)==CLEAR,"finished "+key);
            }else if(Ink.base(key).equals("tasks")){
                eligible++;
                var p=item.content;p.remove(TaskFocus.KEY+"until");p.setProperty("item.0","0Example");p.setProperty("item.size","1");
                var card=new Tools.Card("tasks",p,()->{},false);
                long[] clock={NOW};
                TaskList tasks=new TaskList(card,()->clock[0]);Ink.apply(card,Ink.pick(key));
                tasks.choose(0);check(Nearby.sample(b,NOW)==CLEAR,"draft "+key);
                tasks.start();check(Nearby.sample(b,NOW)==WORK,"task "+key);
                check(Nearby.sample(b,NOW+6000)==CLEAR,"unobserved gap "+key);
                tasks.focus.pause();check(Nearby.sample(b,NOW)==CLEAR,"paused task "+key);
                tasks.focus.resume();check(Nearby.sample(b,NOW)==WORK,"resumed task "+key);
                card.dispose();
            }
        }
        check(eligible==7,"five clocks and two task faces");
    }
    private static void priority(Board b){
        var study=running("ink.pomodoro",NOW);study.content.setProperty("time.phase","1");
        var one=running("timer",NOW);var two=running("stopwatch",NOW);
        Random random=new Random(20);
        for(int n=0;n<4096;n++){
            int bits=n%8;
            b.items.clear();if((bits&1)>0)b.items.add(study);if((bits&2)>0)b.items.add(one);if((bits&4)>0)b.items.add(two);
            Collections.shuffle(b.items,random);
            check(Nearby.sample(b,NOW)==((bits&6)>0?WORK:bits==1?BREAK:CLEAR),"priority "+n);
            check(Nearby.sample(b,NOW+300000)==((bits&4)>0?WORK:CLEAR),"expiry "+n);
        }
        check(TimeCards.history().endingAfter(0).isEmpty(),"sampling never creates work time");
    }
    private static void invalid(Board b){
        for(String key:clocks){
            b.items.clear();var item=running(key,NOW+1);b.items.add(item);
            check(Nearby.sample(b,NOW)==CLEAR,"future start "+key);
            item.content.remove("time.start");check(Nearby.sample(b,NOW)==CLEAR,"missing start "+key);
            item.content.setProperty("time.start","invalid");check(Nearby.sample(b,NOW)==CLEAR,"bad start "+key);
            item.content.setProperty("time.start",""+NOW);
            TimeCards.privacy(true);check(Nearby.sample(b,NOW)==CLEAR,"session lock "+key);
            TimeCards.privacy(false);check(Nearby.sample(b,NOW)==WORK,"fresh unlocked sample");
        }
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("presence-test-");
        try{
            try(Board b=new Board(root)){
                TimeCards.initialize(root);
                SwingUtilities.invokeAndWait(()->{sources(b);priority(b);invalid(b);});
                b.items.clear();b.items.add(running("timer",NOW));b.save(b.snapshot());
            }
            try(Board b=new Board(root)){
                check(Nearby.sample(b,NOW+1)==WORK&&Nearby.sample(b,NOW+300000)==CLEAR,"restored source and expiration");
            }
            System.out.println("Presence · 47 appearances, 7 actual starters, 4096 combinations, invalid start, lock and restart passed");
        }finally{
            try(var files=Files.walk(root)){for(var p:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(p);}
        }
    }
}
