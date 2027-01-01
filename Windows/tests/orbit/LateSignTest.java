package orbit;

import java.util.Properties;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import javax.swing.SwingUtilities;

/** A card says that it works only when the work takes a moment. Headless and offline. */
public final class LateSignTest {
    static void check(boolean ok,String reason){if(!ok)throw new AssertionError(reason);}
    /** How often the sign came for work of this length. */
    static int signs(long millis)throws Exception{
        var signs=new AtomicInteger();var done=new CountDownLatch(1);var card=new Tools.Card[1];
        SwingUtilities.invokeAndWait(()->{
            card[0]=(Tools.Card)Tools.create("note",new Properties(),()->{},false);
            card[0].late(signs::incrementAndGet);
            check(!card[0].busy(),"nothing to do");
            card[0].async(()->{Thread.sleep(millis);return true;},ok->done.countDown(),done::countDown);
            card[0].late(signs::incrementAndGet);
        });
        check(done.await(20,TimeUnit.SECONDS),"the work ends");
        Thread.sleep(600);
        SwingUtilities.invokeAndWait(()->card[0].dispose());
        return signs.get();
    }
    public static void main(String[] args)throws Exception{
        check(signs(0)==0,"short work shows nothing");
        check(signs(1500)==1,"long work says so once");
        System.out.println("Late sign: ok");
    }
}
