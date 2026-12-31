package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;

final class Cards {
    static final Color bg=new Color(0x17191e),side=new Color(0x14161b),muted=CardStyle.SUB;
    static final List<String> time=List.of("timer","pomodoro","stopwatch");
    static final List<String> list;
    static {var all=new ArrayList<>(time);all.add("limits");all.add("music");all.add("nearby");all.addAll(Tools.kinds());list=List.copyOf(all);}
    static String name(String k){return Ink.pick(k)?Ink.label(k):Ui.t(originalName(k));}
    static String originalName(String k){if(Ink.pick(k))return Ink.originalTitle(k)+"   ·   Ink 01";return switch(k){case "nearby"->"Yakınlar";case "music"->"Müzik";case "timer"->"Zamanlayıcı";case "pomodoro"->"Ders odağı";case "stopwatch"->"Kronometre";case "limits"->"AI limitleri";default->Tools.originalName(k);};}
    static String category(String k){k=Ink.base(k);return k.equals("nearby")?"Ders":k.equals("music")?"Keyif":time.contains(k)?"Saat ve sayaç":k.equals("limits")?"Geliştirme":Tools.category(k);}
    static Dimension size(String k){k=Ink.base(k);return time.contains(k)||k.equals("music")||k.equals("nearby")||k.equals("limits")?WidgetSize.WIDE.size():Tools.size(k);}
    static JComponent create(String k,Properties data,Runnable changed,boolean preview) {
        boolean ink=Ink.pick(k) || Ink.marked(data);
        String kind=Ink.base(k);
        JComponent card=build(kind,data,changed,preview);
        Ink.apply(card,ink && Ink.supports(kind));
        return card;
    }
    private static JComponent build(String k,Properties data,Runnable changed,boolean preview) {
        if(k.equals("nearby"))return new NearbyCard(preview);
        if(time.contains(k))return TimeCards.create(k,data,changed,preview);
        if(k.equals("music"))return MediaCard.create(data,changed,preview);
        if(k.equals("limits"))return UsageCard.create(data,changed,preview);
        return Tools.create(k,data,changed,preview);
    }
    static void dispose(String k,JComponent card) {
        ResultMotion.dispose(card);
        k=Ink.base(k);
        if(time.contains(k))TimeCards.dispose(card);
        else if(k.equals("music"))MediaCard.dispose(card);
        else if(k.equals("limits"))UsageCard.dispose(card);
        else if(!k.equals("nearby"))Tools.dispose(card);
    }
    static void quality(Graphics2D g) {
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING,RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_FRACTIONALMETRICS,RenderingHints.VALUE_FRACTIONALMETRICS_ON);
        g.setRenderingHint(RenderingHints.KEY_INTERPOLATION,RenderingHints.VALUE_INTERPOLATION_BICUBIC);
    }
    static class Surface extends JPanel {
        int style;
        boolean selected;
        Surface(JComponent child,int style) {super(new BorderLayout());this.style=style;setOpaque(false);add(child);}
        private static final Color[] top={new Color(0x0d1016),new Color(13,19,29,222),new Color(17,18,28)};
        private static final Color[] bottom={new Color(0x090b10),new Color(11,15,24,224),new Color(11,12,19)};
        Shape outline(double margin){
            double arc=(getWidth()<200?56:70)-2*margin;
            return new RoundRectangle2D.Double(margin,margin,getWidth()-margin*2,getHeight()-margin*2,arc,arc);
        }
        @Override protected void paintComponent(Graphics graphics) {
            Graphics2D g=(Graphics2D)graphics.create();quality(g);
            if(Ink.active(getComponent(0)))g.setColor(Ink.black);
            else if(style==0&&getComponent(0) instanceof Tools.Card stars&&stars.kind.equals("stars")){
                // The sky fills the whole card, also below the buttons.
                g.setPaint(new RadialGradientPaint(getWidth()*.45f,0,getWidth()*.74f,new float[]{0,.68f,1},
                    new Color[]{new Color(0x352d68),new Color(0x101629),new Color(0x0b1120)}));
                g.fill(outline(0));
                g.setPaint(new RadialGradientPaint(getWidth()*.46f,getHeight()*.46f,getWidth()*.44f,new float[]{0,1},
                    new Color[]{new Color(89,81,176,78),new Color(17,22,34,0)}));
            }
            else g.setPaint(new GradientPaint(0,0,top[style],getWidth(),getHeight(),bottom[style]));
            g.fill(outline(0));g.dispose();
        }
        @Override protected void paintChildren(Graphics graphics){
            Graphics2D g=(Graphics2D)graphics.create();quality(g);
            Graphics2D child=(Graphics2D)g.create();
            child.clip(outline(1));super.paintChildren(child);child.dispose();
            if(selected){
                g.setColor(new Color(67,145,255,38));g.fill(outline(1));
                g.setStroke(new BasicStroke(3));g.setColor(new Color(80,175,255));g.draw(outline(2));
            } else if(style!=0&&!Ink.active(getComponent(0))){
                g.setColor(new Color(255,255,255,30));g.draw(outline(1));
            }
            g.dispose();
        }
    }
    static void layout(Container c){
        c.doLayout();
        for(Component child:c.getComponents())if(child instanceof Container box)layout(box);
    }
    static Surface sample(String k){
        JComponent view=create(k,new Properties(),()->{},true);
        var surface=new Surface(view,0);surface.setSize(size(k));layout(surface);return surface;
    }
    static BufferedImage preview(String k){return preview(k,1);}
    static BufferedImage preview(String k,int scale){
        Surface surface=sample(k);
        BufferedImage image=new BufferedImage(surface.getWidth()*scale,surface.getHeight()*scale,BufferedImage.TYPE_INT_ARGB);
        Graphics2D g=image.createGraphics();
        try {quality(g);g.scale(scale,scale);surface.printAll(g);return image;}
        finally {g.dispose();dispose(k,(JComponent)surface.getComponent(0));}
    }
    static BufferedImage icon(int w){return OrbitMark.icon(w);}
}
