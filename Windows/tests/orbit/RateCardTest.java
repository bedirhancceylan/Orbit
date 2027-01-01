package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** One rate leads, all three have room, and only a rate that is new rolls. */
public final class RateCardTest {
    private static final class Desk extends JPanel{@Override public boolean isShowing(){return true;}}
    private static List<WordRecorder.Word> paint(CardMotion motion,Map<String,String> rates){
        var image=new BufferedImage(CardLook.ROOM,68,BufferedImage.TYPE_INT_ARGB);var g=image.createGraphics();Cards.quality(g);
        var pen=new WordRecorder(g);ToolOnline.rates(pen,CardLook.ROOM,68,motion.frame(true),rates::get);g.dispose();return pen.words;
    }
    private static void room(){
        for(var rates:List.of(Map.of("TRY","44,20","USD","1,08","GBP","0,85"),Map.of("TRY","44,2013","USD","1,0812","GBP","0,8512"),
                Map.of("TRY","1.044,2013","USD","1,0812","GBP","10,8512"),Map.of("TRY","—","USD","—","GBP","—"))){
            var words=paint(CardMotion.of(new JPanel()),rates);
            double lead=words.stream().filter(w->w.font().getSize()==44).mapToDouble(w->w.ink().getMaxX()).max().orElse(-1);
            double unit=words.stream().filter(w->w.text().equals("TRY")).mapToDouble(w->w.ink().getMaxX()).max().orElse(-1);
            double beside=words.stream().filter(w->w.text().equals("USD")||w.text().equals("GBP")).mapToDouble(w->w.ink().getMinX()).min().orElse(-1);
            check(lead>0&&unit>lead&&beside-unit>12,"The leading rate has no room "+rates+" "+lead+" "+unit+" "+beside);
            check(words.stream().allMatch(w->!w.cut()&&w.ink().getMinX()>-1&&w.ink().getMaxX()<=CardLook.ROOM+.5),"A rate leaves the card "+rates);
        }
    }
    /** From the edge of the card to the first ink on each side, at twice the size. */
    private static void insets(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            var surface=new Cards.Surface(Cards.create("rates",CardWordsTest.used("rates"),()->{},false),0);
            var look=CardWordsTest.look("rates","used",surface);
            check(look.left()>19&&look.left()<22.5&&look.right()>19&&look.bottom()>19&&look.bottom()<25,
                "Insets %.1f %.1f %.1f in ".formatted(look.left(),look.right(),look.bottom())+mode);
            check(((JComponent)surface.getComponent(0)).getAccessibleContext().getAccessibleName().contains("TRY, "),"The numbers are not spoken");
            Cards.dispose("rates",(JComponent)surface.getComponent(0));
        }
        Ui.activate(Ui.Mode.TR);
    }
    public static void main(String[] args) throws Exception {
        var desk=new Desk();var old=Map.of("TRY","44,2013","USD","1,0812","GBP","0,8512");var next=Map.of("TRY","44,3120","USD","1,0812","GBP","0,8531");
        SwingUtilities.invokeAndWait(()->{
            room();insets();
            check(paint(CardMotion.of(desk),old).stream().allMatch(w->w.alpha()<1),"The first rates arrive");
        });
        Thread.sleep(600);
        SwingUtilities.invokeAndWait(()->{
            var motion=CardMotion.of(desk);int still=paint(motion,old).size();check(!motion.running(),"The same rates move");
            check(paint(motion,next).size()>=still&&motion.running(),"A new rate does not roll");
        });
        // The unit follows its number like on a spring, a little longer than half a second.
        Thread.sleep(700);
        SwingUtilities.invokeAndWait(()->{
            var motion=CardMotion.of(desk);var words=paint(motion,next);check(!motion.running()&&words.stream().allMatch(w->w.alpha()==1),"The motion does not end");
            Ink.reduced=true;try{paint(motion,old);check(!motion.running(),"Motion although it is reduced");}finally{Ink.reduced=false;}
        });
        System.out.println("Rate card · one leading number, room for long ones, insets, spoken words, one arrival and rolling digits passed");
    }
}
