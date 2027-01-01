package orbit;

import java.io.IOException;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import javax.swing.*;
import static orbit.RhythmTest.*;

/** R5-06 through R5-09. Simulated field edits and key bindings on Swing's EDT, no desktop or account. */
public final class RhythmEditorTest {
    private record Form(Tools.Card host,RhythmCard card){
        static Form open(Rhythm.Goal goal,Rhythm.Week report){
            var widget=new Tools.Card("rhythm",new Properties(),()->{},false);widget.setSize(320,320);
            var view=new RhythmCard(widget,goal,day->report);
            Cards.layout(widget);return new Form(widget,view);
        }
        JButton save(){return (JButton)find(host,"save");}
        JTextField field(){return (JTextField)find(host,"minutes");}
        void open(){click(host,"edit");}
        void assertDisabled(String value,String expected){
            field().setText(value);check(!save().isEnabled(),"save disabled "+value);
            check(((JLabel)find(host,"hint")).getText().equals(expected),"hint "+value);
            field().postActionEvent();save().doClick(0);
            check(field().getText().equals(value)&&!host.busy(),"no write for "+value);
        }
        void escape(){
            var e=KeyStroke.getKeyStroke("ESCAPE");
            var action=field().getActionMap().get(field().getInputMap().get(e));
            check(action!=null,"Escape binding");
            action.actionPerformed(new java.awt.event.ActionEvent(field(),0,"escape"));
            check(field()==null,"draft closed");
        }
    }
    private static void untilIdle(Form view)throws Exception{
        for(int i=0;i<250;i++){
            boolean[] ready={false};
            SwingUtilities.invokeAndWait(()->ready[0]=!view.host.busy());
            if(ready[0])return;
            Thread.sleep(20);
        }
        throw new AssertionError("timed out");
    }
    private static void fields(Path home)throws Exception{
        writeDemo(home);var history=new TimeHistory(home);
        var report=recent(history,List.of(),Z,NOW,false);
        var goal=new Rhythm.Goal(home);
        SwingUtilities.invokeAndWait(()->{
            var a=Form.open(goal,report);a.open();
            check(a.field().getText().isEmpty()&&!a.save().isEnabled(),"no suggested goal");
            check(!find(a.host,"delete").isVisible(),"delete hidden");
            a.assertDisabled("1441","En çok 1440 dk");a.assertDisabled("0","En az 1 dk");
            a.assertDisabled("-1","Tam sayı gir");a.assertDisabled("1,5","Tam sayı gir");
            a.assertDisabled("1.440","Tam sayı gir");a.assertDisabled("x","Tam sayı gir");
            a.assertDisabled("","Dakika gir");
            a.field().setText("1440");check(a.save().isEnabled(),"1440 accepted");
            a.escape();a.host.dispose();
        });
        check(!Files.exists(home.resolve("focus-goal.txt")),"zero writes");
        goal.save(30);long stamp=goal.snapshot().version();Form[] views=new Form[2];
        SwingUtilities.invokeAndWait(()->{
            var a=views[0]=Form.open(goal,report);var b=views[1]=Form.open(goal,report);a.open();b.open();
            check(!a.save().isEnabled()&&a.field().getSelectedText().equals("30"),"selected original");
            a.assertDisabled("0030","1–1440 dakika");a.assertDisabled("1441","En çok 1440 dk");
            b.field().setText("100");
            a.field().setText(" 0045 ");check(a.save().isEnabled(),"trimmed valid");
            a.field().postActionEvent();a.field().postActionEvent();a.save().doClick(0);
            check(!a.save().isEnabled()&&!a.field().isEnabled(),"pending controls");
        });
        untilIdle(views[0]);
        SwingUtilities.invokeAndWait(()->{
            var a=views[0];var b=views[1];
            check(a.field()==null&&goal.minutes()==45&&goal.snapshot().version()==stamp+1,"Enter committed exactly once");
            b.field().postActionEvent();
            check(!b.host.busy()&&b.save().getText().equals("Yeniden yükle")&&b.field().getText().equals("100"),"stale guard");
            b.save().doClick(0);
            check(b.field().getText().equals("45")&&!b.save().isEnabled(),"reload reads newest");
            a.host.dispose();b.host.dispose();
        });
        check(new Rhythm.Goal(home).minutes()==45,"45 persisted");
        var current=goal.snapshot();goal.save(60);goal.save(45);
        try{goal.save(90,current);throw new AssertionError("ABA write");}catch(IOException ok){check(goal.minutes()==45,"revision conflict");}
        Path backup=home.resolveSibling("backup");Files.move(home,backup);Files.createFile(home);
        SwingUtilities.invokeAndWait(()->{
            var a=views[0]=Form.open(goal,report);a.open();a.field().setText("67");a.field().select(0,1);a.save().doClick(0);
        });
        untilIdle(views[0]);
        SwingUtilities.invokeAndWait(()->{
            var a=views[0];
            check(goal.minutes()==45&&a.field().getText().equals("67"),"write failure preserves old goal and input");
            check(a.field().getSelectedText().equals("6")&&a.save().getText().equals("Tekrar dene"),"selection and retry");
            a.assertDisabled("1441","En çok 1440 dk");a.host.dispose();
        });
        Files.delete(home);Files.move(backup,home);
        Files.writeString(home.resolve("focus-goal.txt"),"x");
        var corrupt=new Rhythm.Goal(home);
        SwingUtilities.invokeAndWait(()->{
            var a=Form.open(corrupt,report);check(find(a.host,"day6")!=null,"goal error preserves readings");
            a.open();check(a.field().getText().isEmpty(),"invalid goal never implied");a.host.dispose();
            var b=Form.open(goal,new Rhythm.Week(Rhythm.Status.UNREADABLE,Z,TODAY,List.of()));
            check(find(b.host,"day6")==null&&find(b.host,"edit").getAccessibleContext().getAccessibleName().equals("Günlük hedef · 45 dk"),"history error preserves goal");
            b.host.dispose();
        });
    }
    private static void overlap(Path home){
        var h=new TimeHistory(home);
        h.save(new TimeHistory.Entry("1",START,START+20*MIN,"a"));
        h.save(new TimeHistory.Entry("2",START+10*MIN,START+30*MIN,"b"));
        var pair=recent(h,List.of(),Z,NOW,false).today();check(!pair.triple()&&pair.overlap()==10*MIN,"pair");
        h.save(new TimeHistory.Entry("3",START+15*MIN,START+25*MIN,"c"));
        var trio=recent(h,List.of(),Z,NOW,false).today();check(trio.triple()&&trio.overlap()==20*MIN,"triple");
    }
    private static void dst(Path home)throws Exception{
        ZoneId berlin=ZoneId.of("Europe/Berlin");
        for(LocalDate d:List.of(LocalDate.of(2026,3,29),LocalDate.of(2026,10,25))){
            long start=d.atStartOfDay(berlin).toInstant().toEpochMilli(),end=d.plusDays(1).atStartOfDay(berlin).toInstant().toEpochMilli();
            TimeHistory h=new TimeHistory(home.resolve(d.toString()));
            h.save(new TimeHistory.Entry("earlier",start,start+12*60*MIN,"a"));
            h.save(new TimeHistory.Entry("later",start+12*60*MIN,end,"b"));
            var report=recent(h,List.of(),berlin,end,false);
            var day=report.days().get(5);long minutes=d.getMonthValue()==3?1380:1500;
            check(day.lengthMinutes(berlin)==minutes&&day.net()==minutes*MIN,"local period");
            var goal=new Rhythm.Goal(home);goal.save(1440);
            SwingUtilities.invokeAndWait(()->{
                var a=Form.open(goal,report);a.open();a.assertDisabled("1441","En çok 1440 dk");a.escape();click(a.host,"day5");a.card.intervals();Cards.layout(a.host);
                check(said(a.host,"net").equals(minutes/60+" sa"),"full day readable");
                String hint=((JLabel)find(a.host,"adjustment")).getText();
                check(hint.contains(minutes/60+" saat")&&hint.contains("Hedef bu günü aşıyor")==(minutes==1380),"longer than day");
                a.host.dispose();
            });
        }
        var h=new TimeHistory(home.resolve("fold"));
        long before=OffsetDateTime.parse("2026-10-25T02:15+02:00").toInstant().toEpochMilli();
        long after=OffsetDateTime.parse("2026-10-25T02:15+01:00").toInstant().toEpochMilli();
        h.save(new TimeHistory.Entry("a",before,after+30*MIN,"A"));
        h.save(new TimeHistory.Entry("b",after,after+15*MIN,"B"));
        var day=recent(h,List.of(),berlin,after+45*MIN,false).today();
        check(day.net()==90*MIN&&day.spans().size()==2,"repeated clock is two instants");
        check(RhythmCard.hour(before,berlin).endsWith("+02")&&RhythmCard.hour(after,berlin).endsWith("+01"),"fold offset visible");
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("orbit-rhythm-editor-");
        try{
            fields(root.resolve("data"));overlap(root.resolve("overlap"));dst(root.resolve("dst"));
            System.out.println("Rhythm editor · live validation, Enter, Escape, retry, stale edits, unreadable states, overlaps and DST passed");
        }finally{try(var all=Files.walk(root)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}}
    }
}
