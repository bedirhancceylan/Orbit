package orbit;

import java.awt.*;
import java.awt.font.FontRenderContext;
import java.util.*;

/** A number that changes digit by digit. Every digit is a small wheel. They turn forward while the number grows and
 * back while it falls, and a wheel that is still turning goes on from where it stands. Nothing here knows the time by itself. */
final class RollingDigits {
    /** One wheel, or one sign between them. The place is counted from the end, so 98.7 and 101.2 agree about their tenths. */
    private static final class Wheel{
        final int sign;
        double turn,goal,x,to,seen,shown;
        Wheel(int sign){this.sign=sign;}
        boolean digit(){return sign<0;}
    }
    private final Map<String,Wheel> wheels=new LinkedHashMap<>();
    private String text;
    private Font font;
    private long since;
    private double width;

    /** The room that every digit gets. In some fonts the 1 is narrow and the whole number would move with it. */
    private static double room(Font font,FontRenderContext context,char c){
        if(!Character.isDigit(c))return font.getStringBounds(String.valueOf(c),context).getWidth();
        double most=0;for(char d='0';d<='9';d++)most=Math.max(most,font.getStringBounds(String.valueOf(d),context).getWidth());
        return most;
    }
    private static double lead(Font font,FontRenderContext context,char c){
        if(!Character.isDigit(c))return 0;
        String one=String.valueOf(c);return (room(font,context,c)-font.getStringBounds(one,context).getWidth())/2+font.createGlyphVector(context,one).getVisualBounds().getX();
    }
    static double width(Graphics2D g,Font font,String text){
        double all=text.isEmpty()?0:-lead(font,g.getFontRenderContext(),text.charAt(0));for(char c:text.toCharArray())all+=room(font,g.getFontRenderContext(),c);return all;
    }
    /** Only good enough to say which of two numbers is the larger one. */
    private static double number(String text){
        if(text==null)return 0;
        double value=0,unit=1;boolean after=false;
        for(int i=0;i<text.length();i++){
            char c=text.charAt(i);
            if(Character.isDigit(c)){if(after)value+=(c-'0')*(unit/=10);else value=value*10+c-'0';}
            else if((c=='.'||c==',')&&text.length()-i<=3)after=true;
        }
        return text.startsWith("-")||text.startsWith("−")?-value:value;
    }
    /** From 0 to 1 over the length of a change. */
    private double share(long now){return CardLook.ease((now-since)/(double)CardLook.CHANGE);}
    private static double between(double from,double to,double share){return from+(to-from)*share;}
    boolean running(long now){return text!=null&&now-since<CardLook.CHANGE;}
    double width(){return width;}
    /** Returns whether the number has to move. Without motion it stands at its new place at once. */
    boolean set(Graphics2D g,Font font,String next,long now,boolean moves){
        if(next.equals(text)&&font.equals(this.font))return running(now);
        boolean first=text==null||!font.equals(this.font);double share=share(now);
        for(var wheel:wheels.values()){
            wheel.turn=between(wheel.turn,wheel.goal,share);wheel.x=between(wheel.x,wheel.to,share);wheel.seen=between(wheel.seen,wheel.shown,share);
            wheel.goal=wheel.turn;wheel.shown=0;
        }
        double grows=number(next)-number(text);
        text=next;this.font=font;since=moves&&!first?now:now-CardLook.CHANGE;
        if(first)wheels.clear();
        int n=next.length();var context=g.getFontRenderContext();
        // The ink of the first digit begins at the edge, whichever digit it is. A 1 would stand a little inside.
        double x=-lead(font,context,next.charAt(0));
        for(int i=0;i<n;i++){
            char c=next.charAt(i);boolean digit=Character.isDigit(c);int place=n-i;
            var wheel=wheels.get(digit?"d"+place:c+""+place);
            if(wheel==null){
                wheel=new Wheel(digit?-1:c);wheel.x=x;wheels.put(digit?"d"+place:c+""+place,wheel);
                if(digit)wheel.turn=wheel.goal=c-'0';
            }
            if(digit){
                double turn=((c-'0'-wheel.turn)%10+10)%10;
                // A wheel that is nearly there does not go around for the rest.
                if(grows<0&&turn>1e-6||turn>9.5)turn-=10;
                wheel.goal=wheel.turn+turn;
            }
            wheel.to=x;wheel.shown=1;x+=room(font,context,c);
        }
        width=x;if(!running(now))rest();
        return running(now);
    }
    private void rest(){
        for(var all=wheels.values().iterator();all.hasNext();){
            var wheel=all.next();if(wheel.shown==0){all.remove();continue;}
            wheel.turn=wheel.goal=((wheel.goal%10)+10)%10;wheel.x=wheel.to;wheel.seen=1;
        }
    }
    /** What the wheels show, from the first one on: the digit with the part of its turn, for a test. */
    double[] turns(long now){
        double share=share(now);return wheels.values().stream().filter(w->w.digit()&&w.shown>0).mapToDouble(w->between(w.turn,w.goal,share)).toArray();
    }
    void paint(Graphics2D target,Color color,double x,double baseline,long now){
        if(text==null)return;
        boolean moving=running(now);if(!moving)rest();
        var g=(Graphics2D)target.create();g.setFont(font);g.setColor(color);
        // The wheels are seen through a window as high as the digits, so they never touch the words above.
        double share=share(now),high=font.getSize2D()*.8;if(moving)g.clip(new java.awt.geom.Rectangle2D.Double(x-2,baseline-high,width+font.getSize2D()+4,high*1.2));
        var context=g.getFontRenderContext();
        for(var wheel:wheels.values()){
            double at=x+between(wheel.x,wheel.to,share),seen=between(wheel.seen,wheel.shown,share);
            if(!wheel.digit()){letter(g,(char)wheel.sign,at,baseline,seen,context);continue;}
            double turn=between(wheel.turn,wheel.goal,share),part=turn-Math.floor(turn);int digit=(int)((Math.floor(turn)%10+10)%10);
            letter(g,(char)('0'+digit),at,baseline-part*high,seen*(1-part),context);
            if(part>.001)letter(g,(char)('0'+(digit+1)%10),at,baseline+(1-part)*high,seen*part,context);
        }
        g.dispose();
    }
    private void letter(Graphics2D g,char c,double x,double baseline,double seen,FontRenderContext context){
        if(seen<=.01)return;
        var before=g.getComposite();if(seen<1)g.setComposite(AlphaComposite.SrcOver.derive((float)Math.min(1,seen)));
        double own=font.getStringBounds(String.valueOf(c),context).getWidth();
        g.drawString(String.valueOf(c),(float)(x+(room(font,context,c)-own)/2),(float)baseline);g.setComposite(before);
    }
}
