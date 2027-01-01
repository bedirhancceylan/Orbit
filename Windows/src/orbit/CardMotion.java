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
    private static final double TURN=2*Math.PI/.4,CALM=.88,ROUND=TURN*Math.sqrt(1-CALM*CALM);
    /** The pause between two pictures. A change lasts eleven of them. */
    private static final int PICTURE=20;
    /** The time of every motion. Replaced only by a test that looks at one moment. */
    static java.util.function.LongSupplier nanos=System::nanoTime;
    private final JComponent owner;
    private final Map<String,Track> tracks=new HashMap<>();
    private final Map<String,RollingDigits> numbers=new HashMap<>();
    private final Map<String,Long> moments=new HashMap<>();
    private Timer timer;
    private long now,arrived,turned;
    private int way;
    private boolean closed,here;

    /** A value on its way. A mark travels like on a spring, a colour or a light follows the curve of the cards. */
    static final class Track{
        private double goal,away,speed;
        private long since;
        private final boolean spring;
        /** What nobody sees. A way that is shorter is none, and a long one ends where the rest of it is shorter. */
        private final double least;
        private boolean fresh=true;
        Track(boolean spring,double least){this.spring=spring;this.least=least;}
        private double seconds(long now){return Math.max(0,now-since)/1e9;}
        private double swing(){return (speed+CALM*TURN*away)/ROUND;}
        boolean moving(long now){
            if(!spring)return now-since<CardLook.CHANGE&&Math.abs(away)>least;
            return Math.hypot(away,swing())*Math.exp(-CALM*TURN*seconds(now))>least;
        }
        double at(long now){
            if(!moving(now))return goal;
            if(!spring)return goal+away*(1-CardLook.ease((now-since)/(double)CardLook.CHANGE));
            double t=seconds(now);return goal+Math.exp(-CALM*TURN*t)*(away*Math.cos(ROUND*t)+swing()*Math.sin(ROUND*t));
        }
        private double speed(long now){
            if(!spring||!moving(now))return 0;
            double t=seconds(now),b=swing();
            return Math.exp(-CALM*TURN*t)*((b*ROUND-CALM*TURN*away)*Math.cos(ROUND*t)-(away*ROUND+CALM*TURN*b)*Math.sin(ROUND*t));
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
        numbers.clear();moments.replaceAll((name,since)->since==OFF?OFF:0L);turned=0;if(here)arrived=0;
    }
    /** Begins a picture. The card arrives once, with the first picture on the desk that has something to show. */
    CardMotion frame(boolean ready){
        now=nanos.getAsLong();
        if(ready&&!here&&!closed&&owner.isShowing()){here=true;arrived=allowed()?now:0;wake();}
        return this;
    }
    private void wake(){
        if(!allowed())return;
        if(timer==null){timer=new Timer(PICTURE,e->tick());timer.setCoalesce(true);}
        if(!timer.isRunning())timer.start();
    }
    private void tick(){
        long at=nanos.getAsLong();
        boolean moving=allowed()&&(at-arrived<CardLook.ARRIVE+CardLook.WAVE||at-turned<CardLook.CHANGE||moments.values().stream().anyMatch(since->since!=OFF&&at-since<MOMENT)||tracks.values().stream().anyMatch(t->t.moving(at))||numbers.values().stream().anyMatch(n->n.running(at)));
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
    /** Other content takes the place, from the right for the next one and from the left for the one before. */
    void turn(int direction){if(!allowed())return;turned=nanos.getAsLong();way=direction;wake();}
    /** Draws what takes the place a little beside it, and returns how far it has come. */
    double turn(Graphics2D g){
        if(turned==0||!allowed()||now-turned>=CardLook.CHANGE)return 1;
        double share=CardLook.ease((now-turned)/(double)CardLook.CHANGE);
        g.translate(way*12*(1-share),0);g.setComposite(AlphaComposite.SrcOver.derive((float)share));return share;
    }
    private static final long MOMENT=600_000_000L,OFF=-1;
    /** Something that happens rarely, like a store that is nearly full. Goes from 0 to 1 once when it comes true while
     * the card is seen, and is 1 at every other time. */
    double moment(String name,boolean on){
        Long since=moments.get(name);
        if(since==null||since==OFF&&on||since!=OFF&&!on){
            moments.put(name,!on?OFF:since==null||!allowed()?0L:now);if(since!=null&&on)wake();since=moments.get(name);
        }
        return since==OFF||since==0||!allowed()?1:Math.min(1,(now-since)/(double)MOMENT);
    }
    /** The same for what has no state to compare, like the next song. */
    void happens(String name){moments.put(name,allowed()?nanos.getAsLong():0L);wake();}
    double happened(String name){
        Long since=moments.get(name);return since==null||since<=0||!allowed()?1:Math.max(0,Math.min(1,(now-since)/(double)MOMENT));
    }
    /** A light that runs once over a row of parts while a moment lasts. */
    static double glow(double moment,int part,int of){
        double away=moment*1.5-.25-(of<2?0:part/(of-1.));return moment>=1?0:Math.max(0,1-Math.abs(away)*5);
    }
    /** Something that appears: from nothing to its light, and from 96 to 100 percent of its size. */
    void appear(Graphics2D g,double share,double x,double y){
        if(share>=1)return;
        g.setComposite(AlphaComposite.SrcOver.derive((float)Math.max(0,share)));
        double size=.96+.04*share;g.translate(x,y);g.scale(size,size);g.translate(-x,-y);
    }
    /** Where a mark, a bar or a needle stands on its way to its goal, in points. */
    double travel(String name,double goal){return track(name,goal,true,.25);}
    /** The same for a share of a bar that is about as long as the card. */
    double share(String name,double goal){return track(name,goal,true,.001);}
    /** The same for a light or a part of a colour, without any swing. */
    double fade(String name,double goal){return track(name,goal,false,.002);}
    private double track(String name,double goal,boolean spring,double least){
        var track=tracks.computeIfAbsent(name,n->new Track(spring,least));track.to(goal,now,allowed());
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
