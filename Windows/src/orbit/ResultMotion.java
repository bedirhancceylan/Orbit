package orbit;

import java.awt.*;
import java.awt.event.HierarchyEvent;
import javax.swing.*;

/** A bounded interpolation on the EDT. The result itself is committed before
 * painting. No sampling, retained content, model writes, or background loop. */
final class ResultMotion {
    static final long DURATION=192_000_000L;
    private final JComponent target;
    private Timer clock;
    private long since;
    private boolean closed;
    static final String KEY="orbit.result.motion";

    static ResultMotion of(JComponent target){
        if(target.getClientProperty(KEY) instanceof ResultMotion motion)return motion;
        return new ResultMotion(target);
    }
    private ResultMotion(JComponent target){
        this.target=target;target.putClientProperty(KEY,this);
        target.addHierarchyListener(e->{
            if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0&&!target.isShowing())stop();
        });
    }
    static void dispose(Component root){
        if(root instanceof JComponent c&&c.getClientProperty(KEY) instanceof ResultMotion m){
            m.closed=true;m.stop();
        }
        if(root instanceof Container parent)for(var child:parent.getComponents())dispose(child);
    }
    static double ease(long elapsed){
        double u=Math.max(0,Math.min(1,elapsed/(double)DURATION));
        return u*u*(3-2*u);
    }
    static double between(double old,double next,double t){
        if(old<0||next<0||t>=1||!Double.isFinite(old))return next;
        return old+(next-old)*t;
    }
    private boolean allowed(){return !closed&&target.isShowing()&&!Ink.reduced&&!TimeCards.locked();}
    void start(){
        if(!allowed()){stop();return;}
        since=System.nanoTime();
        if(clock==null){clock=new Timer(16,e->tick());clock.setCoalesce(true);}
        if(!clock.isRunning())clock.start();
        target.repaint();
    }
    boolean running(){return clock!=null&&clock.isRunning();}
    void stop(){if(clock!=null)clock.stop();}
    double fraction(){return running()&&allowed()?ease(System.nanoTime()-since):1;}
    double rest(){return 1-fraction();}
    private void tick(){
        if(fraction()>=1)stop();
        if(!closed&&target.isShowing())target.repaint();
    }

    /** Only the newly displayed value settles, never the label's surrounding layout. */
    static final class Value extends CardStyle.Words {
        private final ResultMotion motion=of(this);
        private int begin,end;
        Value(){
            addPropertyChangeListener("text",e->{
                String old=e.getOldValue() instanceof String s?s:"";
                String next=e.getNewValue() instanceof String s?s:"";
                int prefix=0,suffix=0,n=Math.min(old.length(),next.length());
                while(prefix<n&&old.charAt(prefix)==next.charAt(prefix))prefix++;
                while(suffix<n-prefix&&old.charAt(old.length()-1-suffix)==next.charAt(next.length()-1-suffix))suffix++;
                begin=prefix;end=next.length()-suffix;
                motion.start();
            });
        }
        @Override protected void paintComponent(Graphics original){
            double rest=motion.rest();
            if(rest==0){super.paintComponent(original);return;}
            var g=(Graphics2D)original.create();Cards.quality(g);
            var value=getText();var metrics=g.getFontMetrics(getFont());
            if(value!=null&&end<=value.length()&&begin<end&&getIcon()==null&&metrics.stringWidth(value)<=getWidth()){
                int space=getWidth()-metrics.stringWidth(value);
                int x=switch(getHorizontalAlignment()){case CENTER->space/2;case RIGHT,TRAILING->space;default->0;};
                int left=x+metrics.stringWidth(value.substring(0,begin));
                int width=metrics.stringWidth(value.substring(begin,end));
                var stable=(Graphics2D)g.create();
                var fixed=new java.awt.geom.Area(new Rectangle(0,0,getWidth(),getHeight()));
                fixed.subtract(new java.awt.geom.Area(new Rectangle(left,0,width,getHeight())));
                stable.clip(fixed);super.paintComponent(stable);stable.dispose();
                g.clipRect(left,0,width,getHeight());
            }
            g.translate(0,Math.min(2,getHeight()*.07)*rest);
            g.setComposite(AlphaComposite.SrcOver.derive((float)(1-.12*rest)));
            super.paintComponent(g);g.dispose();
        }
    }
}
