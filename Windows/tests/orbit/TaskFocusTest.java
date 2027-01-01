package orbit;

import java.awt.*;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import javax.swing.*;
import static orbit.ToolsTest.*;

public final class TaskFocusTest {
    static final long START=LocalDate.now().atTime(9,0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli();
    private static long now;
    private static void advance(TaskFocus t,int seconds){
        for(int i=0;i<seconds;i++){now+=1000;t.observe();}
    }
    private static void checkTask(Path path,boolean ink)throws Exception{
        now=START;
        TimeCards.initialize(path);
        try(Board board=new Board(path)){
            var row=Ink.item(ink?"ink.tasks":"tasks",new Point(210,80));
            row.content.setProperty("item.0","0Ödev");row.content.setProperty("item.1","0Ödev");
            row.content.setProperty("item.size","2");board.items.add(row);
            var card=new Tools.Card("tasks",row.content,()->{},false);
            TaskList list=new TaskList(card,()->now);Ink.apply(card,ink);
            var t=list.focus;
            list.draft.setText("Ek taslak");list.draft.select(1,4);
            var initial=board.snapshot();
            list.choose(1);
            check(initial.equals(board.snapshot())&&Nearby.sample(board,now)==PeerWire.CLEAR,"draft stays local");
            t.cancel();
            check(list.draft.getSelectedText().equals("k t"),"selection preserved");
            var other=Ink.item("ink.pomodoro",new Point(610,80));other.content.setProperty("time.label","Başka ders");
            other.content.setProperty("time.duration0","2400000");board.items.add(other);
            var otherView=Cards.create("ink.pomodoro",other.content,()->{},false);
            var before=(Properties)other.content.clone();
            list.choose(1);list.start();
            String id=t.identity();
            check(t.running()&&board.items.size()==2&&before.equals(other.content),"single local start");
            check(Nearby.sample(board,now)==PeerWire.WORK,"task advertises activity");
            var second=Ink.item("tasks",new Point(50,500));
            second.content.setProperty("item.0","0Başka");second.content.setProperty("item.size","1");board.items.add(second);
            var rival=new Tools.Card("tasks",second.content,()->{},false);
            TaskList list2=new TaskList(rival,()->now);
            list2.choose(0);list2.start();
            check(list2.focus.blocked()&&!list2.focus.running(),"second card blocked");
            advance(t,600);t.pause();now+=180000L;
            check(Nearby.sample(board,now)==PeerWire.CLEAR&&!list2.focus.blocked(),"pause releases the slot");
            t.resume();advance(t,300);t.review();
            check(t.worked()==900000&&t.identity().equals(id),"15 minutes single identity");
            check(t.finish()&&t.finish()&&!list2.focus.blocked(),"finish once");
            check(TimeCards.history().recorded(id)==900000,"session total");
            check(RhythmTest.recent(TimeCards.history(),java.util.List.of(),ZoneId.systemDefault(),now,false).today().net()==900000,"weekly total");
            t.cancel();
            check(list.draft.getText().equals("Ek taslak")&&row.content.getProperty("item.1").equals("0Ödev"),"pending entry and source");
            check(row.preferredFrame().getLocation().equals(new Point(210,80))&&before.equals(other.content),"no layout or timer change");
            list.choose(1);list.start();advance(t,2);
            find(card,JButton.class,Ui.t("Listeden kaldır")).doClick(0);
            check(t.running()&&t.selected(0)&&!t.selected(1)&&list.subject.getText().equals("Ödev"),"shifted selection keeps its identity");
            Ink.apply(card,!ink);check(t.running(),"appearance");
            TimeCards.privacy(true);check(t.hidden()&&!t.running()&&t.worked()==2000,"lock");
            now+=800000;TimeCards.privacy(false);check(!t.running()&&t.worked()==2000,"unlock");
            t.resume();advance(t,3);now+=16000;t.observe();
            check(!t.running()&&t.worked()==5000,"sleep excludes gap");
            t.resume();advance(t,1);TimeCards.checkpoint();String previous=t.identity();
            card.dispose();rival.dispose();Cards.dispose("ink.pomodoro",otherView);
            TimeCards.initialize(path);
            var restored=new Tools.Card("tasks",row.content,()->{},false);
            TaskList again=new TaskList(restored,()->now);
            check(again.focus.identity().equals(previous)&&again.focus.worked()==6000&&!again.focus.running(),"paused on return");
            again.focus.finish();again.focus.cancel();
            var paused=new Properties();paused.setProperty("time.state","idle");paused.setProperty("time.carried","5000");
            var pausedView=Cards.create("pomodoro",paused,()->{},false);
            again.choose(0);again.start();check(again.focus.running(),"paused focus permits another timer");
            again.focus.pause();
            Cards.dispose("pomodoro",pausedView);
            var timer=Ink.item("timer",new Point(0,0));board.items.add(timer);
            var timerView=Cards.create("timer",timer.content,()->{},false);
            var toggle=timerView.getActionMap().get("toggle");
            toggle.actionPerformed(null);
            again.focus.resume();check(!again.focus.running()&&again.focus.blocked(),"running timer blocks resume");
            toggle.actionPerformed(null);
            again.focus.resume();check(again.focus.running(),"paused timer permits resume");
            Cards.dispose("timer",timerView);
            find(restored,JButton.class,"+").doClick(0);again.draft.setText("Bitmeden önce");
            advance(again.focus,1500);
            check(again.focus.stage()==TaskFocus.Stage.DONE&&again.draft.getText().equals("Bitmeden önce"),"natural finish preserves text");
            check(again.focus.worked()==1500000&&board.items.size()==4,"no break or extra card");
            restored.dispose();
        }
    }
    /** The row of the running session is removed by mistake and comes back with it. */
    private static void mistake(Path path,boolean paused)throws Exception{
        now=START;TimeCards.initialize(path);
        var data=new Properties();data.setProperty("item.0","0Fizik");data.setProperty("item.1","0Matematik");data.setProperty("item.2","0Kimya");data.setProperty("item.size","3");
        var card=new Tools.Card("tasks",data,()->{},false);var list=new TaskList(card,()->now);var t=list.focus;
        list.choose(1);list.start();advance(t,600);if(paused)t.pause();
        remove(card,1);check(find(card,JButton.class,"Geri al")!=null,"undo during a session");
        find(card,JButton.class,"Geri al").doClick(0);
        check(t.selected(1)&&"0Matematik".equals(data.getProperty("item.1"))&&t.running()==!paused&&t.worked()==600000,"attached again");
        remove(card,0);check(t.selected(0),"another row");find(card,JButton.class,"Geri al").doClick(0);check(t.selected(1),"and back");
        if(paused)t.resume();advance(t,300);remove(card,2);t.finish();
        check(find(card,JButton.class,"Geri al")!=null,"undo at the end");find(card,JButton.class,"Geri al").doClick(0);check(data.getProperty("item.2").equals("0Kimya"),"back at the end");
        String log=Files.readString(path.resolve("focus-history.tsv"));check(log.contains("Matematik")&&!log.contains("Odak"),"the topic is kept "+log);card.dispose();
    }
    private static void remove(Container root,int row){
        var signs=new java.util.ArrayList<JButton>();collect(root,signs);signs.get(row).doClick(0);
    }
    private static void collect(Container box,java.util.List<JButton> signs){
        for(var part:box.getComponents()){
            if(part instanceof JButton b&&Ui.t("Listeden kaldır").equals(b.getAccessibleContext().getAccessibleName()))signs.add(b);
            if(part instanceof Container inner)collect(inner,signs);
        }
    }
    private static void fail(Path path,boolean ink)throws Exception{
        Files.writeString(path,"busy");
        TimeCards.initialize(path);
        var card=new Tools.Card("tasks",new Properties(),()->{},false);Ink.apply(card,ink);
        var task=new TaskList(card,()->now).focus;
        task.draft(0);task.start("Ders",60000);advance(task,5);
        String id=task.identity();
        check(!task.finish()&&task.stage()==TaskFocus.Stage.FAILED,"no false success");
        Files.delete(path);check(task.finish()&&task.finish(),"retry");
        check(new TimeHistory(path).recorded(id)==5000,"one row after retry");
        card.dispose();
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("task-tests-");
        try{
            SwingUtilities.invokeAndWait(()->{
                try{for(boolean ink:new boolean[]{true,false}){
                    checkTask(root.resolve("board-"+ink),ink);fail(root.resolve("hold-"+ink),ink);mistake(root.resolve("mistake-"+ink),ink);
                }}catch(Exception ex){throw new RuntimeException(ex);}
            });
            System.out.println("Task focus · both faces, draft, exclusion, peer activity, weekly total, rename safety, sleep, restore, retry passed");
        }finally{
            try(var files=Files.walk(root)){for(var f:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(f);}
        }
    }
}
