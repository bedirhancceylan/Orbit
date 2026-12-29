package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;

final class Cards {
    static final Color bg=new Color(18,19,29),side=new Color(30,31,45),muted=new Color(166,172,197),blue=new Color(100,111,238);
    static final List<String> time=List.of("timer","pomodoro","stopwatch");
    static final List<String> list;
    static {var all=new ArrayList<>(time);all.add("limits");all.add("music");all.addAll(Tools.kinds());list=List.copyOf(all);}
    static String name(String k){if(Ink.pick(k))return Ink.label(k);return switch(k){case "music"->"Müzik";case "timer"->"Timer";case "pomodoro"->"Ders Odak";case "stopwatch"->"Kronometre";case "limits"->"AI Limitleri";default->Tools.name(k);};}
    static String category(String k){k=Ink.base(k);return k.equals("music")?"Keyif":time.contains(k)?"Saat ve sayaç":k.equals("limits")?"Geliştirme":Tools.category(k);}
    static Dimension size(String k){k=Ink.base(k);return (time.contains(k)||k.equals("music"))?new Dimension(352,176):k.equals("limits")?new Dimension(352,220):Tools.size(k);}
    static JComponent create(String k,Properties data,Runnable changed,boolean preview) {
        boolean ink=Ink.pick(k) || Ink.marked(data);
        String kind=Ink.base(k);
        JComponent card=build(kind,data,changed,preview);
        Ink.apply(card,ink && Ink.supports(kind));
        return card;
    }
    private static JComponent build(String k,Properties data,Runnable changed,boolean preview) {
        if(time.contains(k))return TimeCards.create(k,data,changed,preview);
        if(k.equals("music"))return MediaCard.create(data,changed,preview);
        if(k.equals("limits"))return UsageCard.create(data,changed,preview);
        return Tools.create(k,data,changed,preview);
    }
    static void dispose(String k,JComponent card) {
        k=Ink.base(k);
        if(time.contains(k))TimeCards.dispose(card);
        else if(k.equals("music"))MediaCard.dispose(card);
        else if(k.equals("limits"))UsageCard.dispose(card);
        else Tools.dispose(card);
    }
    static void quality(Graphics2D g) {
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING,RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_INTERPOLATION,RenderingHints.VALUE_INTERPOLATION_BICUBIC);
    }
    static class Surface extends JPanel {
        int style;
        boolean selected;
        Surface(JComponent child,int style) {super(new BorderLayout());this.style=style;setOpaque(false);add(child);}
        @Override protected void paintComponent(Graphics graphics) {
            Graphics2D g=(Graphics2D)graphics.create();quality(g);
            int w=getWidth(),h=getHeight();
            if(Ink.active(getComponent(0))){
                g.setColor(Ink.black);g.fillRoundRect(0,0,w,h,72,72);g.dispose();return;
            }
            Color[] top={new Color(62,66,113,231),new Color(34,48,74,181),new Color(17,18,28)};
            Color[] bottom={new Color(24,25,46,243),new Color(19,22,42,185),new Color(11,12,19)};
            g.setPaint(new GradientPaint(0,0,top[style],w,h,bottom[style]));
            g.fillRoundRect(0,0,w,h,42,42);
            g.setColor(new Color(255,255,255,50));g.drawRoundRect(0,0,w-1,h-1,42,42);g.dispose();
        }
        @Override protected void paintChildren(Graphics graphics){
            Graphics2D g=(Graphics2D)graphics.create();quality(g);
            int arc=Ink.active(getComponent(0))?72:42;
            g.clip(new RoundRectangle2D.Double(0,0,getWidth(),getHeight(),arc,arc));super.paintChildren(g);
            if(selected){
                g.setColor(new Color(67,145,255,38));g.fillRect(0,0,getWidth(),getHeight());
                g.setStroke(new BasicStroke(3));g.setColor(new Color(80,175,255));g.drawRoundRect(2,2,getWidth()-4,getHeight()-4,39,39);
            }
            g.dispose();
        }
    }
    static void layout(Container c){
        c.doLayout();
        for(Component child:c.getComponents())if(child instanceof Container box)layout(box);
    }
    static BufferedImage preview(String k) {
        Dimension size=size(k);
        JComponent view=create(k,new Properties(),()->{},true);
        var surface=new Surface(view,1);
        surface.setSize(size);layout(surface);
        BufferedImage image=new BufferedImage(size.width,size.height,BufferedImage.TYPE_INT_ARGB);
        Graphics2D g=image.createGraphics();quality(g);surface.printAll(g);g.dispose();
        dispose(k,view);
        return image;
    }
    static BufferedImage icon(int w) {
        var im=new BufferedImage(w,w,BufferedImage.TYPE_INT_ARGB);
        Graphics2D g=im.createGraphics();quality(g);g.scale(w/64.,w/64.);
        g.setPaint(new GradientPaint(0,0,new Color(47,53,99),64,64,new Color(12,18,48)));g.fillRoundRect(0,0,64,64,16,16);
        g.rotate(-.54,32,32);g.setPaint(new GradientPaint(0,0,new Color(182,131,255),64,64,new Color(76,240,236)));
        g.fillOval(19,18,27,27);g.setStroke(new BasicStroke(3.5f));g.drawOval(5,16,54,32);g.fillOval(47,14,10,10);
        g.dispose();return im;
    }
}
