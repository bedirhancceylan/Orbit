package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.text.BreakIterator;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import javax.swing.*;
import javax.swing.plaf.basic.BasicScrollBarUI;
import javax.swing.text.StyleContext;

/** Shared vector controls, unscaled fonts and durable surface colors. */
final class CardStyle {
    static final Color FG=new Color(0xf7f9fc),SUB=new Color(0xbbc2cf),MINT=new Color(0x91f5d2),
        ON=new Color(0x0d211c),BLUE=new Color(0x87b9ff),VIOLET=new Color(0xc0a8ff),
        CYAN=new Color(0x65e7e1),GOLD=new Color(0xffbe70),ROSE=new Color(0xff98a0),
        FIELD=new Color(0x1c222c),TRACK=new Color(0x333b4b),EDGE=new Color(255,255,255,26);
    private static final boolean WINDOWS=System.getProperty("os.name","").startsWith("Windows");
    private static final Font[] words={face(WINDOWS?"Segoe UI":Font.DIALOG,Font.PLAIN),face(WINDOWS?"Segoe UI":Font.DIALOG,Font.BOLD)};
    private static final Font code=face(WINDOWS?"Consolas":Font.MONOSPACED,Font.PLAIN);
    /** A font from a style context knows where to find the letters it does not have
     * itself. Plain "Segoe UI" draws an empty box for an emoji, for a song from Japan
     * and even for a check mark. */
    private static Font face(String family,int weight){return new StyleContext().getFont(family,weight,14);}
    static Font font(int weight,int size){return words[weight&Font.BOLD].deriveFont((float)size);}
    static Font mono(int size){return code.deriveFont((float)size);}
    private static final Map<Double,Graphics2D> rulers=new ConcurrentHashMap<>();
    /** The widths that Cards.quality paints with. Rounded ones pull the letters of a word
     * apart at 125 or 150 % and move the caret away from its letter. */
    static FontMetrics metrics(Component owner,Font font){
        var screen=owner.getGraphicsConfiguration();
        var ruler=rulers.computeIfAbsent(screen==null?1:screen.getDefaultTransform().getScaleX(),scale->{
            var g=new BufferedImage(1,1,BufferedImage.TYPE_INT_ARGB).createGraphics();
            g.scale(scale,scale);Cards.quality(g);return g;
        });
        synchronized(ruler){return ruler.getFontMetrics(font);}
    }
    static class Words extends JLabel {
        Words(){}
        Words(String text){super(text);}
        @Override public FontMetrics getFontMetrics(Font font){return metrics(this,font);}
        @Override protected void paintComponent(Graphics source){
            var g=(Graphics2D)source.create();Cards.quality(g);super.paintComponent(g);g.dispose();
        }
    }
    static class Field extends JTextField {
        Field(String text){super(text);}
        @Override public FontMetrics getFontMetrics(Font font){return metrics(this,font);}
        @Override protected void paintComponent(Graphics source){
            var g=(Graphics2D)source.create();Cards.quality(g);super.paintComponent(g);g.dispose();
        }
    }
    static class Area extends JTextArea {
        Area(String text){super(text);}
        @Override public FontMetrics getFontMetrics(Font font){return metrics(this,font);}
        @Override protected void paintComponent(Graphics source){
            var g=(Graphics2D)source.create();Cards.quality(g);super.paintComponent(g);g.dispose();
        }
    }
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
    private static final Map<String,Color> WINDOW=Map.of("OptionPane.background",Cards.bg,"Panel.background",Cards.bg,"OptionPane.messageForeground",FG,
        "Button.background",FIELD,"Button.foreground",FG,"Button.select",TRACK,"Button.focus",CYAN);
    /** The look of the system for one window of its own, until tips() is called again. */
    static void plain(){
        for(String key:WINDOW.keySet())UIManager.put(key,null);
        for(String key:new String[]{"Button.border","Button.font"})UIManager.put(key,null);
    }
    /** Words about a control and the few windows that ask a question have the look of the cards.
     * Menus keep the light look of the system, so labels without a color of their own stay dark. */
    static void tips(){
        for(var part:WINDOW.entrySet())UIManager.put(part.getKey(),part.getValue());
        UIManager.put("Button.gradient",null);UIManager.put("Button.border",BorderFactory.createEmptyBorder(8,16,8,16));
        UIManager.put("OptionPane.messageFont",font(Font.PLAIN,14));UIManager.put("OptionPane.buttonFont",font(Font.BOLD,13));UIManager.put("Button.font",font(Font.BOLD,13));
        for(String icon:new String[]{"error","information","warning","question"})UIManager.put("OptionPane."+icon+"Icon",new ImageIcon(OrbitMark.icon(40)));
        UIManager.put("ToolTip.font",font(Font.PLAIN,12));
        UIManager.put("ToolTip.background",new Color(0x1b212b));UIManager.put("ToolTip.foreground",FG);
        UIManager.put("ToolTip.border",BorderFactory.createCompoundBorder(BorderFactory.createLineBorder(new Color(0x495162)),BorderFactory.createEmptyBorder(5,8,5,8)));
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
        /** How far the plate stays away from the upper and the lower edge. The whole height still takes a press. */
        int inset;
        Button(String title){
            super(title);Ui.bind(this,title);setUI(new javax.swing.plaf.basic.BasicButtonUI());
            setOpaque(false);setFocusPainted(false);setContentAreaFilled(false);setBorderPainted(false);
            setRolloverEnabled(true);setForeground(FG);setBackground(FIELD);
            setFont(font(Font.BOLD,13));setBorder(BorderFactory.createEmptyBorder(5,9,5,9));
            setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
            // Enter presses the button that has the keyboard, like the space bar and everywhere in Windows.
            getInputMap().put(KeyStroke.getKeyStroke("ENTER"),"pressed");getInputMap().put(KeyStroke.getKeyStroke("released ENTER"),"released");
            getModel().addChangeListener(e->{
                float next=!isEnabled()?0:getModel().isPressed()?1f:getModel().isRollover()?.52f:0;
                if(target==next)return;
                target=next;
                if(next==1||!isEnabled()||Ink.reduced||TimeCards.locked()||!isShowing()){
                    if(transition!=null)transition.stop();value=target;repaint();return;
                }
                since=System.nanoTime();start=value;
                if(transition==null)transition=new Timer(16,event->step());
                transition.restart();
            });
        }
        @Override public FontMetrics getFontMetrics(Font font){return metrics(this,font);}
        @Override public Dimension getPreferredSize(){
            Dimension d=new Dimension(super.getPreferredSize());
            d.height=Math.max(28,d.height);d.width=Math.max(28,d.width);return d;
        }
        private void step(){
            float p=(System.nanoTime()-since)/165_000_000f;
            if(!isShowing()||Ink.reduced||TimeCards.locked()||p>=1){transition.stop();value=target;}
            else value=target+(start-target)*(1-p)*(1-p);
            repaint();
        }
        @Override public void removeNotify(){if(transition!=null)transition.stop();super.removeNotify();}
        @Override protected void paintComponent(Graphics source){
            var g=(Graphics2D)source.create();Cards.quality(g);
            int w=getWidth(),h=getHeight(),plate=h-2*inset;
            if(!isEnabled())g.setComposite(AlphaComposite.SrcOver.derive(.87f));
            g.setColor(getBackground());g.fillRoundRect(0,inset,w,plate,18,18);
            if(value>0){g.setColor(new Color(255,255,255,Math.round(value*45)));g.fillRoundRect(0,inset,w,plate,18,18);}
            if(isFocusOwner()){
                g.setColor(getForeground().equals(ON)?ON:CYAN);g.setStroke(new BasicStroke(2));
                g.drawRoundRect(1,inset+1,w-2,plate-2,17,17);
            }
            if(Boolean.TRUE.equals(getClientProperty("orbit.reading"))&&getClientProperty(ResultMotion.KEY) instanceof ResultMotion entry&&entry.running())
                g.translate(0,-3*entry.rest());
            if(!isEnabled()&&getIcon()==null&&getText()!=null){
                g.setFont(getFont());g.setColor(SUB);
                FontMetrics m=g.getFontMetrics();
                String label=fit(m,getText(),w-6);
                g.drawString(label,(w-m.stringWidth(label))/2,(h+m.getAscent()-m.getDescent())/2);
            }else super.paintComponent(g);
            g.dispose();
        }
    }
}
