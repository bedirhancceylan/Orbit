package orbit;

import java.awt.*;
import java.awt.event.*;
import java.util.function.IntUnaryOperator;
import javax.swing.*;

/** The rows of a card. Whatever room the card leaves, the list ends with a whole row and
 * the wheel moves by whole rows. An empty list says what it is for and how it begins. */
final class RowList extends JPanel {
    private final JPanel body=Tools.panel(null);
    private final JScrollPane pane=Tools.scroll(body);
    private final int height,gap;
    private static final String ENTRY="orbit.entry";
    private boolean filled;
    private double turned;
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
    void clear(){body.removeAll();filled=false;}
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
    void append(JComponent row){append(row,count());}
    void append(JComponent row,int entry){
        row.putClientProperty(ENTRY,entry);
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
        pane.getVerticalScrollBar().setValue(scroll);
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
