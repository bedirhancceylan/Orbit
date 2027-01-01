package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;
import javax.swing.*;

/** W48 / R1-07. Offline, synthetic intervals and a disposable local data directory only. */
public final class RhythmTest {
    private static int checks;
    static final ZoneId Z=ZoneId.of("Europe/Istanbul");
    static final LocalDate TODAY=LocalDate.of(2026,12,29);
    static long mark(int offset,int h,int m){return TODAY.plusDays(offset).atTime(h,m).atZone(Z).toInstant().toEpochMilli();}
    static final long NOW=mark(0,13,0),START=mark(0,9,0),MIN=60_000L;
    static void check(boolean test,String why){checks++;if(!test)throw new AssertionError(why);}
    /** The seven days that end today. They need no weekday to begin with, so a region changes nothing in a test. */
    static Rhythm.Week recent(TimeHistory history,Collection<TimeModel> live,ZoneId zone,long now,boolean locked){
        var opening=Instant.ofEpochMilli(now).atZone(zone).getDayOfWeek().plus(1);
        return Rhythm.week(history,live,zone,now,locked,null,opening);
    }
    static void writeDemo(Path dir){
        var h=new TimeHistory(dir);
        h.save(new TimeHistory.Entry("a",mark(-5,23,50),mark(-4,0,10),"Fizik"));
        h.save(new TimeHistory.Entry("b",mark(-2,12,20),mark(-2,12,45),"Matematik"));
        h.save(new TimeHistory.Entry("c",mark(-1,9,0),mark(-1,9,10),"Ders"));
        h.save(new TimeHistory.Entry("d",START,START+25*MIN,"Fizik"));
        h.save(new TimeHistory.Entry("e",START+15*MIN,START+35*MIN,"Matematik"));
        h.save(new TimeHistory.Entry("d",START,START+25*MIN,"Fizik"));
    }
    private static void net(Path dir)throws Exception{
        check(recent(new TimeHistory(dir),List.of(),Z,NOW,false).status()==Rhythm.Status.EMPTY,"no log");
        writeDemo(dir);
        Path file=dir.resolve("focus-history.tsv");
        check(Files.readAllLines(file).size()==5,"replay");
        TimeHistory history=new TimeHistory(dir);
        var report=recent(history,List.of(),Z,NOW,false);
        check(report.status()==Rhythm.Status.READY,"ready");
        long[] expected={-1,10,10,0,25,10,35};
        for(int i=0;i<7;i++){
            Rhythm.Day day=report.days().get(i);
            check(day.date().equals(TODAY.minusDays(6-i)),"date "+i);
            check(day.known()==(expected[i]>=0),"unknown or verified "+i);
            check(day.net()==Math.max(0,expected[i])*MIN,"actual "+i);
        }
        check(report.today().spans().size()==2,"distinct rows");
        check(report.today().spans().get(0).duration()==25*MIN,"first row");
        check(report.today().spans().get(1).duration()==20*MIN,"second row");
        check(report.days().get(1).spans().get(0).to()==mark(-4,0,0),"midnight end");
        check(report.days().get(2).spans().get(0).from()==mark(-4,0,0),"midnight start");
        check(recent(history,List.of(),Z,NOW,true).days().isEmpty(),"lock");
        var later=recent(history,List.of(),Z,NOW+9*86400000L,false);
        check(later.days().size()==7&&later.days().stream().allMatch(d->d.known()&&d.net()==0),"confirmed quiet week");
        Files.writeString(file,"invalid\n",StandardOpenOption.APPEND);
        var broken=recent(new TimeHistory(dir),List.of(),Z,NOW,false);
        check(broken.status()==Rhythm.Status.UNREADABLE&&broken.days().isEmpty(),"broken file is not zero");
    }
    static void live(Path root)throws Exception{
        TimeHistory h=new TimeHistory(root);
        var other=new TimeModel("timer",new Properties(),h);other.toggle(START);
        var breakClock=new TimeModel("pomodoro",new Properties(),h);breakClock.skip(START);breakClock.toggle(START);
        check(recent(h,List.of(other,breakClock),Z,NOW,false).status()==Rhythm.Status.EMPTY,"ordinary timer and break");
        var data=new Properties();
        var a=new TimeModel("pomodoro",data,h);a.toggle(START);
        var twin=new TimeModel("pomodoro",(Properties)data.clone(),h);
        var open=recent(h,List.of(a,twin),Z,START+5*MIN,false);
        check(open.today().net()==5*MIN&&open.today().spans().size()==1,"duplicate open entry");
        a.toggle(START+10*MIN);
        var paused=recent(h,List.of(a,twin),Z,START+30*MIN,false);
        check(paused.today().net()==10*MIN&&paused.today().spans().size()==1,"pause, persisted beats stale twin");
        a.toggle(START+30*MIN);
        check(recent(h,List.of(a),Z,START+35*MIN,false).today().net()==15*MIN,"resume");
        a.skip(START+35*MIN);
        check(recent(h,List.of(a),Z,START+37*MIN,false).today().net()==15*MIN,"break stays out");
    }
    private static void observe(TimeModel m,long from,long to){
        for(long t=from;t<=to;t+=1000)m.observe(t,false);
    }
    static void interruptions(Path root)throws Exception{
        var history=new TimeHistory(root);var data=new Properties();
        var a=new TimeModel("pomodoro",data,history);a.attach(START,false);a.toggle(START);
        observe(a,START,START+2*MIN);
        a.checkpoint(START+2*MIN);
        long deadline=a.deadline();
        var restored=new TimeModel("pomodoro",data,new TimeHistory(root));restored.attach(START+5*MIN,false);
        check(restored.running()&&restored.deadline()==deadline,"countdown deadline survived");
        observe(restored,START+5*MIN,START+7*MIN);
        restored.observe(START+7*MIN,true);restored.observe(START+9*MIN,false);
        observe(restored,START+9*MIN,START+10*MIN);
        restored.observe(START+13*MIN,false);
        observe(restored,START+13*MIN,START+14*MIN);
        restored.toggle(START+14*MIN);
        var saved=recent(new TimeHistory(root),List.of(),Z,NOW,false);
        check(saved.today().net()==6*MIN,"closed, locked and missed observations excluded");
        check(saved.today().spans().size()==4,"only confirmed rows");
        var late=new TimeModel("pomodoro",new Properties(),restored.history);late.toggle(START);late.attach(NOW,false);
        late.observe(NOW,false);late.expire(NOW);
        check(recent(new TimeHistory(root),List.of(),Z,NOW,false).today().net()==6*MIN,"recover after unattended deadline");
    }
    private static void daylight(Path root){
        var h=new TimeHistory(root);ZoneId berlin=ZoneId.of("Europe/Berlin");
        for(var day:List.of(LocalDate.of(2026,3,29),LocalDate.of(2026,10,25))){
            long start=day.atStartOfDay(berlin).toInstant().toEpochMilli();
            long end=day.plusDays(1).atStartOfDay(berlin).toInstant().toEpochMilli();
            h.save(new TimeHistory.Entry(day+" start",start,start+20*3600000L,"Ders"));
            h.save(new TimeHistory.Entry(day+" end",start+19*3600000L,end,"Ders"));
            var report=recent(h,List.of(),berlin,end,false);
            check(report.days().get(5).net()==end-start&&report.today().net()==0,"local day length, "+day);
        }
    }
    private static void goals(Path dir)throws Exception{
        var g=new Rhythm.Goal(dir);check(g.minutes()==0&&!g.unreadable(),"no invented goal");
        for(var raw:List.of("","0","1441","1.5","-3","2,5","saat")){
            try{Rhythm.Goal.parse(raw);throw new AssertionError("accepted "+raw);}catch(IllegalArgumentException valid){checks++;}
        }
        check(Rhythm.Goal.parse("1")==1&&Rhythm.Goal.parse("1440")==1440,"goal boundaries");
        g.save(30);check(new Rhythm.Goal(dir).minutes()==30,"goal persists");
        Path moved=dir.resolveSibling("old-goals");
        Files.move(dir,moved);Files.createFile(dir);
        try{g.save(45);throw new AssertionError("saved despite broken parent");}catch(IOException expected){checks++;}
        check(g.minutes()==30,"failed change preserves last committed preference");
        Files.delete(dir);Files.move(moved,dir);
        check(new Rhythm.Goal(dir).minutes()==30,"failed change left old file intact");
        g.save(0);check(new Rhythm.Goal(dir).minutes()==0,"delete preference");
    }
    static JComponent find(Container c,String name){
        for(var child:c.getComponents())if(child instanceof JComponent view){
            if(name.equals(view.getName()))return view;
            var next=find(view,name);if(next!=null)return next;
        }
        return null;
    }
    static String said(Container c,String name){return ((JLabel)find(c,name)).getText();}
    static void click(Container c,String n){
        JButton b=(JButton)find(c,n);check(b!=null&&b.isEnabled(),"button "+n);b.doClick(0);Cards.layout(c);
    }
    static BufferedImage draw(JComponent c,double scale){
        var image=new BufferedImage((int)(c.getWidth()*scale),(int)(c.getHeight()*scale),BufferedImage.TYPE_INT_ARGB);
        Graphics2D g=image.createGraphics();
        try{Cards.quality(g);g.scale(scale,scale);c.printAll(g);}finally{g.dispose();}
        return image;
    }
    /** The hue of a part, lighter by a share of the way to white. */
    static void shade(int seen,int hue,double light,String why){
        for(int shift:new int[]{16,8,0}){
            int plain=hue>>shift&255;
            check(Math.abs((seen>>shift&255)-(plain+(255-plain)*light))<=4,why+" "+Integer.toHexString(seen));
        }
    }
    private static void ui(Path home)throws Exception{
        writeDemo(home);var h=new TimeHistory(home);var goal=new Rhythm.Goal(home);goal.save(30);
        byte[] original=Files.readAllBytes(home.resolve("focus-history.tsv"));
        var state=new AtomicReference<>(recent(h,List.of(),Z,NOW,false));
        var holder=new AtomicReference<Tools.Card>();
        SwingUtilities.invokeAndWait(()->{
            var host=new Tools.Card("rhythm",new Properties(),()->{throw new AssertionError("unexpected shared write");},false);
            holder.set(host);
            var view=new RhythmCard(host,goal,day->state.get());
            var shell=new Cards.Surface(host,0);shell.setSize(320,320);Cards.layout(shell);
            check(said(host,"net").equals("35 dk"),"35 over 30");
            for(double scale:new double[]{1,1.25,1.5,2}){
                BufferedImage image=draw(shell,scale);
                check(image.getRGB(0,0)==0,"transparent corners");
                // 35 of 40 minutes are 57.75 points above the ground at 210. Matematik came after Fizik, so it is
                // the upper part. Its hue starts a fifth lighter and is plain in the middle.
                shade(image.getRGB((int)(243*scale),(int)(156*scale)),0x894ac2,.2*(1-2*((int)(156*scale)/scale-152.25)/15),"today bar extends above goal");
                shade(image.getRGB((int)(243*scale),(int)(189*scale)),0xffab6c,0,"Fizik below it");
            }
            click(shell,"day0");check(said(host,"net").equals("—")&&said(host,"detail").equals("Bu günden kayıt yok"),"unknown day");
            click(shell,"day3");check(said(host,"net").equals("0 dk")&&said(host,"detail").equals("Hedef 30 dk · 30 dk kaldı"),"confirmed zero");
            click(shell,"day6");check(said(host,"detail").equals("Hedef 30 dk · tamam"),"goal of the day");
            view.intervals();Cards.layout(shell);check(find(host,"rows")!=null,"details");
            state.set(recent(h,List.of(),Z,NOW,true));view.refresh();
            check(find(host,"rows")==null&&find(host,"net")==null&&find(host,"edit")==null,"no private content");
            state.set(recent(h,List.of(),Z,NOW,false));view.refresh();
            click(shell,"edit");JTextField input=(JTextField)find(host,"minutes");input.setText("1441");check(!find(host,"save").isEnabled(),"1441 disables save");input.postActionEvent();
            check(goal.minutes()==30&&input.getText().equals("1441"),"invalid draft preserved");
            input.setText("40");click(shell,"save");
        });
        for(int i=0;i<200;i++){
            var finished=new AtomicReference<Boolean>();
            SwingUtilities.invokeAndWait(()->finished.set(!holder.get().busy()));
            if(finished.get())break;Thread.sleep(20);
        }
        SwingUtilities.invokeAndWait(()->{
            check(goal.minutes()==40&&find(holder.get(),"edit")!=null,"inline save");
            check(said(holder.get(),"net").equals("35 dk"),"goal never changes history");
            holder.get().dispose();
        });
        check(Arrays.equals(original,Files.readAllBytes(home.resolve("focus-history.tsv"))),"goal never rewrites history");
    }
    public static void main(String[] args)throws Exception{
        Path dir=Files.createTempDirectory("orbit-rhythm-");
        try{
            net(dir.resolve("net"));live(dir.resolve("live"));interruptions(dir.resolve("interruptions"));
            daylight(dir.resolve("dst"));goals(dir.resolve("goals"));ui(dir.resolve("ui"));
            System.out.println("Rhythm · "+checks+" checks passed, including overlaps, interruptions, midnight, DST and save failure");
        }finally{
            try(var all=Files.walk(dir)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}
        }
    }
}
