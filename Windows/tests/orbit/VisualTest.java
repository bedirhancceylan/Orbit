package orbit;

import java.awt.Rectangle;
import java.time.*;
import java.util.Properties;
import javax.swing.SwingUtilities;

public final class VisualTest {
    private static void check(boolean ok){if(!ok)throw new AssertionError();}
    private static void scenes(){
        for(String id:new String[]{"stars","cube","breathe","photo"}){
            var c=Tools.create(id,new Properties(),()->{},false);
            var m=ToolVisual.motion(c);
            if(id.equals("photo"))check(m==null&&ToolVisual.motionLabel(c)==null);
            else if(id.equals("breathe")){
                check(ToolVisual.motionLabel(c)==null);
                Ink.reduced=true;m.toggle();check(m.advancing);m.toggle();check(m.time()==0);Ink.reduced=false;
            }else{
                check(m.advancing&&ToolVisual.motionLabel(c).equals("Hareketi durdur"));
                m.toggle();double frozen=m.time();
                Ink.reduced=true;m.sync();check(!m.advancing&&ToolVisual.motionLabel(c)==null);m.toggle();
                Ink.reduced=false;m.sync();check(!m.advancing&&m.time()==frozen);
                m.toggle();check(m.advancing);
                Ink.reduced=true;m.sync();check(!m.advancing);
                Ink.reduced=false;m.sync();check(m.advancing);
            }
            Tools.dispose(c);
        }
    }
    public static void main(String[] args)throws Exception{
        check(ToolVisual.breathPhase(4).equals("Ver")&&ToolVisual.breathSeconds(4)==6);
        check(ToolVisual.breathPhase(10).equals("Al")&&ToolVisual.breathSeconds(10)==4);
        check(ToolVisual.breathSeconds(9.999)==1);
        var day=ZonedDateTime.parse("2026-03-28T12:00:00+01:00[Europe/Berlin]");
        check(Duration.between(day.toInstant(),ToolVisual.moonDay(day,1)).toHours()==23);
        check(ToolWork.photoBounds(320,240,100,200,false).equals(new Rectangle(100,0,120,240)));
        check(ToolWork.photoBounds(320,240,100,200,true).equals(new Rectangle(0,-200,320,640)));
        SwingUtilities.invokeAndWait(VisualTest::scenes);
        System.out.println("Scenes · paused motion, reduced motion, breathing boundaries, local lunar offsets and photo crops passed");
    }
}
