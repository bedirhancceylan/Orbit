package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.awt.image.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import javax.imageio.ImageIO;
import javax.swing.*;

/** Opens every card as a real window on the real desktop and measures what the screen shows. */
public final class Ruler {
    static Orbit app;static JWindow back;static final Color BACK=new Color(0x7f3fbf);
    @SuppressWarnings("unchecked") static Map<Window,WindowsDesktop.Tile> tiles(){
        try{var f=Orbit.class.getDeclaredField("desktop");f.setAccessible(true);return (Map<Window,WindowsDesktop.Tile>)(Map<?,?>)((WindowsDesktop)f.get(app)).tiles;}
        catch(ReflectiveOperationException e){throw new IllegalStateException(e);}
    }
    static BufferedImage device(Robot robot,Rectangle area){
        var all=robot.createMultiResolutionScreenCapture(area).getResolutionVariants();return (BufferedImage)all.get(all.size()-1);
    }
    public static void main(String[] args) throws Exception {
        Path out=Files.createDirectories(Path.of(args[0])),root=Files.createTempDirectory("orbit-ruler-");
        var board=new Board(root);board.protectIcons=false;TimeCards.initialize(root);var robot=new Robot();
        EventQueue.invokeAndWait(()->{
            Ui.activate(Ui.Mode.TR);app=new Orbit(board);app.start(root);app.frame.setVisible(false);
            back=new JWindow();back.setBackground(BACK);back.getContentPane().setBackground(BACK);back.setBounds(WindowsDesktop.screens().get(0));back.setVisible(true);
        });
        Thread.sleep(700);
        var rows=new ArrayList<String>();
        rows.add("kart\tpencere\tgörünen\tölçek\tköşe artığı\tkenar dışı");
        for(String kind:Ink.catalog){
            EventQueue.invokeAndWait(()->{back.toFront();app.addCard(kind,null);});
            Thread.sleep(260);
            var tile=new WindowsDesktop.Tile[1];
            EventQueue.invokeAndWait(()->{tile[0]=tiles().values().iterator().next();tile[0].window().toFront();});
            Thread.sleep(180);
            var bounds=tile[0].window().getBounds();var around=new Rectangle(bounds);around.grow(12,12);
            var shot=device(robot,around);double s=shot.getWidth()/(double)around.width;
            int left=9999,top=9999,right=-1,bottom=-1,residue=0,outside=0;
            var round=new RoundRectangle2D.Double(12*s-1,12*s-1,bounds.width*s+2,bounds.height*s+2,70*s+2,70*s+2);
            for(int y=0;y<shot.getHeight();y++)for(int x=0;x<shot.getWidth();x++){
                int seen=shot.getRGB(x,y)&0xffffff;if(seen==(BACK.getRGB()&0xffffff))continue;
                left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=Math.max(bottom,y);
                if(!round.contains(x+.5,y+.5)){if(x>=12*s&&y>=12*s&&x<(12+bounds.width)*s&&y<(12+bounds.height)*s)residue++;else outside++;}
            }
            rows.add(kind+"\t"+bounds.width+"×"+bounds.height+"\t"+Math.round((right-left+1)/s*10)/10.+"×"+Math.round((bottom-top+1)/s*10)/10.+"\t"+s+"\t"+residue+"\t"+outside);
            if(List.of("ink.pomodoro","clock","tasks","world","rhythm").contains(kind))ImageIO.write(shot,"PNG",out.resolve("window-"+kind+".png").toFile());
            EventQueue.invokeAndWait(()->{
                var t=tile[0];tiles().remove(t.window());board.items.remove(t.data());Cards.dispose(t.data().kind,t.view());t.window().dispose();
            });
        }
        for(String row:rows)System.out.println("RULER\t"+row);
        Files.write(out.resolve("ruler.tsv"),rows);System.exit(0);
    }
}
