package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.util.List;
import javax.swing.*;

/** Colours of the topics. Blue belongs to time without a topic. Every pair of
 * hues stays apart on the dark card, also with red-green colour blindness.
 * Further topics repeat the hues as a frame around a darker centre. */
final class TopicInk {
    private TopicInk() {}
    private static final int[] HUES={0xffab6c,0x894ac2,0x29f1b9,0xe95cb6,0xffea48,0xd20143,0x45a66f,0xd16f02};
    private static final Color[] BLUE={new Color(0x98e2ff),new Color(0x43b5ff),new Color(0x297ff5)};
    /** The line of the card between two topics. */
    private static final double GAP=1.5;

    static boolean framed(int slot){return slot>=HUES.length;}
    static Color color(int slot){return slot<0?BLUE[1]:new Color(HUES[slot%HUES.length]);}
    private static Color toward(Color from,int light,double share){
        return new Color((int)Math.round(from.getRed()+(light-from.getRed())*share),
            (int)Math.round(from.getGreen()+(light-from.getGreen())*share),(int)Math.round(from.getBlue()+(light-from.getBlue())*share));
    }
    private static Color clear(Color color,double alpha){
        return new Color(color.getRed(),color.getGreen(),color.getBlue(),(int)Math.round(alpha*255));
    }
    private static Paint fill(int slot,double top,double bottom){
        Color hue=color(slot);
        return new LinearGradientPaint(0,(float)top,0,(float)bottom,new float[]{0,.5f,1},
            slot<0?BLUE:new Color[]{toward(hue,255,.2),hue,toward(hue,0,.1)});
    }
    /** The outline of a bar. One that stands on the ground is only round at its top. */
    private static Area outline(Rectangle2D bar,boolean across,double inset){
        double left=bar.getMinX()+inset,top=bar.getMinY()+inset,right=bar.getMaxX()-inset,bottom=bar.getMaxY()-(across?inset:0);
        double r=Math.max(0,Math.min(Math.min(5-inset,(right-left)/2),across?(bottom-top)/2:bottom-top));
        if(across)return new Area(new RoundRectangle2D.Double(left,top,right-left,bottom-top,2*r,2*r));
        var path=new Path2D.Double();
        path.moveTo(left,bottom);path.lineTo(left,top+r);path.quadTo(left,top,left+r,top);
        path.lineTo(right-r,top);path.quadTo(right,top,right,top+r);path.lineTo(right,bottom);path.closePath();
        return new Area(path);
    }
    private static Area cut(Rectangle2D bar,boolean across,Rectangle2D part,double inset){
        var area=outline(bar,across,inset);
        area.intersect(new Area(new Rectangle2D.Double(part.getX()+inset,part.getY()+inset,part.getWidth()-2*inset,part.getHeight()-2*inset)));
        return area;
    }

    /** Draws a bar from the ground up, in the order in which its parts were studied. With the
     * id of one topic every other part steps back. */
    static void bar(Graphics2D g,List<StudyTopics.Piece> pieces,StudyTopics.Palette colors,String only,
                    double left,double top,double width,double height){
        draw(g,pieces,colors,only,new Rectangle2D.Double(left,top,width,height),false);
    }
    /** The same bar from left to right. */
    static void strip(Graphics2D g,List<StudyTopics.Piece> pieces,StudyTopics.Palette colors,
                      double left,double top,double width,double height){
        draw(g,pieces,colors,null,new Rectangle2D.Double(left,top,width,height),true);
    }
    private static void draw(Graphics2D g,List<StudyTopics.Piece> pieces,StudyTopics.Palette colors,String only,Rectangle2D bar,boolean across){
        double all=across?bar.getWidth():bar.getHeight(),used=0;
        var plain=g.getComposite();float light=plain instanceof AlphaComposite c?c.getAlpha():1;
        long whole=pieces.stream().mapToLong(StudyTopics.Piece::net).sum();
        for(int i=0;i<Math.max(1,pieces.size());i++){
            // A total without its intervals stays one blue bar.
            int slot=whole==0?-1:colors.slot(pieces.get(i).topic());
            double length=whole==0?all:all*pieces.get(i).net()/whole;
            double gap=i>0&&length>2*GAP?GAP:0,from=used+gap;
            used+=length;
            // A moment that is thinner than any pixel.
            if(length-gap<.01)continue;
            var part=across?new Rectangle2D.Double(bar.getX()+from,bar.getY(),length-gap,bar.getHeight()):
                new Rectangle2D.Double(bar.getX(),bar.getMaxY()-used,bar.getWidth(),length-gap);
            var area=cut(bar,across,part,0);
            boolean aside=only!=null&&(whole==0||!StudyTopics.id(pieces.get(i).topic()).equals(only));
            g.setComposite(aside?AlphaComposite.SrcOver.derive(light*.2f):plain);
            if(framed(slot)&&Math.min(part.getWidth(),part.getHeight())>5){
                g.setColor(clear(color(slot),.3));g.fill(area);
                area.subtract(cut(bar,across,part,2));
                g.setColor(color(slot));g.fill(area);
            }else{
                // Time without a topic keeps one blue across the whole bar.
                var span=slot<0?bar:part;
                g.setPaint(fill(slot,span.getMinY(),span.getMaxY()));g.fill(area);
            }
        }
        g.setComposite(plain);
    }

    /** The mark beside a name. Names themselves stay in the colour of text. */
    static void dot(Graphics2D original,int slot,double x,double y,double size,Color text){
        var g=(Graphics2D)original.create();Cards.quality(g);
        g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL,RenderingHints.VALUE_STROKE_PURE);
        double line=framed(slot)?size*.3:.75;
        var edge=new Ellipse2D.Double(x+line/2,y+line/2,size-line,size-line);
        g.setColor(color(slot));
        if(!framed(slot)){g.fill(new Ellipse2D.Double(x,y,size,size));g.setColor(clear(text,.3));}
        g.setStroke(new BasicStroke((float)line));g.draw(edge);g.dispose();
    }
    record Dot(int slot,int size) implements Icon {
        Dot(int slot){this(slot,8);}
        public int getIconWidth(){return size;}
        public int getIconHeight(){return size;}
        public void paintIcon(Component c,Graphics g,int x,int y){dot((Graphics2D)g,slot,x,y,size,c.getForeground());}
    }
}
