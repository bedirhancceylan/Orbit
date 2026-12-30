package orbit;

import java.awt.event.HierarchyEvent;
import java.util.*;
import java.util.function.Function;
import javax.swing.SwingWorker;
import javax.swing.Timer;

/** One process-local sampler. The EDT owns subscriptions and never runs hardware reads. */
final class MetricHub {
    static final MetricHub shared=new MetricHub(ToolVisual::sample);
    interface Target {
        void reset();
        void measured(double[] frame);
    }
    record Need(boolean cpu,boolean memory,boolean disk){
        static Need forCard(Tools.Card owner){
            return switch(owner.kind){
                case "system" -> new Need(true,true,true);
                case "cpu" -> new Need(true,Ink.active(owner),false);
                case "ram" -> new Need(false,true,false);
                default -> new Need(false,false,true);
            };
        }
        Need or(Need other){return new Need(cpu||other.cpu,memory||other.memory,disk||other.disk);}
        boolean covers(Need other){return (!other.cpu||cpu)&&(!other.memory||memory)&&(!other.disk||disk);}
    }
    private final Map<Tools.Card,Target> visible=new IdentityHashMap<>();
    private final Function<String,double[]> sample;
    private final Timer next=new Timer(1500,e->request());
    private SwingWorker<double[],Void> worker;
    private long version,lastRead,lastDisk;
    private double[] snapshot;
    private Need published;
    private boolean hidden;
    MetricHub(Function<String,double[]> sample){
        this.sample=sample;
        next.setRepeats(false);
    }
    void watch(Tools.Card c,Target target){
        if(c.preview)return;
        c.addHierarchyListener(e->{
            if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0){
                if(!c.closed()&&c.isShowing())join(c,target);else leave(c);
            }
        });
        c.addPropertyChangeListener(Ink.flag,e->{
            if(visible.containsKey(c))schedule(0);
        });
        if(c.isShowing()&&!c.closed())join(c,target);
    }
    private int interval(){
        if(visible.keySet().stream().anyMatch(c->c.kind.equals("cpu")||c.kind.equals("ram")))return 1500;
        return visible.keySet().stream().anyMatch(c->c.kind.equals("system"))?2500:10000;
    }
    private Need need(){
        Need n=new Need(false,false,false);
        for(var c:visible.keySet())n=n.or(Need.forCard(c));
        return n;
    }
    void join(Tools.Card c,Target target){
        if(c.preview||visible.put(c,target)!=null)return;
        target.reset();
        long age=System.currentTimeMillis()-lastRead;
        if(!hidden&&snapshot!=null&&age>=0&&age<interval()&&published.covers(Need.forCard(c))){
            target.measured(snapshot);
        }else schedule(0);
    }
    void leave(Tools.Card c){
        if(visible.remove(c)==null)return;
        if(visible.isEmpty())clear();
    }
    private void clear(){
        version++;next.stop();lastRead=lastDisk=0;snapshot=null;published=null;
        visible.values().forEach(Target::reset);
    }
    void privacy(boolean locked){
        if(!javax.swing.SwingUtilities.isEventDispatchThread()){
            javax.swing.SwingUtilities.invokeLater(()->privacy(locked));return;
        }
        hidden=locked;clear();
        if(!locked)schedule(0);
    }
    private void schedule(int delay){
        if(hidden||visible.isEmpty()||worker!=null)return;
        next.setInitialDelay(delay);next.restart();
    }
    private void request(){
        if(hidden||visible.isEmpty()||worker!=null)return;
        Need need=need();
        long now=System.currentTimeMillis();
        if(lastRead!=0&&(now<lastRead||now-lastRead>interval()+3500))clear();
        long token=version;
        boolean diskDue=need.disk&&(lastDisk==0||now<lastDisk||now-lastDisk>=2500);
        double[] cached=snapshot;
        worker=new SwingWorker<>(){
            @Override protected double[] doInBackground(){
                return read(need,diskDue,cached,sample);
            }
            @Override protected void done(){
                worker=null;
                if(token!=version||hidden||visible.isEmpty()){schedule(0);return;}
                long end=System.currentTimeMillis();
                if(end<now||end-now>interval()+3500){clear();schedule(0);return;}
                try{snapshot=get();}
                catch(Exception failure){clear();schedule(interval());return;}
                published=need;lastRead=end;
                if(diskDue)lastDisk=end;
                if(!need.disk)lastDisk=0;
                for(var e:visible.entrySet())if(need.covers(Need.forCard(e.getKey())))e.getValue().measured(snapshot);
                Need current=need();
                schedule(need.covers(current)?interval():0);
            }
        };
        worker.execute();
    }
    static double[] read(Need need,boolean diskDue,double[] cached,Function<String,double[]> reader){
        if(!need.cpu&&!need.memory)return reader.apply("disks");
        if(need.cpu&&need.memory&&diskDue)return reader.apply("system");
        double[] result=reader.apply(need.cpu?(need.memory?"ink":"cpu"):"ram");
        if(need.disk){
            double[] disk=diskDue||cached==null?reader.apply("disks"):cached;
            result[2]=disk[2];result[5]=disk[5];result[6]=disk[6];
            if(result.length>7)result[7]=((int)result[7]&3)|(ToolVisual.denied(disk,2)?4:0);
        }
        return result;
    }
}
