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
            check(t.stage()==TaskFocus.Stage.FAILED&&label(c,Ui.t("Süre kaydedilemedi."))&&label(c,Ui.t("Kartı açık tutup tekrar dene.")),"write error before confirmation");
            check(!label(c,Ui.en()?"10 min saved":"10 dk kaydedildi")&&find(c,JButton.class,Ui.t("Bitti"))==null,"no early success");
            click(c,"Tekrar dene");
            check(t.stage()==TaskFocus.Stage.UNVERIFIED,"unreadable log does not retry forever");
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
    /** Another program holds the history. However often a try fails, the studied time can still be saved. */
    private static void held(Path dir)throws Exception{
        Files.createDirectories(dir);Path file=dir.resolve("focus-history.tsv"),backup=dir.resolve("earlier.tsv");
        Files.writeString(file,"old\t1000\t2000\tOlder\n");TimeCards.initialize(dir);
        now=LocalDate.now().atTime(14,0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli();
        var data=new Properties();data.setProperty("item.size","1");data.setProperty("item.0","0Sunum");var card=create(data,false);var t=TaskFocus.from(card);
        t.draft(0);t.start("Sunum",1500000);String id=t.identity();advance(t,600);
        Files.move(file,backup);Files.createDirectory(file);
        click(card,"Bitir");for(int i=0;i<3;i++){click(card,"Tekrar dene");Cards.layout(card);check(t.unverified()&&t.again()&&label(card,"Süre kaydedilemedi."),"still held "+i);}
        Files.delete(file);Files.move(backup,file);click(card,"Tekrar dene");
        check(t.stage()==TaskFocus.Stage.CONFIRM&&new TimeHistory(dir).recorded(id)==600000,"saved as soon as it is free "+t.stage());
        click(card,"Bitir");check(t.stage()==TaskFocus.Stage.DONE&&Files.readAllLines(file).size()==2,"once");card.dispose();
        // The same after Orbit was closed and opened again while the file was still held.
        now+=3600000;data.setProperty("item.0","0Sunum");card=create(data,false);t=TaskFocus.from(card);
        t.draft(0);t.start("Sunum",1500000);id=t.identity();advance(t,600);
        Files.move(file,backup);Files.createDirectory(file);click(card,"Bitir");card.dispose();
        TimeCards.initialize(dir);card=create(data,false);t=TaskFocus.from(card);
        check(t.unverified()&&t.again()&&label(card,"Süre kaydedilemedi."),"a new start offers another try");
        click(card,"Tekrar dene");check(t.unverified()&&t.again(),"still held after a new start");
        Files.delete(file);Files.move(backup,file);click(card,"Tekrar dene");
        check(t.stage()==TaskFocus.Stage.CONFIRM&&new TimeHistory(dir).recorded(id)==600000,"saved after a new start "+t.stage());
        card.dispose();
    }
    private static void names(){
        String title="Diferansiyel denklemler ödevinin ikinci bölümünü bitir, çözümleri temize çek ve ekiple paylaş",topic=TaskList.topic(title);
        check(topic.length()<=80&&topic.length()>60&&title.startsWith(topic+" "),"whole words "+topic);
        check(TaskList.topic("Ders").equals("Ders")&&TaskList.topic("📚".repeat(60)).equals("📚".repeat(40)),"no half letter "+TaskList.topic("📚".repeat(60)));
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
    private static void second(Path dir,boolean ink,String route)throws Exception{
        Files.createDirectories(dir);
        Path file=dir.resolve("focus-history.tsv"),backup=dir.resolve("previous.tsv");
        TimeCards.initialize(dir);
        now=LocalDate.now().atTime(14,0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli();
        var data=new Properties();data.setProperty("item.size","2");
        data.setProperty("item.0","0Sunum");data.setProperty("item.1","0Sunum");
        var card=create(data,ink);var t=TaskFocus.from(card);
        t.draft(1);t.start("Sunum",1500000);String id=t.identity();
        advance(t,600);t.pause();now+=120000;t.resume();advance(t,180);
        Files.move(file,backup);Files.createDirectory(file);
        t.review();Cards.layout(card);
        check(t.stage()==TaskFocus.Stage.FAILED,"second write fails");
        var queued=TimeCards.history().unsaved(id);
        check(queued.topic().equals("Sunum"),"live topic retained");
        Files.delete(file);Files.move(backup,file);
        boolean restart=!route.startsWith("live");
        boolean conflict=route.endsWith("conflict");
        boolean same=route.endsWith("same");
        if(conflict||same){
            long delta=conflict?1000:0;
            Files.writeString(file,queued.id()+"\t"+(queued.from()+delta)+"\t"+(queued.to()+delta)+"\tOriginal\n",StandardOpenOption.APPEND);
        }
        if(route.equals("bad"))Files.writeString(file,"bad row\n",StandardOpenOption.APPEND);
        String initial=Files.readString(file);
        if(restart){
            card.dispose();TimeCards.initialize(dir);
            data=(Properties)data.clone();data.setProperty("item.0","0Başka");data.setProperty("item.2","0Sunum");data.setProperty("item.size","3");
            if(route.equals("missing"))data.remove(TaskFocus.KEY+"from");
            if(route.equals("missing-id"))data.remove(TaskFocus.KEY+"id");
            if(route.equals("gap"))data.setProperty(TaskFocus.KEY+"elapsed","800000");
            card=create(data,ink);t=TaskFocus.from(card);
            check(!t.selected(0)&&!t.selected(1)&&!t.selected(2)&&!t.running(),"no task inferred");
            if(route.equals("restore")){
                check(TimeCards.history().recorded(id)==600000,"unconfirmed interval not logged before Retry");
                check(label(card,Ui.en()?"3 min is waiting to be saved.":"3 dk kaydedilmeyi bekliyor."),"only missing 3 minutes");
                check(label(card,Ui.en()?"The task name couldn’t be restored.":"Görev adı geri alınamadı."),"name not reconstructed");
            }
        }
        var untouched=(Properties)data.clone();
        if(t.stage()==TaskFocus.Stage.FAILED)click(card,"Tekrar dene");
        Cards.layout(card);
        if(conflict||route.startsWith("missing")||route.equals("gap")||route.equals("bad")){
            check(label(card,Ui.en()?"Couldn’t verify the entry.":"Kayıt doğrulanamadı."),"unverifiable "+route);
            check(find(card,JButton.class,Ui.t("Tekrar dene"))==null&&find(card,JButton.class,Ui.t("Bitti"))==null,"no loop");
            check(!t.finish()&&untouched.equals(data)&&Files.readString(file).equals(initial),"preserve both files");
            // Leaving a session that can never be verified is explicit and reversible until confirmed.
            click(card,"Turu bırak");Cards.layout(card);
            check(untouched.equals(data)&&label(card,Ui.t("Yarım kalan tur silinsin mi? Geçmişin korunur.")),"ask before discarding");
            click(card,"Vazgeç");Cards.layout(card);
            check(t.unverified()&&untouched.equals(data),"declined discard");
            click(card,"Turu bırak");click(card,"Turu sil");
            check(t.stage()==TaskFocus.Stage.LIST&&!t.occupied()
                &&data.stringPropertyNames().stream().noneMatch(k->k.startsWith(TaskFocus.KEY)),"card usable again "+route);
            check(Files.readString(file).equals(initial),"discard leaves history alone");
            t.draft(0);check(t.start("Yeni",60000),"new session after discard");advance(t,1);
        }else{
            if(route.equals("restore"))check(label(card,Ui.en()?"3 min saved under Focus.":"3 dk Odak olarak kaydedildi."),"verified generic topic");
            if(!same||!restart)check(t.stage()==TaskFocus.Stage.CONFIRM,"still needs confirmation");
            check(t.finish(),"confirmed");
            var disk=new TimeHistory(dir);var entries=disk.endingAfter(0);
            String topic=same?"Original":restart?"Odak":"Sunum";
            check(disk.recorded(id)==780000&&entries.size()==2,"one identity, two intervals");
            check(entries.get(0).topic().equals("Sunum")&&entries.get(0).to()-entries.get(0).from()==600000,"first topic untouched");
            check(entries.get(1).from()-entries.get(0).to()==120000&&entries.get(1).topic().equals(topic),"second topic "+route);
            check(TimeCards.history().endingAfter(0).equals(entries),"same topics in memory and on disk");
            check(Files.readAllLines(file).size()==2,"no duplicate");
        }
        check("0Sunum".equals(data.getProperty("item.1")),"task left open");card.dispose();
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("review-task-");
        try{
            SwingUtilities.invokeAndWait(()->{
                try{
                    names();held(root.resolve("held"));replay(root.resolve("auto"),true);replay(root.resolve("paused"),false);
                    for(Ui.Mode mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
                        Ui.activate(mode);
                        for(boolean ink:new boolean[]{true,false})
                            for(String route:List.of("live","restore","same","live-same","conflict","live-conflict","missing","missing-id","bad","gap"))
                                second(root.resolve(mode+"-"+ink+"-"+route),ink,route);
                        for(boolean ink:new boolean[]{true,false})for(boolean fail:new boolean[]{true,false})
                            scenario(root.resolve(mode+"-"+ink+"-"+fail),ink,fail,ink);
                    }
                }catch(Exception ex){throw new RuntimeException(ex);}
            });
            System.out.println("Task review · 600 + 180 s, 120 excluded, 40 second-span cases, original and generic topics, collisions, no replay, TR/EN passed");
        }finally{
            try(var files=Files.walk(root)){for(var path:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(path);}
        }
    }
}
