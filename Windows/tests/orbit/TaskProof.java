package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.Properties;
import javax.imageio.ImageIO;
import javax.swing.*;

/** Real task components only. Home, strings, session clock and study file are synthetic. */
public final class TaskProof {
    public static void main(String[] args)throws Exception{
        if(args.length>1)SwingUtilities.invokeAndWait(()->Ui.activate(Ui.Mode.valueOf(args[1])));
        Path target=Path.of(args[0]);
        Files.createDirectories(target);
        Path fixture=Files.createTempDirectory("task-proof-");
        try{
            SwingUtilities.invokeAndWait(()->{
                for(int factor:new int[]{1,2})try{
                    BufferedImage image=new BufferedImage(750*factor,1486*factor,BufferedImage.TYPE_INT_RGB);
                    var graphics=image.createGraphics();graphics.scale(factor,factor);Cards.quality(graphics);
                    graphics.setColor(new Color(0x333941));graphics.fillRect(0,0,750,1486);
                    for(int n=0;n<8;n++){
                        TimeCards.initialize(fixture);
                        long[] now={TaskFocusTest.START};
                        Properties p=new Properties();p.setProperty("item.size","3");
                        p.setProperty("item.0","0Tasarım notlarını düzenle");p.setProperty("item.1","0Haftalık özeti hazırla");
                        p.setProperty("item.2","1Kitapları iade et");
                        var card=new Tools.Card("tasks",p,()->{},false);
                        var list=new TaskList(card,()->now[0]);Ink.apply(card,n%2==0);
                        if(n!=0){list.choose(1);if(n!=1)list.start();}
                        if(n>=2){
                            for(int j=0;j<(n==7?1500:60);j++){now[0]+=1000;list.focus.observe();}
                            if(n==3)list.focus.pause();
                            if(n==4){ToolsTest.find(card,JButton.class,"+").doClick(0);list.draft.setText("Çalışırken yeni görev");}
                            if(n==5)list.focus.review();
                            if(n==6)TimeCards.privacy(true);
                        }
                        var surface=new Cards.Surface(card,0);surface.setSize(320,320);Cards.layout(surface);
                        var g=(Graphics2D)graphics.create(15+368*(n%2),15+368*(n/2),352,352);
                        surface.printAll(g);g.dispose();card.dispose();TimeCards.privacy(false);
                    }
                    graphics.dispose();
                    ImageIO.write(image,"PNG",target.resolve("W05-22-"+factor+"x.png").toFile());
                }catch(Exception failure){throw new RuntimeException(failure);}
            });
        }finally{
            try(var children=Files.walk(fixture)){
                for(var p:children.sorted(java.util.Comparator.reverseOrder()).toList())Files.deleteIfExists(p);
            }
        }
    }
}
