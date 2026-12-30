package orbit;

import java.awt.event.MouseEvent;
import java.nio.file.*;
import java.util.*;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** Installed Swing components, synthetic content, no window, audio or system integration. */
public final class TimerGateTest {
    private static final String[] KINDS={"timer","ink.timer","pomodoro","ink.pomodoro","stopwatch","tasks","ink.tasks"};
    private static final class Fixture implements AutoCloseable {
        final String kind;
        final Properties data;
        final JComponent card;
        final TaskList list;
        int opens,writes;
        Fixture(String kind){this(kind,new Properties());}
        Fixture(String kind,Properties data){
            this.kind=kind;this.data=data;
            data.setProperty("time.sound","4");
            if(Ink.base(kind).equals("tasks")){
                data.setProperty("item.size","1");data.setProperty("item.0","0Study");
                var task=new Tools.Card("tasks",data,()->writes++,false);
                list=new TaskList(task,System::currentTimeMillis);
                card=task;Ink.apply(card,Ink.pick(kind));
                if(list.focus.stage()==TaskFocus.Stage.LIST)list.choose(0);
            }else{
                list=null;
                card=Cards.create(kind,data,()->writes++,false);
            }
            card.setSize(352,176);
            TimerGate.route(card,()->opens++);
        }
        boolean running(){
            return list==null?"running".equals(data.getProperty("time.state")):list.focus.running();
        }
        void toggle(){
            if(list==null)card.getActionMap().get("toggle").actionPerformed(null);
            else if(running())list.focus.pause();
            else if(list.focus.stage()==TaskFocus.Stage.DRAFT)list.subject.postActionEvent();
            else list.focus.resume();
        }
        void blockedBy(Fixture other){
            var untouched=data.clone();
            int previous=writes;
            toggle();
            if(list==null){
                card.dispatchEvent(new MouseEvent(card,MouseEvent.MOUSE_CLICKED,100,0,60,
                    Ink.pick(kind)?128:60,1,false,MouseEvent.BUTTON1));
                var ax=card.getAccessibleContext().getAccessibleAction();
                check(ax.getAccessibleActionDescription(0).contains(Cards.name(Ink.base(other.kind))),"spoken source");
                ax.doAccessibleAction(0);
            }else check(list.focus.blocked(),"task refuses a second session");
            check(other.running()&&!running()&&untouched.equals(data)&&writes==previous,"no queued start, reset or edit");
        }
        public void close(){Cards.dispose(kind,card);}
    }
    private static void pair(String a,String b){
        try(var first=new Fixture(a);var second=new Fixture(b)){
            first.toggle();
            check(first.running()&&TimerGate.blocker(null).view()==first.card,"first wins");
            second.blockedBy(first);
            var choice=TimerGate.blocker(null);
            choice.reveal();check(first.opens==1&&first.running(),"go to exact source");
            check(choice.status(System.currentTimeMillis()).startsWith(Cards.name(Ink.base(a))+" "),"status names the counter");
            choice.pause();check(!first.running()&&TimerGate.blocker(null)==null,"pause from another card");
            choice.pause();check(!first.running(),"a second tap changes nothing");
            first.toggle();choice.pause();check(first.running(),"an old tap cannot stop a later run");
            first.toggle();
            check(!second.running()&&TimerGate.blocker(null)==null,"pause does not start another");
            second.toggle();
            check(second.running(),"immediate start");
            first.blockedBy(second);
            second.toggle();first.toggle();
            choice.reveal();
            check(first.running()&&first.opens==1,"old action cannot target a later run");
            first.toggle();second.toggle();
            check(second.running()&&!first.running(),"resume after multiple pauses");
            second.toggle();
        }
        check(TimerGate.live().isEmpty(),"disposed cards unregister");
    }
    private static Properties running(long start,String label){
        var data=new Properties();
        data.setProperty("time.state","running");
        data.setProperty("time.start",""+start);
        data.setProperty("time.label",label);
        return data;
    }
    private static void recovery(){
        long now=System.currentTimeMillis();
        var study=running(now-720_000,"Optics");
        study.setProperty("time.duration0","2400000");study.setProperty("time.phase","2");
        var watch=running(now-20_000,"Lab");watch.setProperty("time.laps","12000");
        var task=new Properties();
        task.setProperty("task.focus.id",UUID.randomUUID().toString());
        task.setProperty("task.focus.until",""+(now+300_000));
        task.setProperty("task.focus.length","300000");task.setProperty("task.focus.elapsed","0");
        var topics=TimeCards.history().recent();
        try(var a=new Fixture("pomodoro",study);var b=new Fixture("stopwatch",watch);
            var c=new Fixture("tasks",task);var d=new Fixture("timer",running(now-1_000,"Tea"))){
            var choices=TimerGate.recover(now);
            check(choices.size()==4&&TimerGate.blocker(null)==null,"all recovered paused");
            check(choices.get(0).detail(now).contains("28:00")&&choices.get(0).clock().phase()==2,"phase and remaining");
            check(choices.get(1).clock().laps().equals(List.of(12000L))&&choices.get(1).clock().value(now)==20000,"lap and elapsed");
            check(choices.get(3).clock().value(now)==299000&&TimeCards.history().recent().equals(topics),"no invented study");
            check(choices.get(0).status(now).equals(Cards.name("pomodoro")+" aktif · 28 dk kaldı"),choices.get(0).status(now));
            check(choices.get(1).status(now).endsWith("0 dk geçti"),choices.get(1).status(now));
            var saved=(Properties)study.clone();
            choices.get(2).resume();
            choices.get(0).resume();
            check(c.running()&&saved.equals(study)&&!a.running(),"only chosen source resumes");
            c.toggle();choices.get(0).resume();
            check(a.running()&&"720000".equals(study.getProperty("time.carried"))&&"Optics".equals(study.getProperty("time.label")),"preserve progress and topic");
            a.toggle();choices.get(0).resume();
            check(!a.running(),"stale selection after a pause");
        }
        try(var only=new Fixture("timer",running(now-1000,"Only"))){
            check(TimerGate.recover(now).isEmpty()&&only.running(),"one running timer restores normally");
        }
        try(var expired=new Fixture("timer",running(now-301000,"Over"));var other=new Fixture("stopwatch",running(now-1200,"Watch"))){
            check(TimerGate.recover(now).isEmpty()&&!expired.running()&&other.running(),"ended timer releases slot");
        }
        try(var phase=new Fixture("pomodoro",running(now-1500500,"Break"));var other=new Fixture("timer")){
            check(TimerGate.recover(now).isEmpty()&&phase.running()&&"1".equals(phase.data.getProperty("time.phase")),"automatic break holds slot");
            other.blockedBy(phase);
        }
    }
    private static boolean label(java.awt.Container root,String text){
        for(var child:root.getComponents()){
            if(child instanceof JLabel l&&text.equals(l.getText()))return true;
            if(child instanceof java.awt.Container sub&&label(sub,text))return true;
        }
        return false;
    }
    private static void labelsAndLock(){
        try(var owner=new Fixture("timer");var task=new Fixture("tasks");var blocked=new Fixture("stopwatch")){
            owner.toggle();
            var before=owner.data.clone();
            var old=TimerGate.blocker(null);
            for(var language:List.of(Ui.Mode.EN,Ui.Mode.TR)){
                Ui.activate(language);
                String expected=Ui.en()?"Timer is running.":"Zamanlayıcı çalışıyor.";
                check(expected.equals(old.reason())&&label(task.card,expected),"localized explanation");
                check(ToolsTest.find(task.card,JButton.class,Ui.t("Karta git"))!=null&&before.equals(owner.data),"go to card, no restart");
            }
            TimeCards.privacy(true);
            old.reveal();owner.toggle();blocked.toggle();
            check(owner.running()&&!blocked.running()&&owner.opens==0,"no command while locked");
            TimeCards.privacy(false);
            owner.toggle();
            var preview=Cards.create("ink.timer",running(System.currentTimeMillis(),"Preview"),()->{},true);
            check(TimerGate.blocker(null)==null,"preview excluded");
            Cards.dispose("ink.timer",preview);
        }
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("timer-gate-");
        try{
            TimeCards.initialize(root);
            SwingUtilities.invokeAndWait(()->{
                for(String a:KINDS)for(String b:KINDS)pair(a,b);
                recovery();labelsAndLock();
            });
            System.out.println("Timer gate · 49 pairs, pause, resume, hidden cards, recovery, stale commands, lock and TR/EN passed");
        }finally{
            Files.deleteIfExists(root.resolve("focus-history.tsv"));Files.deleteIfExists(root);
        }
    }
}
