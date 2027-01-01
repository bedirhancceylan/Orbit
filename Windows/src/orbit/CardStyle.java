package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.awt.font.TextAttribute;
import java.text.BreakIterator;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import javax.swing.*;
import javax.swing.plaf.basic.BasicScrollBarUI;
import javax.swing.text.StyleContext;

/** Shared vector controls, unscaled fonts and durable surface colors. */
final class CardStyle {
    /** The names that the cards use for the colors of CardLook. BLUE is data that is neither good nor bad. */
    static final Color FG=CardLook.TEXT,SUB=CardLook.QUIET,MINT=CardLook.ACCENT,ON=CardLook.ON_ACCENT,BLUE=CardLook.DATA,
        CYAN=CardLook.ACCENT,GOLD=CardLook.CAUTION,ROSE=CardLook.CRITICAL,FIELD=CardLook.RAISED,EDGE=new Color(255,255,255,26);
    private static final boolean WINDOWS=System.getProperty("os.name","").startsWith("Windows");
    /** Plain, strong for a number and strong for a title. Nothing on a card is bold: Segoe UI has one weight between
     * plain and bold, other systems two. */
    private static final Font[] words={face(WINDOWS?"Segoe UI":Font.DIALOG,Font.PLAIN),strong(WINDOWS?"Segoe UI Semibold":"Inter Medium"),strong(WINDOWS?"Segoe UI Semibold":"Inter SemiBold")};
    private static Font strong(String family){
        var font=face(family,Font.PLAIN);
        if(!font.getFamily(Locale.ROOT).startsWith("Dialog"))return font;
        return face(WINDOWS?"Segoe UI":Font.SANS_SERIF,Font.PLAIN)
            .deriveFont(Map.of(TextAttribute.WEIGHT,TextAttribute.WEIGHT_SEMIBOLD));
    }
    private static final Font code=face(WINDOWS?"Consolas":Font.MONOSPACED,Font.PLAIN);
    /** A font from a style context knows where to find the letters it does not have
     * itself. Plain "Segoe UI" draws an empty box for an emoji, for a song from Japan
     * and even for a check mark. */
    private static Font face(String family,int weight){return new StyleContext().getFont(family,weight,14);}
    static Font font(int weight,int size){return words[(weight&Font.BOLD)==0?0:size==15||size==16?2:1].deriveFont((float)size);}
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
    private static final java.awt.font.FontRenderContext[] SCALES=java.util.Arrays.stream(new double[]{1,1.25,1.5,2})
        .mapToObj(scale->new java.awt.font.FontRenderContext(java.awt.geom.AffineTransform.getScaleInstance(scale,scale),true,false)).toArray(java.awt.font.FontRenderContext[]::new);
    /** The room that a text needs at every scale of Windows. At 125 percent the same letters can be wider than at 100. */
    private static int room(FontMetrics metrics,String text){
        double widest=metrics.stringWidth(text);
        for(var scale:SCALES)widest=Math.max(widest,metrics.getFont().getStringBounds(text,scale).getWidth());
        return (int)Math.ceil(widest-.01);
    }
    static String fit(FontMetrics metrics,String original,int width){
        if(room(metrics,original)<=width)return original;
        int rest=width-room(metrics,"…");
        if(rest<0)return "";
        BreakIterator iter=BreakIterator.getCharacterInstance(Locale.ROOT);
        iter.setText(original);
        int good=0;
        for(int next=iter.next();next!=BreakIterator.DONE;next=iter.next()){
            if(room(metrics,original.substring(0,next))>rest)break;
            good=next;
        }
        return original.substring(0,good)+"…";
    }
    /** A control of 36 and more is a little rounder than a small one. */
    static int arc(int height){return height>=34?24:18;}
    /** The next step of a surface. A light one becomes lighter, one without a plate gets its first. */
    static Color raised(Color color){
        if(color.getAlpha()==0)return CardLook.RAISED;
        if(color.getAlpha()<255)return new Color(color.getRed(),color.getGreen(),color.getBlue(),Math.min(255,color.getAlpha()*2));
        if(color.getGreen()>120)return CardLook.mix(color,Color.WHITE,.22);
        return color.equals(CardLook.RAISED)?CardLook.ACTIVE:CardLook.mix(color,CardLook.TEXT,.1);
    }
    static void accent(AbstractButton b,Color color){
        b.setBackground(color);b.setForeground(color.equals(FIELD)?FG:ON);
    }
    private static final Map<String,Color> WINDOW=Map.of("OptionPane.background",Cards.bg,"Panel.background",Cards.bg,"OptionPane.messageForeground",FG,
        "Button.background",FIELD,"Button.foreground",FG,"Button.select",CardLook.ACTIVE,"Button.focus",CYAN);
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
        UIManager.put("ToolTip.background",CardLook.RAISED);UIManager.put("ToolTip.foreground",FG);
        UIManager.put("ToolTip.border",BorderFactory.createCompoundBorder(BorderFactory.createLineBorder(CardLook.ACTIVE),BorderFactory.createEmptyBorder(5,8,5,8)));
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
                g.setColor(isThumbRollover()?SUB:CardLook.alpha(CardLook.TRACE,.7));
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
        /** Words on a plate of somebody else. They answer a pointer with their own light and stay without a plate. */
        boolean quiet;
        Button(String title){
            super(title);Ui.bind(this,title);setUI(new javax.swing.plaf.basic.BasicButtonUI());
            setOpaque(false);setFocusPainted(false);setContentAreaFilled(false);setBorderPainted(false);
            setRolloverEnabled(true);setForeground(FG);setBackground(FIELD);
            setFont(font(Font.BOLD,13));setBorder(BorderFactory.createEmptyBorder(5,9,5,9));
            setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
            // Enter presses the button that has the keyboard, like the space bar and everywhere in Windows.
            getInputMap().put(KeyStroke.getKeyStroke("ENTER"),"pressed");getInputMap().put(KeyStroke.getKeyStroke("released ENTER"),"released");
            getModel().addChangeListener(e->{
                float next=!isEnabled()?0:getModel().isPressed()?1f:getModel().isRollover()?.5f:0;
                if(target==next)return;
                boolean keys=target==1&&!getModel().isRollover();target=next;
                // A press answers at once, and what the keyboard does is not animated.
                if(next==1||keys||!isEnabled()||Ink.reduced||TimeCards.locked()||!isShowing()){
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
            double p=(System.nanoTime()-since)/(double)CardLook.PRESS;
            if(!isShowing()||Ink.reduced||TimeCards.locked()||p>=1){transition.stop();value=target;}
            else value=(float)(target+(start-target)*(1-CardLook.ease(p)));
            repaint();
        }
        @Override public void removeNotify(){if(transition!=null)transition.stop();super.removeNotify();}
        @Override protected void paintComponent(Graphics source){
            var g=(Graphics2D)source.create();Cards.quality(g);
            int w=getWidth(),h=getHeight(),plate=h-2*inset;
            if(!isEnabled())g.setComposite(AlphaComposite.SrcOver.derive(.87f));
            // Under the pointer the surface rises by one step, under a press the button gives way a little.
            double down=1-.03*Math.max(0,2*value-1);int arc=arc(plate);
            g.translate(w/2.,h/2.);g.scale(down,down);g.translate(-w/2.,-h/2.);
            if(!quiet){g.setColor(CardLook.mix(getBackground(),raised(getBackground()),2*value));g.fillRoundRect(0,inset,w,plate,arc,arc);}
            if(isFocusOwner()){
                g.setColor(getForeground().equals(ON)?ON:CYAN);g.setStroke(new BasicStroke(2));
                g.drawRoundRect(1,inset+1,w-2,plate-2,arc-2,arc-2);
            }
            if(Boolean.TRUE.equals(getClientProperty("orbit.reading"))&&getClientProperty(ResultMotion.KEY) instanceof ResultMotion entry&&entry.running())
                g.translate(0,-3*entry.rest());
            if(!isEnabled()&&getIcon()==null&&getText()!=null){
                g.setFont(getFont());g.setColor(SUB);
                FontMetrics m=g.getFontMetrics();
                String label=fit(m,getText(),w-6);
                g.drawString(label,(w-m.stringWidth(label))/2,(h+m.getAscent()-m.getDescent())/2);
            }else if(quiet&&value>0&&!getForeground().equals(FG)){
                var words=getForeground();g.setFont(getFont());g.setColor(CardLook.mix(words,FG,2*value));
                var m=g.getFontMetrics();g.drawString(getText(),(w-m.stringWidth(getText()))/2,(h+m.getAscent()-m.getDescent())/2);
            }else super.paintComponent(g);
            g.dispose();
        }
    }
}
