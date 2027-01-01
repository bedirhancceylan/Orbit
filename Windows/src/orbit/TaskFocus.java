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
    enum Stage { LIST, DRAFT, RUNNING, PAUSED, CONFIRM, FAILED, UNVERIFIED, DONE }
    private final Tools.Card card;
    private final LongSupplier source;
    private final Runnable redraw,tick;
    private final javax.swing.Timer pulse;
    private TimeModel clock;
    private long lastObserved;
    private Stage stage=Stage.LIST;
    private Stage afterRetry=Stage.PAUSED;
    private TimeHistory.Entry restored;
    private long recovered;
    long waiting(){return restored==null?0:restored.to()-restored.from();}
    long recovered(){return recovered;}
    private String id="";
    private int row=-1;
    private boolean concealed;
    /** The topic of the attached row while that row can still come back. */
    private String lost;
    final boolean recoveredRunning;

    TaskFocus(Tools.Card card,LongSupplier source,Runnable redraw,Runnable tick){
        this.card=card;this.source=source;this.redraw=redraw;this.tick=tick;
        pulse=new javax.swing.Timer(250,e->observe());pulse.setCoalesce(true);
        recoveredRunning=card.data.containsKey(KEY+"until");
        card.putClientProperty(KEY,this);
        if(card.preview)return;
        card.addHierarchyListener(e->{
            if(!card.closed()&&running()&&card.isDisplayable())pulse.start();
        });
        owners.add(this);
        concealed=TimeCards.locked();
        if(card.data.stringPropertyNames().stream().noneMatch(k->k.startsWith(KEY)))return;
        // Isolate incomplete snapshots without discarding or extending them.
        stage=Stage.UNVERIFIED;
        try{
            String rawId=card.get(KEY+"id","");
            String identity=UUID.fromString(rawId).toString();
            if(!identity.equals(rawId))return;
            long duration=Long.parseLong(card.get(KEY+"length",""));
            long elapsed=Long.parseLong(card.get(KEY+"elapsed",""));
            if(duration<1000||duration>86_400_000||elapsed<0||elapsed>duration)return;
            id=identity;
            var history=TimeCards.history();
            boolean retry=List.of("retry","segment","from","to").stream().anyMatch(k->card.data.containsKey(KEY+k));
            long recorded=history.recorded(id);
            if(!retry)elapsed=Math.min(duration,Math.max(elapsed,recorded));
            clock=model(duration,elapsed,"");
            if(retry)stage=restoreRetry(elapsed);
            else if(recorded!=elapsed||history.unreadable()&&elapsed>0)stage=Stage.UNVERIFIED;
            else stage=elapsed==duration?Stage.DONE:Stage.PAUSED;
            if(stage!=Stage.DONE&&stage!=Stage.UNVERIFIED)TimerGate.register(clock,card);
            if(stage!=Stage.UNVERIFIED){
                card.data.remove(KEY+"until");card.data.setProperty(KEY+"elapsed",""+elapsed);
            }
        }catch(IllegalArgumentException ignored){/* preserve the incomplete snapshot */}
    }
    private Stage restoreRetry(long elapsed){
        try{
            var intent=Stage.valueOf(card.get(KEY+"retry",""));
            if(intent!=Stage.CONFIRM&&intent!=Stage.PAUSED&&intent!=Stage.DONE)return Stage.UNVERIFIED;
            String raw=card.get(KEY+"segment","");
            if(!UUID.fromString(raw).toString().equals(raw))return Stage.UNVERIFIED;
            long from=Long.parseLong(card.get(KEY+"from","")),to=Long.parseLong(card.get(KEY+"to",""));
            if(from<0||to<=from||to-from>elapsed)return Stage.UNVERIFIED;
            var item=new TimeHistory.Entry(id+"/"+raw,from,to,"Odak");
            // The file may be free in a moment. Until then nothing is known, and the time stays within reach.
            if(clock.history.blocked()){afterRetry=intent;restored=item;return Stage.UNVERIFIED;}
            if(!clock.history.verifiable(id,item,elapsed))return Stage.UNVERIFIED;
            if(clock.history.stored(item.id())!=null)return intent;
            afterRetry=intent;restored=item;
            return Stage.FAILED;
        }catch(IllegalArgumentException ignored){return Stage.UNVERIFIED;}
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
        if(t.clock!=null)TimerGate.unregister(t.clock);
        view.putClientProperty(KEY,null);changed();
    }
    Stage stage(){return stage;}
    String identity(){return id;}
    boolean hidden(){return concealed;}
    boolean selected(int i){return i==row&&i>=0;}
    boolean running(){return stage==Stage.RUNNING;}
    boolean occupied(){return stage==Stage.UNVERIFIED||clock!=null&&stage!=Stage.DONE;}
    TimerGate.Source blocker(){return TimerGate.blocker(clock);}
    boolean blocked(){return blocker()!=null;}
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
    // Positions are local to this list. Removing a preceding row moves its
    // successor, not the attached session. Matching names do not imply identity.
    void removed(int index){
        if(index<0)return;
        lost=index==row&&clock!=null?clock.data.getProperty("time.label",""):null;
        if(index==row)detach();
        else if(index<row)row--;
    }
    /** The inverse. The attached row takes its session and its topic back. */
    void returned(int index){
        if(lost!=null&&clock!=null&&stage!=Stage.DONE){row=index;clock.data.setProperty("time.label",lost);}
        else if(row>=0&&index<=row)row++;
        lost=null;
    }
    void detach(){
        row=-1;
        if(stage==Stage.DRAFT){stage=Stage.LIST;redraw.run();}
        if(clock!=null)clock.data.remove("time.label");
    }
    boolean start(String topic,long duration){
        if(card.preview||card.closed()||concealed||stage!=Stage.DRAFT||blocked()||duration<1000||duration>86_400_000)return false;
        id=UUID.randomUUID().toString();lost=null;
        clock=model(duration,0,topic.strip());TimerGate.register(clock,card);
        stage=Stage.PAUSED;resume();return running();
    }
    void resume(){
        if(stage!=Stage.PAUSED||concealed||blocked()||card.closed())return;
        recovered=0;lastObserved=source.getAsLong();clock.observe(lastObserved,false);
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
        if(next==Stage.DONE){TimerGate.unregister(clock);row=-1;}
        stage=next;save();return true;
    }
    private boolean verifyAndSave(Stage intent){
        var span=restored!=null?restored:clock.history.unsaved(id);
        if(span==null){
            try{
                span=new TimeHistory.Entry(id+"/"+card.get(KEY+"segment",""),
                    Long.parseLong(card.get(KEY+"from","")),Long.parseLong(card.get(KEY+"to","")),"Odak");
            }catch(NumberFormatException ignored){/* invalid interval */}
        }
        if(span==null||!clock.history.retryTask(id,span,worked())){
            stage=Stage.UNVERIFIED;TimerGate.unregister(clock);redraw.run();changed();RhythmCard.changed();
            return false;
        }
        if(restored!=null){
            var saved=clock.history.stored(restored.id());
            if(saved!=null){
                if(saved.topic().equals("Odak"))recovered=waiting();
                restored=null;
            }
        }
        return settle(intent);
    }
    /** A file that could not be opened may be free by now. Then the time is still there to be saved. */
    boolean again(){return stage==Stage.UNVERIFIED&&clock!=null&&clock.history.blocked()&&(restored!=null||clock.history.unsaved(id)!=null);}
    void retry(){
        if(stage!=Stage.FAILED&&!again()||card.closed()||concealed)return;
        if(verifyAndSave(afterRetry)&&stage!=Stage.DONE)TimerGate.register(clock,card);
    }
    void cancel(){
        if(stage==Stage.CONFIRM){stage=Stage.PAUSED;save();}
        else if(stage==Stage.DRAFT){stage=Stage.LIST;row=-1;redraw.run();}
        else if(stage==Stage.DONE)clear();
    }
    boolean unverified(){return stage==Stage.UNVERIFIED;}
    // Only an explicit request drops an unverifiable snapshot. The shared
    // history file, including any row of this session, is left untouched.
    void discard(){
        if(stage==Stage.UNVERIFIED&&!card.closed()&&!concealed)clear();
    }
    private void clear(){
        if(card.data.keySet().removeIf(k->k.toString().startsWith(KEY))&&!card.closed())card.changed.run();
        clock=null;restored=null;lost=null;id="";row=-1;recovered=0;stage=Stage.LIST;redraw.run();
    }
    boolean finish(){
        if(stage==Stage.UNVERIFIED)return false;
        if(!occupied())return true;
        stopClock();
        if(stage==Stage.FAILED)return verifyAndSave(Stage.DONE);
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
