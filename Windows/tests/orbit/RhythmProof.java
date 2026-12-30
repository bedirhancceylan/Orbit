package orbit;
import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import javax.imageio.ImageIO;
import javax.swing.*;
import static orbit.RhythmTest.*;

/** Optional R5 visual audit. No real readings, private profile or external services. */
public final class RhythmProof {
    private static BufferedImage render(double scale,Rhythm.Goal goal,Rhythm.Week data,Rhythm.Goal longGoal,Rhythm.Week[] special){
        int width=(int)(756*scale),height=(int)(784*scale);
        var page=new BufferedImage(width,height,BufferedImage.TYPE_INT_RGB);
        var g=page.createGraphics();g.setColor(new Color(0x34363d));g.fillRect(0,0,width,height);
        for(int i=0;i<8;i++){
            var host=new Tools.Card("rhythm",new Properties(),()->{throw new AssertionError();},false);
            int index=i;
            new RhythmCard(host,i<4?goal:longGoal,()->index<4?data:special[index==7?1:index-4]);
            var shell=new Cards.Surface(host,0);shell.setSize(320,168);Cards.layout(shell);
            if(i<=2){
                click(shell,"edit");
                if(i>0)((JTextField)find(host,"minutes")).setText(i==1?"1441":"31");
                check(find(host,"save").isEnabled()==(i==2),"save state "+i);
            }else if(i==3||i==6)click(shell,"day6");
            else if(i==4||i==5)click(shell,"day5");
            var card=draw(shell,scale);
            if(i<3){
                int fill=i==2?0x91f5d2:0x303744;
                check((card.getRGB((int)(237*scale),(int)(130*scale))&0xffffff)==fill,"button fill");
            }
            g.drawImage(card,(int)((17+i%2*370)*scale),(int)((13+i/2*194)*scale),null);
            host.dispose();
        }
        g.dispose();return page;
    }
    private static Rhythm.Week[] daylight(Path dir){
        ZoneId zone=ZoneId.of("Europe/Berlin");
        Rhythm.Week[] data=new Rhythm.Week[3];int i=0;
        for(var d:List.of(LocalDate.of(2026,3,29),LocalDate.of(2026,10,25))){
            var h=new TimeHistory(dir.resolve(d.toString()));
            long a=d.atStartOfDay(zone).toInstant().toEpochMilli(),b=d.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli();
            h.save(new TimeHistory.Entry("a",a,a+43200000,"A"));
            h.save(new TimeHistory.Entry("b",a+43200000,b,"B"));
            data[i++]=Rhythm.week(h,List.of(),zone,b,false);
        }
        long before=Instant.parse("2026-10-25T00:15:00Z").toEpochMilli();
        var h=new TimeHistory(dir.resolve("fold"));
        h.save(new TimeHistory.Entry("a",before,before+90*MIN,"Güz dönemi proje hazırlığı"));
        h.save(new TimeHistory.Entry("b",before+60*MIN,before+75*MIN,"Ders"));
        data[2]=Rhythm.week(h,List.of(),zone,before+100*MIN,false);
        return data;
    }
    public static void main(String[] args)throws Exception{
        if(args.length>1)SwingUtilities.invokeAndWait(()->Ui.activate(Ui.Mode.valueOf(args[1])));
        Path folder=Files.createDirectory(Path.of(args[0]));
        Path dir=Files.createTempDirectory("orbit-sample-");
        try{
            writeDemo(dir);var goal=new Rhythm.Goal(dir);goal.save(30);
            var max=new Rhythm.Goal(dir.resolve("max"));max.save(1440);
            var sample=Rhythm.week(new TimeHistory(dir),List.of(),Z,NOW,false);
            Rhythm.Week[] unusual=daylight(dir);
            for(double scale:new double[]{1,1.25,1.5,2}){
                var result=new BufferedImage[1];
                SwingUtilities.invokeAndWait(()->result[0]=render(scale,goal,sample,max,unusual));
                try(var out=Files.newOutputStream(folder.resolve("W48-"+(int)(scale*100)+".png"),StandardOpenOption.CREATE_NEW)){
                    ImageIO.write(result[0],"png",out);
                }
            }
        }finally{try(var walk=Files.walk(dir)){for(Path p:walk.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}}
    }
}
