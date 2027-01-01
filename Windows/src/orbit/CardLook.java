package orbit;

import java.awt.*;
import java.awt.font.TextAttribute;
import java.awt.geom.*;
import java.util.Map;

/** The look and the pace that all cards share, the same as on the Mac. A card that needs another value has a reason
 * of its own and says it there. */
final class CardLook {
    private CardLook(){}
    /** From the edge of a card to everything on it, on all four sides. */
    static final int INSET=20;
    /** What is left between the insets of a card. */
    static final int ROOM=WidgetSize.WIDTH-2*INSET;
    /** Steps between the parts of a card. Inside a group the smaller ones, between two groups the larger ones. */
    static final int[] STEPS={4,8,12,16,20,24};

    /** One neutral ramp, three roles of text, one accent. Amber and red only mean something: too hot, late, failed. */
    static final Color GROUND=new Color(0x0c0d0f),RAISED=new Color(0x1a1b1e),ACTIVE=new Color(0x2c2e32),TRACK=new Color(0x1f2124),
        TEXT=new Color(0xedeef0),QUIET=new Color(0xa3a6ad),FAINT=new Color(0x858991),
        ACCENT=new Color(0x7df1d5),ON_ACCENT=new Color(0x0c0d0f),CAUTION=new Color(0xffb36b),CRITICAL=new Color(0xff7a66);
    /** Data that is neither good nor bad, and a line that only leads to its last value. */
    static final Color DATA=new Color(0xc9ccd2),TRACE=new Color(0x8f939b);

    /** The five roles of text. Size makes the order, weight does not. */
    enum Role{
        /** The one number of a card. */
        HERO(44,true,-.02,TEXT),
        /** A number beside another one. */
        FIGURE(28,true,-.014,TEXT),
        TITLE(15,true,0,TEXT),LABEL(13,true,0,QUIET),NOTE(12,false,0,FAINT);
        final int size;
        final Color color;
        final Font font;
        Role(int size,boolean strong,double tracking,Color color){
            this.size=size;this.color=color;
            var plain=CardStyle.font(strong?Font.BOLD:Font.PLAIN,size);
            font=tracking==0?plain:plain.deriveFont(Map.of(TextAttribute.TRACKING,(float)tracking));
        }
    }
    /** Writes in one of the roles and returns the width. */
    static double text(Graphics2D g,Role role,String words,double x,double baseline){return text(g,role,role.color,words,x,baseline);}
    static double text(Graphics2D g,Role role,Color color,String words,double x,double baseline){
        g.setFont(role.font);g.setColor(color);g.drawString(words,(float)x,(float)baseline);return width(g,role,words);
    }
    /** The same with its end at a place, as at the right edge of a card. */
    static double right(Graphics2D g,Role role,Color color,String words,double end,double baseline){
        return text(g,role,color,words,end-width(g,role,words),baseline);
    }
    static double width(Graphics2D g,Role role,String words){return g.getFontMetrics(role.font).getStringBounds(words,g).getWidth();}
    /** A track with the part of it that is reached. Both ends are as round as the track is high. */
    static void bar(Graphics2D g,double x,double y,double width,double high,double share,Color tint){
        g.setColor(TRACK);g.fill(new RoundRectangle2D.Double(x,y,width,high,high,high));
        if(!(share>0))return;
        var whole=new RoundRectangle2D.Double(x,y,Math.max(high,width*Math.min(1,share)),high,high,high);
        g.setColor(tint);g.fill(whole);
    }
    /** The mark of Orbit: a thin line that says "now" or "here" in every chart, with the value as a dot on it. */
    static void now(Graphics2D g,double x,double top,double bottom,double value,Color tint){
        g.setColor(alpha(TEXT,.35));g.fill(new Rectangle2D.Double(x-.5,top,1,bottom-top));
        if(Double.isNaN(value))return;
        g.setColor(tint);g.fill(new Ellipse2D.Double(x-4,value-4,8,8));
    }
    static Color alpha(Color color,double share){return new Color(color.getRed(),color.getGreen(),color.getBlue(),(int)Math.round(255*Math.max(0,Math.min(1,share))));}
    static Color mix(Color from,Color to,double share){
        double t=Math.max(0,Math.min(1,share));
        return new Color((int)Math.round(from.getRed()+(to.getRed()-from.getRed())*t),(int)Math.round(from.getGreen()+(to.getGreen()-from.getGreen())*t),
            (int)Math.round(from.getBlue()+(to.getBlue()-from.getBlue())*t),(int)Math.round(from.getAlpha()+(to.getAlpha()-from.getAlpha())*t));
    }

    /** Three lengths and one family of curves, in nanoseconds. A press answers at once, a value changes, something arrives. */
    static final long PRESS=140_000_000L,CHANGE=220_000_000L,ARRIVE=280_000_000L;
    /** The wait of the last part of a group that arrives together. */
    static final long WAVE=160_000_000L;
    private static final double[] CURVE=new double[257];
    static{
        // The curve of Bézier (0.23, 1) (0.32, 1), read at even steps of time.
        double u=0;
        for(int i=0;i<CURVE.length;i++){
            double x=i/(CURVE.length-1.);
            while(u<1&&3*(1-u)*(1-u)*u*.23+3*(1-u)*u*u*.32+u*u*u<x)u+=1/16384.;
            CURVE[i]=1-Math.pow(1-u,3);
        }
        CURVE[0]=0;CURVE[CURVE.length-1]=1;
    }
    /** For everything that appears, leaves or changes its value: fast at first, then calm. */
    static double ease(double share){
        double at=Math.max(0,Math.min(1,share))*(CURVE.length-1);int i=(int)at;
        return i>=CURVE.length-1?1:CURVE[i]+(CURVE[i+1]-CURVE[i])*(at-i);
    }
    /** When one part of a group begins. The gaps shrink, so the group comes as a wave and not like a clock. */
    static long wave(int index,int count){
        if(count<2)return 0;
        double place=Math.max(0,Math.min(index,count-1))/(count-1.);
        return Math.round(WAVE*(1-(1-place)*(1-place)));
    }
}
