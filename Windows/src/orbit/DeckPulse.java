package orbit;

import java.util.*;

/** One finite pass across sufficiently visible covers. No timer per sample.
 * All timestamps are monotonic milliseconds, independent of displayed values. */
final class DeckPulse {
    static final int LENGTH=540;
    private List<Integer> visible=List.of();
    private final Set<Integer> played=new HashSet<>();
    private final LinkedHashMap<Integer,Long> starts=new LinkedHashMap<>();
    private int next,hot=-1;
    private long ready,idle,stagger;
    void stop(){
        starts.clear();played.clear();visible=List.of();hot=-1;next=0;ready=idle=stagger=0;
    }
    void visible(List<Integer> ids,int focus,long now,boolean scrolled){
        if(ids.isEmpty()){stop();return;}
        if(!ids.equals(visible)||scrolled){
            boolean first=visible.isEmpty();
            starts.keySet().retainAll(ids);played.retainAll(ids);visible=List.copyOf(ids);
            ready=now+(first&&!scrolled?0:120);idle=ready+6000;
            if(scrolled)starts.clear();
        }
        if(focus!=hot){
            hot=focus;idle=now+6000;
            if(hot>=0&&ids.contains(hot)){
                starts.clear();starts.put(hot,now);played.add(hot);
            }
        }
    }
    int update(long now){
        starts.values().removeIf(at->now-at>=LENGTH);
        if(visible.isEmpty())return 0;
        if(hot<0&&now>=ready&&now>=stagger&&starts.size()<3){
            for(int id:visible)if(!played.contains(id)){
                played.add(id);starts.put(id,now);stagger=now+75;idle=now+LENGTH+6000;break;
            }
            if(starts.isEmpty()&&now>=idle){
                starts.put(visible.get(next++%visible.size()),now);idle=now+LENGTH+6000;
            }
        }
        if(!starts.isEmpty())return 16;
        if(hot>=0)return 0;
        long deadline=played.size()<visible.size()?Math.max(ready,stagger):idle;
        return (int)Math.max(1,Math.min(6500,deadline-now));
    }
    int count(){return starts.size();}
    double value(int id,long now){
        Long start=starts.get(id);
        if(start==null||now<start||now>=start+LENGTH)return 0;
        double x=Math.sin((now-start)*Math.PI/LENGTH);
        return x*x;
    }
}
