package orbit;

import java.util.*;
import java.util.function.LongSupplier;
import javax.swing.*;

/** One task-owned session, with separate, deduplicated study spans across
 * pauses. No task row, title, other card's preferences or deadline is borrowed
 * on restore. A stale running snapshot always reopens as a paused session. */
final class TaskFocus {
    static final String KEY="task.focus.";
    private static final Set<TaskFocus> owners=Collections.newSetFromMap(new WeakHashMap<>());
    enum Stage { LIST, DRAFT, RUNNING, PAUSED, CONFIRM, FAILED, DONE }
    private final Tools.Card card;
    private final LongSupplier source;
    private final Runnable redraw,tick;
    private final javax.swing.Timer pulse;
    private TimeModel clock;
    private long lastObserved;
    private Stage stage=Stage.LIST;
    private Stage afterRetry=Stage.PAUSED;
    private String id="";
    private int row=-1;
    private boolean concealed;

    TaskFocus(Tools.Card card,LongSupplier source,Runnable redraw,Runnable tick){
        this.card=card;this.source=source;this.redraw=redraw;this.tick=tick;
        pulse=new javax.swing.Timer(250,e->observe());pulse.setCoalesce(true);
        card.putClientProperty(KEY,this);
        if(card.preview)return;
        card.addHierarchyListener(e->{
            if(!card.closed()&&running()&&card.isDisplayable())pulse.start();
        });
        owners.add(this);
        concealed=TimeCards.locked();
        try{
            String identity=UUID.fromString(card.get(KEY+"id","")).toString();
            long duration=Long.parseLong(card.get(KEY+"length",""));
            long elapsed=Long.parseLong(card.get(KEY+"elapsed",""));
            if(duration<1000||duration>86_400_000||elapsed<0||elapsed>duration)return;
            id=identity;
            elapsed=Math.min(duration,Math.max(elapsed,TimeCards.history().recorded(id)));
            clock=model(duration,elapsed,"");
            restoreRetry(duration);
            stage=clock.history.unsaved(id)!=null||clock.history.recorded(id)<elapsed
                ?Stage.FAILED:elapsed==duration?Stage.DONE:Stage.PAUSED;
            if(stage!=Stage.DONE)TimeCards.register(clock);
            // The next host snapshot must not advertise an old running state.
            card.data.remove(KEY+"until");card.data.setProperty(KEY+"elapsed",""+elapsed);
        }catch(IllegalArgumentException ignored){/* ordinary list, no saved session */}
    }
    // A failed pause blocks further segments until this specific span is
    // durable. Keep only its timing and identity. Do not reconstruct a task.
    private void restoreRetry(long duration){
        try{
            var intent=Stage.valueOf(card.get(KEY+"retry",""));
            if(intent!=Stage.CONFIRM&&intent!=Stage.PAUSED&&intent!=Stage.DONE)return;
            String segment=id+"/"+UUID.fromString(card.get(KEY+"segment",""));
            long from=Long.parseLong(card.get(KEY+"from","")),to=Long.parseLong(card.get(KEY+"to",""));
            if(from<0||to<=from||to-from>duration||clock.history.contains(segment))return;
            if(to-from>clock.elapsed(source.getAsLong()))return;
            afterRetry=intent;
            clock.history.enqueue(new TimeHistory.Entry(segment,from,to,"Odak"));
        }catch(IllegalArgumentException ignored){/* old, incomplete or already stored snapshot */}
    }
    private TimeModel model(long duration,long elapsed,String topic){
        var state=new Properties();
        state.setProperty("time.duration0",""+duration);state.setProperty("time.carried",""+elapsed);
        state.setProperty("time.auto","false");state.setProperty("time.label",topic);
        state.setProperty("time.session",id);
        var m=new TimeModel("pomodoro",state,TimeCards.history());
        m.attach(source.getAsLong(),concealed);return m;
    }
    static TaskFocus from(JComponent view){return view.getClientProperty(KEY) instanceof TaskFocus t?t:null;}
    static boolean advertised(Properties data,long now){
        try{
            long end=Long.parseLong(data.getProperty(KEY+"until",""));
            return end>now&&end-now<=86_400_000L&&owners.stream().anyMatch(t->
                t.card.data==data&&t.running()&&!t.hidden()&&now>=t.lastObserved&&now-t.lastObserved<=5000L);
        }catch(NumberFormatException ignored){return false;}
    }
    static void changed(){
        for(var t:List.copyOf(owners))if(t.stage==Stage.DRAFT)t.redraw.run();
    }
    static void protect(boolean hidden){
        for(var t:List.copyOf(owners)){
            t.concealed=hidden;
            if(hidden&&t.running())t.pause();
            t.redraw.run();
        }
    }
    static void checkpoint(){for(var t:List.copyOf(owners))if(t.running())t.pause();}
    static void dispose(JComponent view){
        TaskFocus t=from(view);if(t==null)return;
        t.pulse.stop();owners.remove(t);
        if(t.running())t.pause();
        if(t.clock!=null)TimeCards.unregister(t.clock);
        view.putClientProperty(KEY,null);changed();
    }
    Stage stage(){return stage;}
    String identity(){return id;}
    boolean hidden(){return concealed;}
    boolean selected(int i){return i==row&&i>=0;}
    boolean running(){return stage==Stage.RUNNING;}
    boolean occupied(){return clock!=null&&stage!=Stage.DONE;}
    boolean blocked(){return TimeCards.otherFocus(clock);}
    long remaining(){return clock==null?0:clock.value(confirmed());}
    long worked(){return clock==null?0:clock.elapsed(confirmed());}
    private long confirmed(){
        long now=source.getAsLong();
        return now<lastObserved||now-lastObserved>5000?lastObserved:now;
    }
    void draft(int index){
        if(card.preview||card.closed()||concealed||stage!=Stage.LIST)return;
        stage=Stage.DRAFT;row=index;redraw.run();
    }
    void detach(){
        row=-1;
        if(stage==Stage.DRAFT){stage=Stage.LIST;redraw.run();}
        if(clock!=null)clock.data.remove("time.label");
    }
    boolean start(String topic,long duration){
        if(card.preview||card.closed()||concealed||stage!=Stage.DRAFT||blocked()||duration<1000||duration>86_400_000)return false;
        id=UUID.randomUUID().toString();
        clock=model(duration,0,topic.strip());TimeCards.register(clock);
        stage=Stage.PAUSED;resume();return running();
    }
    void resume(){
        if(stage!=Stage.PAUSED||concealed||blocked()||card.closed())return;
        lastObserved=source.getAsLong();clock.observe(lastObserved,false);
        clock.toggle(lastObserved);stage=Stage.RUNNING;
        if(card.isDisplayable())pulse.start();
        save();
    }
    void observe(){
        if(!running())return;
        long now=source.getAsLong();
        if(now<lastObserved||now-lastObserved>5000){pause();return;}
        lastObserved=now;clock.observe(now,false);
        if(clock.value(now)<=0)finish();
        else tick.run();
    }
    private void stopClock(){
        pulse.stop();
        if(clock.running())clock.toggle(confirmed());
    }
    void pause(){
        if(!running())return;
        stopClock();
        if(remaining()==0){finish();return;}
        settle(Stage.PAUSED);
    }
    void review(){
        if(!running()&&stage!=Stage.PAUSED)return;
        stopClock();settle(Stage.CONFIRM);
    }
    private boolean settle(Stage next){
        if(clock.history.unsaved(id)!=null||clock.history.recorded(id)<worked()){
            afterRetry=next;stage=Stage.FAILED;save();return false;
        }
        if(next==Stage.DONE){TimeCards.unregister(clock);row=-1;}
        stage=next;save();return true;
    }
    void retry(){
        if(stage!=Stage.FAILED||card.closed()||concealed)return;
        clock.history.flush();settle(afterRetry);
    }
    void cancel(){
        if(stage==Stage.CONFIRM){stage=Stage.PAUSED;save();}
        else if(stage==Stage.DRAFT){stage=Stage.LIST;row=-1;redraw.run();}
        else if(stage==Stage.DONE){
            clock=null;id="";row=-1;stage=Stage.LIST;redraw.run();
        }
    }
    boolean finish(){
        if(!occupied())return true;
        stopClock();
        if(stage==Stage.FAILED)clock.history.flush();
        return settle(Stage.DONE);
    }
    private void save(){
        if(stage==Stage.DONE)card.data.keySet().removeIf(k->k.toString().startsWith(KEY));
        else{
            card.data.setProperty(KEY+"id",id);
            card.data.setProperty(KEY+"length",""+clock.length());
            card.data.setProperty(KEY+"elapsed",""+worked());
            var entry=clock.history.unsaved(id);
            if(entry!=null){
                card.data.setProperty(KEY+"retry",afterRetry.name());
                card.data.setProperty(KEY+"segment",entry.id().substring(id.length()+1));
                card.data.setProperty(KEY+"from",""+entry.from());
                card.data.setProperty(KEY+"to",""+entry.to());
            }else for(String k:List.of("retry","segment","from","to"))card.data.remove(KEY+k);
            if(running())card.data.setProperty(KEY+"until",""+clock.deadline());
            else card.data.remove(KEY+"until");
        }
        if(!card.closed())card.changed.run();
        redraw.run();changed();RhythmCard.changed();
    }
}
