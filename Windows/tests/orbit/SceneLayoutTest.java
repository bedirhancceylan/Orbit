package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.time.*;
import javax.imageio.ImageIO;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** Optional output folder for worst-case word clock and projection proofs. */
public final class SceneLayoutTest {
    private static void bounds(){
        double[] x=new double[8],y=new double[8];
        for(int height:new int[]{106,114,185}){
            for(int yaw=0;yaw<360;yaw+=2)for(int pitch=0;pitch<360;pitch+=2){
                ToolVisual.project(324,height,Math.toRadians(yaw),Math.toRadians(pitch),x,y);
                for(int i=0;i<8;i++)check(x[i]>=4&&x[i]<=320&&y[i]>=4&&y[i]<=height-4,"edge escaped");
            }
        }
    }
    private static void words(Graphics2D page,Ui.Mode language,int row){
        Ui.activate(language);
        int hour=0,minute=0,wideHour=0,wideMinute=0;
        var hm=page.getFontMetrics(Tools.font(36));var mm=page.getFontMetrics(Tools.font(30));
        for(int i=0;i<1440;i++){
            var t=LocalTime.ofSecondOfDay(i*60L);
            String h=ToolTime.hours(t),m=ToolTime.minutes(t);
            int hs=ToolTime.wordSize(page,h,296,36),ms=ToolTime.wordSize(page,m,296,30);
            check(page.getFontMetrics(Tools.font(hs)).stringWidth(h)<=296,"hours");
            check(page.getFontMetrics(Tools.font(ms)).stringWidth(m)<=296,"minutes");
            if(hm.stringWidth(h)>wideHour){wideHour=hm.stringWidth(h);hour=t.getHour();}
            if(mm.stringWidth(m)>wideMinute){wideMinute=mm.stringWidth(m);minute=t.getMinute();}
        }
        var cases=new LocalTime[]{LocalTime.MIDNIGHT,LocalTime.of(23,59),LocalTime.of(hour,minute)};
        for(int i=0;i<3;i++){
            int x=12+i*364,y=12+row*197;
            page.setColor(Ink.black);page.fillRoundRect(x,y,352,185,52,52);
            var g=(Graphics2D)page.create(x+14,y+14,324,157);
            ToolTime.wordFace(g,324,LocalDate.of(2026,9,30).atTime(cases[i]));g.dispose();
        }
    }
    private static void render(Path target)throws Exception{
        for(int scale:new int[]{1,2}){
            var img=new BufferedImage(1104*scale,406*scale,BufferedImage.TYPE_INT_RGB);
            var g=img.createGraphics();g.scale(scale,scale);Cards.quality(g);
            g.setColor(Cards.bg);g.fillRect(0,0,1104,406);
            words(g,Ui.Mode.TR,0);words(g,Ui.Mode.EN,1);g.dispose();
            if(target!=null)ImageIO.write(img,"PNG",target.resolve("word-"+scale+"x.png").toFile());
        }
    }
    public static void main(String[] args)throws Exception{
        bounds();
        Path path=args.length==0?null:Files.createDirectories(Path.of(args[0]));
        SwingUtilities.invokeAndWait(()->{
            try{render(path);}catch(Exception error){throw new RuntimeException(error);}
        });
        System.out.println("Scenes · cube at 97,200 angles and sizes, TR/EN all 1,440 minutes at 100% and 200% passed");
    }
}
