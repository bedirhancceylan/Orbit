package orbit;

import java.util.*;
import javax.swing.*;

/** One local running timer. Installed cards and task sessions are registered on
 * the EDT. Hidden cards still count. A preview never registers a source. */
final class TimerGate {
    private TimerGate() {}
    private static final Map<TimeModel,JComponent> owners=new LinkedHashMap<>();
    private static final Object REVEAL=new Object();
    static void register(TimeModel clock,JComponent card){owners.put(clock,card);}
    static void unregister(TimeModel clock){owners.remove(clock);}
    static Set<TimeModel> live(){return Collections.unmodifiableSet(owners.keySet());}
    static void route(JComponent card,Runnable show){card.putClientProperty(REVEAL,show);}

    record Source(TimeModel clock,JComponent view,long revision){
        String name(){
            return Cards.name(view instanceof Tools.Card?"tasks":clock.watch?"stopwatch":clock.focus?"pomodoro":"timer");
        }
        String detail(long now){
            String label=clock.data.getProperty("time.label","").strip();
            String phase=clock.focus?" · "+Ui.t(clock.stage()):"";
            return name()+(label.isEmpty()?"":" · "+label)+phase+" · "+TimeModel.clock(clock.value(now),clock.watch);
        }
        String reason(){return Ui.t("%s çalışıyor.").formatted(name());}
        /** Names the counter and what is left of it, in one line. */
        String status(long now){
            boolean rest=clock.focus&&!clock.studying();
            String subject=Ui.t(rest?"%s molada":"%s aktif").formatted(name());
            long ms=clock.value(now),minutes=clock.watch?ms/60000:(ms+59999)/60000;
            if(!clock.watch&&ms<60000)return subject+" · "+Ui.t("1 dakikadan az kaldı");
            String time=minutes<60?minutes+(Ui.en()?" min":" dk"):minutes/60+(Ui.en()?" h":" sa")+(minutes%60==0?"":" "+minutes%60+(Ui.en()?" min":" dk"));
            return subject+" · "+Ui.t(clock.watch?"%s geçti":"%s kaldı").formatted(time);
        }
        void pause(){
            if(!current()||!clock.running())return;
            var task=TaskFocus.from(view);
            if(task!=null)task.pause();else TimeCards.pauseRunning(view);
        }
        private boolean current(){
            return !TimeCards.locked()&&owners.get(clock)==view&&clock.revision()==revision;
        }
        void reveal(){
            if(current()&&clock.running()&&view.getClientProperty(REVEAL) instanceof Runnable show)show.run();
        }
        void resume(){
            if(!current()||clock.running()||blocker(clock)!=null)return;
            var task=TaskFocus.from(view);
            if(task!=null)task.resume();
            else TimeCards.resumeRecovered(view);
        }
    }
    static Source blocker(TimeModel own){
        for(var pair:owners.entrySet()){
            var clock=pair.getKey();
            if(clock!=own&&clock.running())return new Source(clock,pair.getValue(),clock.revision());
        }
        return null;
    }
    static boolean explain(JComponent origin,TimeModel own){
        var source=blocker(own);
        if(source==null)return false;
        if(!TimeCards.locked()&&origin.isShowing()){
            var menu=new JPopupMenu();
            String status=source.status(System.currentTimeMillis());
            menu.getAccessibleContext().setAccessibleName(status);
            var heading=new CardStyle.Words(status);
            heading.setBorder(BorderFactory.createEmptyBorder(5,8,5,8));
            menu.add(heading);menu.addSeparator();
            menu.add(Ui.t("Karta git")).addActionListener(e->source.reveal());
            menu.add(Ui.t("Duraklat")).addActionListener(e->source.pause());
            menu.show(origin,0,origin.getHeight()/2);
        }
        return true;
    }

    // Called exactly once after installing all cards and before the first EDT
    // tick. Resolve elapsed deadlines (including automatic breaks) at one instant.
    static List<Source> recover(long now){
        var sessions=new ArrayList<TimeModel>();
        owners.forEach((clock,view)->{
            var task=TaskFocus.from(view);
            if(task!=null){
                if(task.recoveredRunning&&task.stage()==TaskFocus.Stage.PAUSED)sessions.add(clock);
            }else{
                if(clock.running()&&!clock.watch&&clock.deadline()<=now)TimeCards.settleDeadline(view,now);
                if(clock.running())sessions.add(clock);
            }
        });
        if(sessions.size()<2)return List.of();
        var choices=new ArrayList<Source>();
        for(var clock:sessions){
            if(clock.running())clock.pauseRestored(now);
            choices.add(new Source(clock,owners.get(clock),clock.revision()));
        }
        TaskFocus.changed();
        return choices;
    }
    static void choose(JFrame owner,List<Source> choices){
        if(TimeCards.locked()||choices.isEmpty())return;
        var list=new JComboBox<String>();
        long now=System.currentTimeMillis();
        for(int i=0;i<choices.size();i++)list.addItem((i+1)+". "+choices.get(i).detail(now));
        var title=Ui.t("Birden fazla sayaç çalışıyordu. Süreleri korunarak duraklatıldı.");
        list.getAccessibleContext().setAccessibleName(Ui.t("Sürdürülecek sayaç"));
        String keep=Ui.t("Duraklatılmış bırak");
        int action=JOptionPane.showOptionDialog(owner,new Object[]{title,list},"Orbit",JOptionPane.DEFAULT_OPTION,
            JOptionPane.PLAIN_MESSAGE,null,new String[]{Ui.t("Sürdür"),keep},keep);
        if(action==0&&list.getSelectedIndex()>=0)choices.get(list.getSelectedIndex()).resume();
    }
}
