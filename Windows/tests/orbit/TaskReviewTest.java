package orbit;

import java.awt.*;
import java.awt.event.*;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import javax.swing.*;

import static orbit.ToolsTest.*;

/** Verified work is stored on pause. Ending the session is a separate decision. */
public final class TaskReviewTest {
    private static long now;
    private static void advance(TaskFocus t,int seconds){
        for(int i=0;i<seconds;i++){now+=1000;t.observe();}
    }
    private static boolean label(Container root,String text){
        for(Component c:root.getComponents()){
            if(c instanceof JLabel l&&text.equals(l.getText())){
                check(l.getFontMetrics(l.getFont()).stringWidth(text)<=l.getWidth(),"clipped label "+text);
                return true;
            }
            if(c instanceof Container nested&&label(nested,text))return true;
        }
        return false;
    }
    private static void click(Tools.Card card,String key){
        Cards.layout(card);
        var b=find(card,JButton.class,Ui.t(key));
        check(b!=null&&b.isEnabled()&&b.isVisible(),"action "+key);
        check(b.getFontMetrics(b.getFont()).stringWidth(b.getText())<=b.getWidth()-b.getInsets().left-b.getInsets().right,
            "clipped button "+b.getText());
        b.doClick(0);
    }
    private static Tools.Card create(Properties data,boolean ink){
        var c=new Tools.Card("tasks",data,()->{},false);
        new TaskList(c,()->now);Ink.apply(c,ink);c.setSize(Cards.size("tasks"));Cards.layout(c);
        return c;
    }
    private static void scenario(Path dir,boolean ink,boolean fail,boolean escape)throws Exception{
        Files.createDirectories(dir);
        Path file=dir.resolve("focus-history.tsv"),backup=dir.resolve("earlier.tsv");
        String prior="old\t1000\t2000\tOlder";
        Files.writeString(file,prior);
        TimeCards.initialize(dir);now=LocalDate.now().atTime(14,0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli();
        var p=new Properties();p.setProperty("item.size","1");p.setProperty("item.0","0Sunum");
        var c=create(p,ink);var t=TaskFocus.from(c);
        t.draft(0);check(t.start("Sunum",1500000),"start");String id=t.identity();
        advance(t,600);
        if(fail){Files.move(file,backup);Files.createDirectory(file);}
        click(c,"Bitir");Cards.layout(c);
        if(fail){
            check(t.stage()==TaskFocus.Stage.FAILED&&label(c,Ui.t("Süre kaydedilemedi")),"write error before confirmation");
            check(!label(c,Ui.en()?"10 min saved":"10 dk kaydedildi")&&find(c,JButton.class,Ui.t("Bitti"))==null,"no early success");
            click(c,"Tekrar dene");
            check(t.stage()==TaskFocus.Stage.FAILED,"still unavailable");
            c.dispose();
            Files.delete(file);Files.move(backup,file);
            TimeCards.initialize(dir);p=(Properties)p.clone();c=create(p,ink);t=TaskFocus.from(c);
            check(t.identity().equals(id)&&t.stage()==TaskFocus.Stage.FAILED,"retry survives reopen");
            click(c,"Tekrar dene");Cards.layout(c);
        }
        check(t.stage()==TaskFocus.Stage.CONFIRM,"end still requires confirmation");
        check(label(c,Ui.en()?"You worked for 10 min. End session?":"10 dk çalıştın. Turu bitir?"),"honest review");
        check(Files.readString(file).startsWith(prior+"\n"),"existing final row preserved");
        check(new TimeHistory(dir).recorded(id)==600000,"first pause persisted");
        now+=60000;
        if(escape)c.getActionForKeyStroke(KeyStroke.getKeyStroke("ESCAPE")).actionPerformed(new ActionEvent(c,0,""));
        else click(c,"Duraklatılmış bırak");
        check(t.stage()==TaskFocus.Stage.PAUSED&&t.worked()==600000,"paused, not completed");
        now+=60000;click(c,"Sürdür");advance(t,180);
        click(c,"Bitir");Cards.layout(c);
        check(label(c,Ui.en()?"You worked for 13 min. End session?":"13 dk çalıştın. Turu bitir?"),"13 minutes");
        check(t.remaining()==720000,"unused");
        click(c,"Bitir");Cards.layout(c);
        check(t.stage()==TaskFocus.Stage.DONE&&label(c,Ui.en()?"13 min saved":"13 dk kaydedildi"),"completion");
        check(t.finish()&&"0Sunum".equals(p.getProperty("item.0")),"one finish, task open");
        c.dispose();TimeCards.initialize(dir);c=create(p,ink);
        var history=TimeCards.history();
        var spans=history.endingAfter(2000);
        check(!history.warning()&&history.recorded(id)==780000&&spans.size()==2,"reopened 780 seconds");
        check(spans.get(1).from()-spans.get(0).to()==120000,"pause excluded");
        check(Files.readAllLines(file).size()==3&&TaskFocus.from(c).stage()==TaskFocus.Stage.LIST,"no replay");c.dispose();
    }
    private static void replay(Path dir,boolean natural)throws Exception{
        Files.createDirectories(dir);
        Path file=dir.resolve("focus-history.tsv");
        TimeCards.initialize(dir);Files.createDirectory(file);
        var data=new Properties();var card=create(data,false);var task=TaskFocus.from(card);
        task.draft(0);task.start("Ders",natural?5000:60000);advance(task,5);
        if(!natural)task.pause();
        check(task.stage()==TaskFocus.Stage.FAILED,"pause or natural end write error");
        String id=task.identity();var pending=TimeCards.history().unsaved(id);
        check(pending!=null&&!data.containsValue("Ders"),"no task label in pending snapshot");
        var stale=(Properties)data.clone();
        Files.delete(file);
        // The same write completed externally before Retry. It must not be repeated.
        Files.writeString(file,pending.id()+"\t"+pending.from()+"\t"+pending.to()+"\tDers\n");
        click(card,"Tekrar dene");task.retry();
        check(task.stage()==(natural?TaskFocus.Stage.DONE:TaskFocus.Stage.PAUSED),"resume the original intention");
        card.dispose();TimeCards.initialize(dir);
        var restored=create(stale,false);TaskFocus.from(restored).finish();restored.dispose();
        check(new TimeHistory(dir).recorded(id)==5000&&Files.readAllLines(file).size()==1,"stale snapshot is idempotent");
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("review-task-");
        try{
            SwingUtilities.invokeAndWait(()->{
                try{
                    replay(root.resolve("auto"),true);replay(root.resolve("paused"),false);
                    for(Ui.Mode mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
                        Ui.activate(mode);
                        for(boolean ink:new boolean[]{true,false})for(boolean fail:new boolean[]{true,false})
                            scenario(root.resolve(mode+"-"+ink+"-"+fail),ink,fail,ink);
                    }
                }catch(Exception ex){throw new RuntimeException(ex);}
            });
            System.out.println("Task review · 600 + 180 seconds, 120 excluded, two writes, failed retries, reopen, TR/EN and two faces passed");
        }finally{
            try(var files=Files.walk(root)){for(var path:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(path);}
        }
    }
}
