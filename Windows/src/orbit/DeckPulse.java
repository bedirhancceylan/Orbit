package orbit;

import java.util.*;

/** At most three one-shot transitions. No per-poster timers or idle polling. */
final class DeckPulse {
    static final int LENGTH=960;
    private List<Integer> visible=List.of();
    private final Set<Integer> played=new HashSet<>();
    private final LinkedHashMap<Integer,Long> starts=new LinkedHashMap<>();
    private long ready,stagger;
    void stop(){
        starts.clear();played.clear();visible=List.of();ready=stagger=0;
    }
    void visible(List<Integer> ids,int focus,long now,boolean scrolled){
        if(ids.isEmpty()){stop();return;}
        if(!ids.equals(visible)||scrolled){
            boolean first=visible.isEmpty();
            starts.keySet().retainAll(ids);played.retainAll(ids);visible=List.copyOf(ids);
            ready=now+(first&&!scrolled?0:120);
            if(scrolled){starts.clear();stagger=0;}
        }
        if(!scrolled&&focus>=0&&ids.contains(focus)&&!played.contains(focus)&&starts.size()<3){
            starts.put(focus,now);played.add(focus);stagger=now+75;
        }
    }
    int update(long now){
        starts.values().removeIf(at->now-at>=LENGTH);
        if(visible.isEmpty())return 0;
        if(now>=ready&&now>=stagger&&starts.size()<3){
            for(int id:visible)if(played.add(id)){starts.put(id,now);stagger=now+75;break;}
        }
        if(!starts.isEmpty())return 16;
        if(played.size()>=visible.size())return 0;
        return (int)Math.max(1,Math.max(ready,stagger)-now);
    }
    int count(){return starts.size();}
    double value(int id,long now){
        Long start=starts.get(id);
        if(start==null||now<start||now>=start+LENGTH)return 0;
        double x=Math.sin((now-start)*Math.PI/LENGTH);
        return x*x;
    }
}
