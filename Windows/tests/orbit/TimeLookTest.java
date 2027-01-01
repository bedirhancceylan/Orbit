package orbit;

import java.awt.*;
import java.awt.event.MouseEvent;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** The cards of the time: the same distance to all four sides, and every control where it is painted. */
public final class TimeLookTest {
    private static Properties state(String... pairs){var data=new Properties();for(int i=0;i<pairs.length;i+=2)data.setProperty(pairs[i],pairs[i+1]);return data;}
    /** How far everything on the ground of a card stays away from the left, the top, the right and the bottom. */
    private static double[] insets(String key,Properties data){
        var view=Cards.create(key,data,()->{},false);var surface=new Cards.Surface(view,0);surface.setSize(Cards.size(key));Cards.layout(surface);Cards.layout(surface);
        int w=surface.getWidth()*2,h=surface.getHeight()*2,left=w,top=h,right=-1,bottom=-1;
        var image=new BufferedImage(w,h,BufferedImage.TYPE_INT_ARGB);var g=image.createGraphics();Cards.quality(g);g.scale(2,2);surface.printAll(g);g.dispose();Cards.dispose(key,view);
        var ground=CardLook.GROUND;
        for(int y=0;y<h;y++)for(int x=0;x<w;x++){
            var at=new Color(image.getRGB(x,y),true);
            // The round edge of the card itself is not fully there.
            if(at.getAlpha()<255||Math.abs(at.getRed()-ground.getRed())+Math.abs(at.getGreen()-ground.getGreen())+Math.abs(at.getBlue()-ground.getBlue())<24)continue;
            left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=Math.max(bottom,y);
        }
        return new double[]{left/2.,top/2.,(w-1-right)/2.,(h-1-bottom)/2.};
    }
    private static void even(String key,Properties data){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var all=insets(key,data);
            // A short line may end earlier at the right, and letters without dots begin lower.
            boolean words=List.of("clock","digital","word").contains(key);
            for(int i=0;i<4;i++)check(words&&i==2?all[i]>=CardLook.INSET-2.5:Math.abs(all[i]-CardLook.INSET)<=(words?4:2.5),"uneven "+key+" "+mode+" "+data+" "+Arrays.toString(all));
        }
        Ui.activate(Ui.Mode.TR);
    }
    private static void timers(){
        for(String key:List.of("timer","ink.timer","pomodoro","ink.pomodoro")){
            even(key,state());even(key,state("time.carried","61000"));even(key,state("time.duration0","86400000","time.label","Bir sonraki sınavdan önce son tekrar"));
        }
        for(var data:List.of(state(),state("time.carried","90061230","time.laps","30000,60000")))even("stopwatch",data);
        // A press on the middle of a control means what is written there.
        for(var row:Map.of("timer",List.of("1 dk","3 dk","5 dk","10 dk","25 dk","Kart işlemleri"),"pomodoro",List.of("25/5 dk","50/10 dk","Konuya göre günlük çalışma","Kart işlemleri"),
                "stopwatch",List.of("Tur kaydet","Tur sürelerini gör","Sıfırla")).entrySet()){
            var view=Cards.create(row.getKey(),new Properties(),()->{},false);view.setSize(320,168);var found=new ArrayList<String>();
            for(int x=20;x<300;x++){String tip=view.getToolTipText(new MouseEvent(view,MouseEvent.MOUSE_MOVED,1,0,x,130,0,false));if(found.isEmpty()||!found.get(found.size()-1).equals(tip))found.add(tip);}
            check(found.equals(row.getValue()),"the row of "+row.getKey()+" "+found);Cards.dispose(row.getKey(),view);
        }
    }
    private static void faces(){
        var zone=java.time.ZoneId.of("Europe/Istanbul");
        try{
            for(String time:List.of("2026-12-30T14:08:48","2026-12-30T20:42:08")){
                Tools.time=java.time.Clock.fixed(java.time.LocalDateTime.parse(time).atZone(zone).toInstant(),zone);
                for(String key:List.of("clock","digital","flip","word"))even(key,state());
            }
        }finally{Tools.time=java.time.Clock.systemDefaultZone();}
    }
    public static void main(String[] args) throws Exception {
        SwingUtilities.invokeAndWait(()->{Ui.activate(Ui.Mode.TR);timers();faces();});
        System.out.println("Time · one distance to all sides in both languages and every control in its place passed");
    }
}
