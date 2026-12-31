package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import javax.imageio.ImageIO;
import javax.swing.*;

/** Every card of the catalog in its real size, with examples and as a new card. */
public final class Sheet {
    /** The scale of the display, so that words are measured the way a real window does it. */
    static final double S=GraphicsEnvironment.isHeadless()?1:GraphicsEnvironment.getLocalGraphicsEnvironment().getDefaultScreenDevice().getDefaultConfiguration().getDefaultTransform().getScaleX();
    static void draw(Graphics2D g,JComponent surface,int x,int y,Dimension size){
        var window=new JWindow();window.setLayout(null);window.add(surface);window.setBounds(-4000,-4000,size.width,size.height);window.addNotify();
        surface.setBounds(0,0,size.width,size.height);Cards.layout(surface);Cards.layout(surface);
        var c=(Graphics2D)g.create(x,y,size.width,size.height);Cards.quality(c);surface.printAll(c);c.dispose();
        window.remove(surface);window.dispose();
    }
    static void page(Path target,String name,List<String> keys,boolean live)throws Exception{
        int cols=4,rows=(keys.size()+cols-1)/cols;
        int[] heights=new int[rows];
        for(int i=0;i<keys.size();i++)heights[i/cols]=Math.max(heights[i/cols],Cards.size(keys.get(i)).height);
        int total=16;for(int h:heights)total+=h+34;
        var image=new BufferedImage((int)((cols*336+16)*S),(int)(total*S),BufferedImage.TYPE_INT_RGB);
        var g=image.createGraphics();Cards.quality(g);if(Boolean.getBoolean("orbit.fractional"))g.setRenderingHint(RenderingHints.KEY_FRACTIONALMETRICS,RenderingHints.VALUE_FRACTIONALMETRICS_ON);g.scale(S,S);g.setColor(new Color(0x4a5260));g.fillRect(0,0,9999,9999);
        int y=16;
        for(int row=0;row<rows;row++){
            for(int col=0;col<cols&&row*cols+col<keys.size();col++){
                String key=keys.get(row*cols+col);int x=16+col*336;var size=Cards.size(key);
                g.setColor(Color.WHITE);g.setFont(CardStyle.font(Font.BOLD,12));g.drawString(key+" · "+Cards.name(key).trim(),x,y+12);
                try{
                    JComponent surface=live?new Cards.Surface(Cards.create(key,new Properties(),()->{},false),0):Example.surface(key);
                    draw(g,surface,x,y+18,size);
                    Component view=((Container)surface).getComponent(0);Cards.dispose(key,(JComponent)view);
                }catch(Throwable problem){g.setColor(Color.PINK);g.drawString(problem.toString(),x,y+60);}
            }
            y+=heights[row]+34;
        }
        g.dispose();ImageIO.write(image,"PNG",target.resolve(name+".png").toFile());System.out.println(name+" "+image.getWidth()+"x"+image.getHeight());
    }
    public static void main(String[] args)throws Exception{
        Path target=Files.createDirectories(Path.of(args[0]));
        var keys=new ArrayList<>(Ink.catalog);keys.sort(Comparator.comparingInt(k->Cards.size(k).height));
        System.out.println("scale "+S+", "+keys.size()+" cards, "+System.getProperty("os.name")+", "+CardStyle.font(Font.PLAIN,12).getFamily());
        for(Ui.Mode mode:List.of(Ui.Mode.TR,Ui.Mode.EN))SwingUtilities.invokeAndWait(()->{
            try{
                Ui.activate(mode);
                for(int page=0;page*12<keys.size();page++){
                    var part=keys.subList(page*12,Math.min(keys.size(),page*12+12));
                    page(target,"example-"+mode.name().toLowerCase(Locale.ROOT)+"-"+(page+1),part,false);
                    page(target,"new-"+mode.name().toLowerCase(Locale.ROOT)+"-"+(page+1),part,true);
                }
            }catch(Exception failure){throw new RuntimeException(failure);}
        });
        System.exit(0);
    }
}
