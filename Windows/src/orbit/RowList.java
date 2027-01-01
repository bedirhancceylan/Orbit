package orbit;

import java.awt.*;
import java.awt.event.*;
import java.util.*;
import java.util.function.IntUnaryOperator;
import javax.swing.*;
import javax.swing.Timer;

/** The rows of a card. Whatever room the card leaves, the list ends with a whole row and
 * the wheel moves by whole rows. An empty list says what it is for and how it begins.
 * A new row appears in its place, one that goes fades, and the others make room or close the gap. */
final class RowList extends JPanel {
    private final JPanel body=new Rows();
    private final JScrollPane pane=Tools.scroll(body);
    private final int height,gap;
    private static final String ENTRY="orbit.entry",NAME="orbit.name";
    private boolean filled;
    private double turned;
    /** Where a row stands on its way. Rows are made anew with every change, only their names stay. */
    private static final class Place{
        final CardMotion.Track y=new CardMotion.Track(true,.25),light=new CardMotion.Track(false,.002);
        JComponent row;
        int way;
        boolean moving(long now){return y.moving(now)||light.moving(now);}
    }
    private Map<String,Place> places=new LinkedHashMap<>();
    private final Map<String,Place> gone=new LinkedHashMap<>();
    private final Map<String,Integer> names=new HashMap<>();
    /** Runs only while a row is on its way. */
    private final Timer clock=new Timer(16,e->step());
    /** Replaced only by a test that looks at a motion half way. */
    static java.util.function.LongSupplier time=System::nanoTime;
    private boolean seen,still;
    private int way;
    private Integer from;
    RowList(int height,int gap){
        super(null);this.height=height;this.gap=gap;setOpaque(false);add(pane);
        body.setLayout(new BoxLayout(body,BoxLayout.Y_AXIS));
        pane.setHorizontalScrollBarPolicy(ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
        var bar=pane.getVerticalScrollBar();bar.setUnitIncrement(height+gap);
        // A thumb that was let go between two rows settles on the nearer one.
        bar.addAdjustmentListener(e->{
            int step=height+gap,value=bar.getValue();
            if(!bar.getValueIsAdjusting()&&value%step!=0&&value+bar.getVisibleAmount()<bar.getMaximum())
                bar.setValue(Math.round(value/(float)step)*step);
        });
        pane.setWheelScrollingEnabled(false);
        pane.addMouseWheelListener(e->{
            turned+=e.getPreciseWheelRotation();
            int rows=(int)turned;if(rows==0)return;
            turned-=rows;bar.setValue(bar.getValue()+rows*(height+gap));
        });
    }
    void clear(){body.removeAll();names.clear();filled=false;}
    int count(){return filled?(body.getComponentCount()+1)/2:0;}
    /** The row of an entry, or null while a filter hides it. */
    JComponent row(int entry){
        for(int i=0;i<count();i++)if(body.getComponent(2*i) instanceof JComponent row&&Integer.valueOf(entry).equals(row.getClientProperty(ENTRY)))return row;
        return null;
    }
    /** Puts the keyboard on the button that a row begins with, and nowhere when the row is hidden. */
    void focus(int entry){var row=row(entry);if(row!=null)row.getComponent(0).requestFocusInWindow();}
    /** Brings a row into view and leaves the keyboard where it is. */
    void reveal(int entry){var row=row(entry);if(row!=null)row.scrollRectToVisible(new Rectangle(0,0,row.getWidth(),height));}
    void append(JComponent row){append(row,count(),"");}
    /** The name says which row it is after the next change. Equal names are told apart by their order. */
    void append(JComponent row,int entry,String name){
        row.putClientProperty(ENTRY,entry);row.putClientProperty(NAME,names.merge(name,1,Integer::sum)+" "+name);
        if(filled)body.add(Box.createVerticalStrut(gap));
        filled=true;row.setAlignmentX(0);
        row.setMinimumSize(new Dimension(0,height));row.setPreferredSize(new Dimension(10,height));row.setMaximumSize(new Dimension(Integer.MAX_VALUE,height));
        body.add(row);follow(row,row);
    }
    /** Keyboard focus never hides behind the edge of the list. */
    private void follow(Component part,JComponent row){
        if(part instanceof AbstractButton)part.addFocusListener(new FocusAdapter(){
            @Override public void focusGained(FocusEvent e){row.scrollRectToVisible(new Rectangle(0,0,row.getWidth(),height));}
        });
        if(part instanceof Container box)for(var child:box.getComponents())follow(child,row);
    }
    void empty(String glyph,String title,String detail){
        clear();
        var icon=new JLabel(new Glyph(glyph,32));icon.setForeground(Tools.faint);
        body.add(Box.createVerticalGlue());
        for(var line:new JLabel[]{icon,Tools.text(title,16,Tools.white),Tools.text(detail,13,Tools.faint)}){
            line.setAlignmentX(.5f);line.setHorizontalAlignment(SwingConstants.CENTER);
            line.setBorder(BorderFactory.createEmptyBorder(line==icon?0:7,0,0,0));body.add(line);
        }
        body.add(Box.createVerticalGlue());
    }
    /** A new row is laid out first, so that the end of the list is the new end. */
    void show(int scroll){
        revalidate();repaint();(getParent() instanceof JComponent card?card:this).validate();
        pane.getVerticalScrollBar().setValue(scroll);settle();
    }
    /** The next change is only shown. What somebody types into a search is not a motion. */
    void still(){still=true;}
    /** The next change is another page: it comes from the right, or from the left for an earlier one. */
    void turn(int way){this.way=Integer.signum(way);}
    /** New rows come from the place where they were dropped. */
    void land(Component source,Point drop){from=SwingUtilities.convertPoint(source,drop,body).y-height/2;}
    private boolean live(){return !(SwingUtilities.getAncestorOfClass(Tools.Card.class,this) instanceof Tools.Card card)||!card.preview&&!card.closed();}
    private boolean allowed(){return isShowing()&&!Ink.reduced&&!TimeCards.locked()&&live();}
    boolean moving(){return clock.isRunning();}
    /** Gives every row its new goal. What is still on its way goes on from where it stands. */
    private void settle(){
        long now=time.getAsLong();boolean moves=seen&&!still&&allowed();
        var before=places;places=new LinkedHashMap<>();if(!moves)gone.clear();
        for(int i=0;i<count();i++){
            var row=(JComponent)body.getComponent(2*i);String name=(String)row.getClientProperty(NAME);
            var place=before.remove(name);if(place==null)place=gone.remove(name);
            if(place==null){
                place=new Place();place.way=way;
                place.y.to(moves&&from!=null?from:row.getY(),now,false);place.light.to(moves?0:1,now,false);
            }else if(!place.y.moving(now))place.y.to(place.row.getY(),now,false);
            place.row=row;place.y.to(row.getY(),now,moves);place.light.to(1,now,moves);places.put(name,place);
        }
        if(moves)for(var left:before.entrySet()){
            var place=left.getValue();if(!place.y.moving(now))place.y.to(place.row.getY(),now,false);
            place.light.to(1,now,false);place.light.to(0,now,true);place.way=-way;gone.put(left.getKey(),place);
        }
        still=false;way=0;from=null;
        if(moves&&(!gone.isEmpty()||places.values().stream().anyMatch(p->p.moving(now))))clock.start();
    }
    private void step(){
        long now=time.getAsLong();gone.values().removeIf(p->!p.light.moving(now));
        if(!allowed()||gone.isEmpty()&&places.values().stream().noneMatch(p->p.moving(now))){clock.stop();gone.clear();}
        body.repaint();
    }
    private final class Rows extends JPanel {
        Rows(){super(null);setOpaque(false);}
        /** What a row is moved, scaled and lit by. Only its own part is painted, so Swing paints it as always. */
        private Graphics2D on(Graphics original,Place place,double y,double light,CardMotion motion,int top){
            var g=(Graphics2D)original.create();
            g.translate(place==null?0:place.way*(1-light)*12,y-top);motion.appear(g,light,getWidth()/2.,top+height/2.);
            return g;
        }
        @Override protected void paintChildren(Graphics original){
            if(isShowing())seen=true;
            var motion=CardMotion.of(this).frame(filled&&live());
            if(!clock.isRunning()&&!motion.running()){super.paintChildren(original);return;}
            long now=time.getAsLong();double last=0;var view=getVisibleRect();
            for(var place:gone.values()){
                double light=place.light.at(now);last=Math.max(last,light);
                // A page that turns is gone sooner, so two of them are never read at once.
                if(place.way!=0)light*=light;
                var g=on(original,place,place.y.at(now),light,motion,0);place.row.print(g);g.dispose();
            }
            if(!filled){
                var g=(Graphics2D)original.create();motion.appear(g,1-last,getWidth()/2.,getHeight()/2.);super.paintChildren(g);g.dispose();return;
            }
            int step=height+gap,first=view.y/step,sight=Math.max(1,(view.height+gap)/step);
            for(int i=0;i<count();i++){
                var row=(JComponent)getComponent(2*i);var place=places.get(row.getClientProperty(NAME));
                double y=place==null?row.getY():place.y.at(now);if(y+height<view.y||y>view.y+view.height)continue;
                var g=on(original,place,y,Math.min(place==null?1:place.light.at(now),motion.arrive(i-first,sight)),motion,row.getY());
                g.clipRect(row.getX(),row.getY(),row.getWidth(),row.getHeight());super.paintChildren(g);g.dispose();
            }
        }
    }
    /** The arrow and page keys move the rows while the focus is anywhere in the owner. */
    void keys(JComponent owner){
        var bar=pane.getVerticalScrollBar();int step=height+gap;
        IntUnaryOperator[] moves={at->at-step,at->at+step,at->at-page(),at->at+page(),at->0,at->bar.getMaximum()};
        String[] keys={"UP","DOWN","PAGE_UP","PAGE_DOWN","HOME","END"};
        for(int i=0;i<keys.length;i++){
            var move=moves[i];
            owner.registerKeyboardAction(e->bar.setValue(move.applyAsInt(bar.getValue())),KeyStroke.getKeyStroke(keys[i]),WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
        }
    }
    private int page(){return Math.max(height+gap,pane.getHeight()+gap);}
    int scrolled(){return pane.getVerticalScrollBar().getValue();}
    @Override public void doLayout(){
        int room=getHeight(),step=height+gap;
        boolean fits=!filled||count()*step-gap<=room;
        pane.setBounds(0,0,getWidth(),fits?room:Math.max(height,(room+gap)/step*step-gap));
    }
    @Override public Dimension getPreferredSize(){return new Dimension(240,3*(height+gap)-gap);}
}
