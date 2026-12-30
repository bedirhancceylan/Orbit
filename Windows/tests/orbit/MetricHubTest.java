package orbit;

import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;
import javax.swing.SwingUtilities;

/** R4-01. No access to system counters, public services or an interactive desktop. */
public final class MetricHubTest {
    private static void check(boolean ok){if(!ok)throw new AssertionError();}
    private static final class View implements MetricHub.Target{
        final CountDownLatch done=new CountDownLatch(1);
        volatile double[] data;
        public void measured(double[] frame){check(SwingUtilities.isEventDispatchThread());data=frame;done.countDown();}
        public void reset(){data=null;}
    }
    static Tools.Card card(String kind){return new Tools.Card(kind,new Properties(),()->{},false);}
    public static void main(String[] args)throws Exception{
        AtomicInteger reads=new AtomicInteger();
        var hub=new MetricHub(key->{
            check(!SwingUtilities.isEventDispatchThread());check(key.equals("system"));reads.incrementAndGet();
            return new double[]{.4,.5,.7,8.,16.,30.,100.};
        });
        var a=new View();var b=new View();var c=new View();var d=new View();
        Tools.Card[] cards=new Tools.Card[4];
        SwingUtilities.invokeAndWait(()->{
            hub.join(cards[0]=card("cpu"),a);hub.join(cards[1]=card("ram"),b);hub.join(cards[2]=card("system"),c);
        });
        check(a.done.await(8,TimeUnit.SECONDS)&&b.done.await(8,TimeUnit.SECONDS)&&c.done.await(8,TimeUnit.SECONDS));
        SwingUtilities.invokeAndWait(()->{
            check(a.data==b.data&&b.data==c.data&&reads.get()==1);
            hub.join(cards[3]=card("disks"),d);check(d.data==b.data&&reads.get()==1);
            hub.privacy(true);check(a.data==null&&b.data==null&&c.data==null&&d.data==null);
            for(var widget:cards){hub.leave(widget);widget.dispose();}
            hub.privacy(false);
        });
        var calls=new ArrayList<String>();
        var frame=MetricHub.read(new MetricHub.Need(true,true,true),false,new double[]{0,0,.7,0,0,30.,100.},key->{
            calls.add(key);return new double[]{.5,.25,-1,4.,16.,-1,-1};
        });
        check(calls.equals(List.of("ink"))&&frame[0]==.5&&frame[1]==.25&&frame[2]==.7&&frame[6]==100.);
        System.out.println("Shared measurements · one source, isolated subscribers, hide, lock and cached disk passed");
    }
}
