package orbit;

import java.awt.*;
import java.awt.event.HierarchyEvent;
import java.util.HashMap;
import java.util.Map;
import javax.swing.*;

/** What moves on a painted card. The painter says where everything belongs and gets back where it stands right now,
 * so a second change half way simply goes on from there. One timer for each card, and only while something moves. */
final class CardMotion {
    private static final String KEY="orbit.card.motion";
    /** Two turns and a half a second, and a little past the goal. */
    private static final double TURN=2*Math.PI/.4,CALM=.88;
    private static final long TRAVEL=520_000_000L;
    private final JComponent owner;
    private final Map<String,Track> tracks=new HashMap<>();
    private final Map<String,RollingDigits> numbers=new HashMap<>();
    private Timer timer;
    private long now,arrived;
    private boolean closed,here;

    /** A value on its way. A mark travels like on a spring, a colour or a light follows the curve of the cards. */
    static final class Track{
        private double goal,away,speed;
        private long since;
        private final boolean spring;
        private boolean fresh=true;
        Track(boolean spring){this.spring=spring;}
        private double seconds(long now){return Math.max(0,now-since)/1e9;}
        boolean moving(long now){return now-since<(spring?TRAVEL:CardLook.CHANGE)&&(away!=0||speed!=0);}
        double at(long now){
            if(!moving(now))return goal;
            if(!spring)return goal+away*(1-CardLook.ease((now-since)/(double)CardLook.CHANGE));
            double t=seconds(now),round=TURN*Math.sqrt(1-CALM*CALM),b=(speed+CALM*TURN*away)/round;
            return goal+Math.exp(-CALM*TURN*t)*(away*Math.cos(round*t)+b*Math.sin(round*t));
        }
        private double speed(long now){
            if(!spring||!moving(now))return 0;
            double t=seconds(now),round=TURN*Math.sqrt(1-CALM*CALM),b=(speed+CALM*TURN*away)/round,sin=Math.sin(round*t),cos=Math.cos(round*t);
            return Math.exp(-CALM*TURN*t)*((b*round-CALM*TURN*away)*cos-(away*round+CALM*TURN*b)*sin);
        }
        /** Goes to a new goal from the place and with the speed of this moment. */
        void to(double next,long now,boolean moves){
            if(next==goal&&!fresh)return;
            if(fresh||!moves||!Double.isFinite(next)||!Double.isFinite(goal)){fresh=false;goal=next;away=speed=0;since=now;return;}
            double place=at(now),pace=speed(now);goal=next;away=place-next;speed=pace;since=now;
        }
    }

    static CardMotion of(JComponent owner){
        return owner.getClientProperty(KEY) instanceof CardMotion motion?motion:new CardMotion(owner);
    }
    private CardMotion(JComponent owner){
        this.owner=owner;owner.putClientProperty(KEY,this);
        owner.addHierarchyListener(e->{
            if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0&&!owner.isShowing())rest();
        });
    }
    static void dispose(Component root){
        if(root instanceof JComponent c&&c.getClientProperty(KEY) instanceof CardMotion m){m.closed=true;m.rest();}
        if(root instanceof Container box)for(var child:box.getComponents())dispose(child);
    }
    private boolean allowed(){return !closed&&owner.isShowing()&&!Ink.reduced&&!TimeCards.locked();}
    /** What was on its way stands at its goal, and what changes before the card is seen again is not shown as a motion. */
    private void rest(){
        if(timer!=null)timer.stop();
        for(var track:tracks.values()){track.away=track.speed=0;track.fresh=true;}
        numbers.clear();if(here)arrived=0;
    }
    /** Begins a picture. The card arrives once, with the first picture on the desk that has something to show. */
    CardMotion frame(boolean ready){
        now=System.nanoTime();
        if(ready&&!here&&!closed&&owner.isShowing()){here=true;arrived=allowed()?now:0;wake();}
        return this;
    }
    private void wake(){
        if(!allowed())return;
        if(timer==null){timer=new Timer(16,e->tick());timer.setCoalesce(true);}
        if(!timer.isRunning())timer.start();
    }
    private void tick(){
        long at=System.nanoTime();
        boolean moving=allowed()&&(at-arrived<CardLook.ARRIVE+CardLook.WAVE||tracks.values().stream().anyMatch(t->t.moving(at))||numbers.values().stream().anyMatch(n->n.running(at)));
        // The last picture shows everything at rest.
        if(!moving)timer.stop();
        if(!closed&&owner.isShowing())owner.repaint();
    }
    boolean running(){return timer!=null&&timer.isRunning();}
    /** How far one part of the card has arrived, from 0 to 1. The first part leads, the others follow as a wave. */
    double arrive(int part,int of){
        if(arrived==0||!allowed())return 1;
        return CardLook.ease((now-arrived-CardLook.wave(part,of))/(double)CardLook.ARRIVE);
    }
    /** Something that appears: from nothing to its light, and from 96 to 100 percent of its size. */
    void appear(Graphics2D g,double share,double x,double y){
        if(share>=1)return;
        g.setComposite(AlphaComposite.SrcOver.derive((float)Math.max(0,share)));
        double size=.96+.04*share;g.translate(x,y);g.scale(size,size);g.translate(-x,-y);
    }
    /** Where a mark, a bar or a needle stands on its way to its goal. */
    double travel(String name,double goal){return track(name,goal,true);}
    /** The same for a light or a share of a colour, without any swing. */
    double fade(String name,double goal){return track(name,goal,false);}
    private double track(String name,double goal,boolean spring){
        var track=tracks.computeIfAbsent(name,n->new Track(spring));track.to(goal,now,allowed());
        if(track.moving(now))wake();
        return track.at(now);
    }
    Color tint(String name,Color goal){
        return new Color(channel(name+".r",goal.getRed()),channel(name+".g",goal.getGreen()),channel(name+".b",goal.getBlue()));
    }
    private int channel(String name,int goal){return (int)Math.max(0,Math.min(255,Math.round(fade(name,goal))));}
    /** A number in one of the roles that rolls to its new value. Returns its width. */
    double number(Graphics2D g,String name,CardLook.Role role,Color color,String text,double x,double baseline){
        var digits=numbers.computeIfAbsent(name,n->new RollingDigits());
        if(digits.set(g,role.font,text,now,allowed()))wake();
        digits.paint(g,color,x,baseline,now);return digits.width();
    }
    /** The same with its unit, smaller and quiet on the same line. In Turkish the sign for percent comes first. */
    double number(Graphics2D g,String name,CardLook.Role role,Color color,String text,String unit,double x,double baseline){
        Font small=CardStyle.font(Font.BOLD,role==CardLook.Role.HERO?17:14);double gap=role==CardLook.Role.HERO?3:4;
        double wide=small.getStringBounds(unit,g.getFontRenderContext()).getWidth();boolean first=unit.equals("%")&&Ui.percent(1).startsWith("%");
        double at=first?x+wide+gap-1:x,number=number(g,name,role,color,text,at,baseline);
        // The unit keeps its distance while the number gets longer.
        double end=travel(name+".unit",number);
        g.setFont(small);g.setColor(CardLook.QUIET);g.drawString(unit,(float)(first?x:at+end+gap),(float)baseline);return number+wide+gap;
    }
}
