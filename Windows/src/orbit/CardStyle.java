package orbit;

import java.awt.*;
import java.text.BreakIterator;
import java.util.Locale;
import javax.swing.*;
import javax.swing.plaf.basic.BasicScrollBarUI;

/** Shared vector controls, unscaled logical fonts and durable surface colors. */
final class CardStyle {
    static final Color FG=new Color(0xf7f9fc),SUB=new Color(0xbbc2cf),MINT=new Color(0x91f5d2),
        ON=new Color(0x0d211c),BLUE=new Color(0x87b9ff),VIOLET=new Color(0xc0a8ff),
        CYAN=new Color(0x65e7e1),GOLD=new Color(0xffbe70),ROSE=new Color(0xff98a0),
        FIELD=new Color(0x222936),TRACK=new Color(0x333b4b),EDGE=new Color(255,255,255,26);
    private static final String FACE=System.getProperty("os.name","").startsWith("Windows")?"Segoe UI":Font.DIALOG;
    static Font font(int weight,int size){return new Font(FACE,weight,size);}
    static String fit(FontMetrics metrics,String original,int width){
        if(metrics.stringWidth(original)<=width)return original;
        int rest=width-metrics.stringWidth("…");
        if(rest<0)return "";
        BreakIterator iter=BreakIterator.getCharacterInstance(Locale.ROOT);
        iter.setText(original);
        int good=0;
        for(int next=iter.next();next!=BreakIterator.DONE;next=iter.next()){
            if(metrics.stringWidth(original.substring(0,next))>rest)break;
            good=next;
        }
        return original.substring(0,good)+"…";
    }
    static void accent(AbstractButton b,Color color){
        b.setBackground(color);b.setForeground(color.equals(FIELD)?FG:ON);
    }
    static void scrollbar(JScrollPane pane){
        JScrollBar bar=pane.getVerticalScrollBar();
        bar.setOpaque(false);
        bar.setUI(new BasicScrollBarUI(){
            private JButton spacer(){JButton b=new JButton();b.setPreferredSize(new Dimension());return b;}
            @Override protected JButton createDecreaseButton(int direction){return spacer();}
            @Override protected JButton createIncreaseButton(int direction){return spacer();}
            @Override protected void paintTrack(Graphics g,JComponent c,Rectangle r){}
            @Override protected void paintThumb(Graphics source,JComponent c,Rectangle r){
                if(r.isEmpty()||!bar.isEnabled())return;
                Graphics2D g=(Graphics2D)source.create();Cards.quality(g);
                g.setColor(isThumbRollover()?SUB:new Color(105,115,130,180));
                g.fillRoundRect(r.x+3,r.y,Math.max(2,r.width-4),r.height,7,7);g.dispose();
            }
        });
    }
    /** Runs only while a visible button is transitioning. Preview and idle buttons have no timer. */
    static class Button extends JButton{
        private Timer transition;
        private long since;
        private float value,start,target;
        Button(String title){
            super(title);Ui.bind(this,title);setUI(new javax.swing.plaf.basic.BasicButtonUI());
            setOpaque(false);setFocusPainted(false);setContentAreaFilled(false);setBorderPainted(false);
            setRolloverEnabled(true);setForeground(FG);setBackground(FIELD);
            setFont(font(Font.BOLD,13));setBorder(BorderFactory.createEmptyBorder(5,9,5,9));
            setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
            getModel().addChangeListener(e->{
                float next=getModel().isPressed()?1f:getModel().isRollover()?.52f:0;
                if(target==next)return;
                target=next;
                if(Ink.reduced||!isShowing()){value=target;repaint();return;}
                since=System.nanoTime();start=value;
                if(transition==null)transition=new Timer(16,event->step());
                transition.restart();
            });
        }
        private void step(){
            float p=(System.nanoTime()-since)/(target==1?90_000_000f:130_000_000f);
            if(!isShowing()||Ink.reduced||p>=1){transition.stop();value=target;}
            else value=target+(start-target)*(1-p)*(1-p);
            repaint();
        }
        @Override public void removeNotify(){if(transition!=null)transition.stop();super.removeNotify();}
        @Override protected void paintComponent(Graphics source){
            var g=(Graphics2D)source.create();Cards.quality(g);
            int w=getWidth(),h=getHeight();
            if(!isEnabled())g.setComposite(AlphaComposite.SrcOver.derive(.58f));
            g.setColor(getBackground());g.fillRoundRect(0,0,w,h,18,18);
            if(value>0){g.setColor(new Color(255,255,255,Math.round(value*45)));g.fillRoundRect(0,0,w,h,18,18);}
            if(isFocusOwner()){
                g.setColor(getForeground().equals(ON)?ON:CYAN);g.setStroke(new BasicStroke(2));
                g.drawRoundRect(1,1,w-2,h-2,17,17);
            }
            super.paintComponent(g);g.dispose();
        }
    }
}
