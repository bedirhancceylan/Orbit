package orbit;

import javax.swing.*;
import java.awt.Graphics2D;
import java.awt.event.MouseEvent;
import java.awt.image.BufferedImage;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.*;
import java.util.*;

/** Offline tests. No system audio, Windows shell, desktop or real-time waits. */
public final class TimeTest {
    private static int count;
    private static void check(boolean ok,String name) {
        if (!ok) throw new AssertionError(name);
        count++;
    }
    private static void timer() {
        for (String s:new String[]{"90","90:00","1:30:00"," 90 "}) check(TimeModel.parse(s)==5400000,s);
        check(TimeModel.parse("0:30")==30000 && TimeModel.parse("26:20")==1580000,"time format");
        check(TimeModel.parse("24:00:00")==86400000 && TimeModel.parse("0:01")==1000,"duration limits");
        for (String s:new String[]{"",":12","1:60","00","-1","xyz","24:00:01","1:2:3:4","1441","90000000"}) {
            try {TimeModel.parse(s);throw new AssertionError(s);} catch (IllegalArgumentException ok) {count++;}
        }
        TimeHistory history=new TimeHistory(null);
        Properties data=new Properties();
        data.setProperty("time.duration0","5400000");
        TimeModel a=new TimeModel("timer",data,history), b=new TimeModel("timer",new Properties(),history);
        a.toggle(10000);
        check(b.value(11000)==300000 && !b.running(),"separate cards");
        check(a.deadline()==5410000 && a.value(11000)==5399000,"absolute deadline");
        a.toggle(11000);
        check(!a.running() && a.value(200000)==5399000,"pause");
        a.toggle(200000);
        TimeModel restored=new TimeModel("timer",data,history);
        check(restored.running() && restored.deadline()==5599000 && restored.value(500000)==5099000,"restore");
        check(restored.expire(5598999).isEmpty(),"not early");
        check(restored.expire(5599000).getAsLong()==5599000 && restored.done(),"expired");
        check(restored.audible(5599000,5659000) && !restored.audible(5599000,5659001),"missed alarm window");
        check(new TimeModel("timer",data,history).expire(5600000).isEmpty(),"no duplicate");
        restored.toggle(5700000);
        check(restored.value(5700000)==5400000 && restored.running(),"restart");
        restored.reset(5700001);
        check(!restored.running() && restored.value(6000000)==5400000,"reset");
        check("0:01".equals(TimeModel.clock(1,false)) && "1:30:00".equals(TimeModel.clock(5400000,false)),"ceil");
    }
    private static void stopwatch() {
        Properties p=new Properties();
        TimeModel a=new TimeModel("stopwatch",p,new TimeHistory(null));
        a.toggle(1000);
        check(a.split(3200) && !a.split(3200),"lap dedupe");
        a.toggle(3300);
        TimeModel b=new TimeModel("stopwatch",p,new TimeHistory(null));
        check(!b.running() && b.value(9999)==2300 && b.laps().equals(List.of(2200L)),"watch persistence");
        b.toggle(12000);
        check(b.split(12100) && b.laps().get(1)==2400,"lap after pause");
        b.reset(14000);
        check(b.laps().isEmpty() && b.value(15000)==0,"clear laps");
    }
    /** Recorded and running time of one topic on one day. */
    private static long net(TimeHistory history,LocalDate day,Collection<TimeModel> live,long now,String topic) {
        return Rhythm.day(history,live,ZoneId.of("Europe/Istanbul"),day,now).pieces().stream()
            .filter(p->topic.equals(p.topic())).mapToLong(StudyTopics.Piece::net).sum();
    }
    private static void study(Path path) {
        TimeHistory history=new TimeHistory(path);
        Properties p=new Properties();
        p.setProperty("time.label","Bilgisayar ağları");
        p.setProperty("time.duration0","120000");
        ZoneId zone=ZoneId.of("Europe/Istanbul");
        LocalDate day=LocalDate.of(2026,12,27);
        long now=day.atTime(23,59).atZone(zone).toInstant().toEpochMilli();
        TimeModel focus=new TimeModel("pomodoro",p,history);
        focus.toggle(now);
        check(net(history,day,List.of(focus),now+1000,focus.topic())==1000,"live history");
        focus.toggle(now+30000);
        focus.toggle(now+40000);
        TimeModel restored=new TimeModel("pomodoro",p,history);
        check(restored.expire(now+130000).isPresent() && !restored.studying() && restored.running(),"auto-break");
        check(net(history,day,List.of(),now+1000000,focus.topic())==50000,"midnight previous day");
        TimeHistory reloaded=new TimeHistory(path);
        check(net(reloaded,day.plusDays(1),List.of(),now+1000000,focus.topic())==70000,"midnight next day");
        check(reloaded.recent().equals(List.of("Bilgisayar ağları")),"subject persisted");
        restored.skip(now+140000);
        check(restored.studying() && restored.running(),"skip break");
        restored.expire(now+960000);
        check(!restored.running() && restored.phase()==3,"sleep does not invent hours");
        check(net(history,day.plusDays(1),List.of(),now+1000000,focus.topic())==190000,"focus only");
        for(int i=0;i<4;i++) restored.skip(now+970000);
        check(restored.phase()==7 && restored.length()==900000,"long break");
        restored.skip(now+970000);
        check(restored.phase()==0 && restored.studying(),"repeat rounds");
        p.setProperty("time.auto","false");
        restored.toggle(now+980000);
        restored.expire(now+1100000);
        check(!restored.running() && restored.phase()==1,"manual transition");
    }
    private static void ui(Path path) {
        TimeCards.initialize(path);
        for (String kind:new String[]{"timer","pomodoro","stopwatch"}) {
            int[] saves={0};
            Properties data=new Properties();
            JComponent demo=TimeCards.create(kind,data,()->saves[0]++,true);
            demo.setSize(320,168);
            click(demo,60,60);
            check(data.isEmpty() && saves[0]==0,"inert preview "+kind);
            TimeCards.dispose(demo);
            JComponent card=TimeCards.create(kind,data,()->saves[0]++,false);
            card.setSize(320,168);
            BufferedImage image=new BufferedImage(320,168,BufferedImage.TYPE_INT_ARGB);
            Graphics2D g=image.createGraphics();
            card.paint(g);
            if (kind.equals("timer")) {
                click(card,233,140);
                check("1500000".equals(data.getProperty("time.duration0")),"25 minute preset");
            }
            click(card,60,60);
            g.dispose();
            check("running".equals(data.getProperty("time.state")),"play "+kind);
            TimeCards.dispose(card);
            int old=saves[0];click(card,60,60);
            check(old==saves[0],"disposed "+kind);
        }
        for (int i=0;i<4;i++) check(TimeChime.tone(i).length==44100 && !Arrays.equals(TimeChime.tone(i),new byte[44100]),"sound "+i);
    }
    private static void retryHistory(Path path)throws Exception{
        Path dir=Files.createTempDirectory(path,"retry-");
        Path file=dir.resolve("focus-history.tsv");
        try{
            var history=new TimeHistory(dir);
            Files.createDirectory(file); // a temporary write failure, independent of OS permissions
            history.save(new TimeHistory.Entry("test",1000,2000,"Offline"));
            check(history.warning()&&!history.flush(),"Quit must notice unsaved history");
            Files.delete(file);
            check(history.flush()&&!history.warning(),"Recovery failed");
            check(history.flush()&&Files.readAllLines(file).size()==1,"Retry duplicated history");
            check(new TimeHistory(dir).recent().equals(List.of("Offline")),"Recovered subject lost");
        }finally{
            Files.deleteIfExists(file);
            Files.deleteIfExists(dir);
        }
    }
    private static void click(JComponent card,int x,int y) {
        card.dispatchEvent(new MouseEvent(card,MouseEvent.MOUSE_CLICKED,100,0,x,y,1,false,MouseEvent.BUTTON1));
    }
    public static void main(String[] args) throws Exception {
        Path root=Files.createTempDirectory("OrbitTimeTest");
        try {
            timer();stopwatch();study(root);retryHistory(root);SwingUtilities.invokeAndWait(()->ui(root));
            System.out.println("TimeTest · "+count+" checks passed");
        } finally {
            Files.deleteIfExists(root.resolve("focus-history.tsv"));
            Files.deleteIfExists(root);
        }
    }
}
