package orbit;

import java.awt.*;
import java.awt.geom.RoundRectangle2D;
import java.util.function.IntConsumer;
import javax.swing.*;

/** A choice between a few neighbours. The plate slides under the words, and a second press half way turns it around. */
final class Segments extends JPanel {
    static final int HIGH=28;
    private final CardStyle.Button[] parts;
    private final String[] names;
    private final int[] edges;
    private int chosen;
    Segments(IntConsumer choose,String... names){
        super(null);setOpaque(false);this.names=names;parts=new CardStyle.Button[names.length];edges=new int[names.length+1];
        for(int i=0;i<names.length;i++){
            int n=i;var part=parts[i]=new CardStyle.Button(names[i]);
            part.addActionListener(e->{if(n!=chosen)choose.accept(n);});
            part.setBackground(new Color(0,0,0,0));part.inset=2;part.setFont(CardStyle.font(Font.BOLD,12));part.setBorder(BorderFactory.createEmptyBorder(0,10,0,10));
            part.quiet=true;add(part);
        }
        Ui.on(this,()->{fit();choose(chosen);});fit();choose(0);
    }
    /** Every part is as wide as its words in the present language. */
    private void fit(){
        edges[0]=2;
        for(int i=0;i<parts.length;i++){
            parts[i].setText(Ui.t(names[i]));int wide=parts[i].getPreferredSize().width;
            parts[i].setBounds(edges[i],0,wide,HIGH);edges[i+1]=edges[i]+wide;
        }
        setPreferredSize(new Dimension(edges[parts.length]+2,HIGH));revalidate();
    }
    CardStyle.Button part(int i){return parts[i];}
    int chosen(){return chosen;}
    /** Shows a choice. It is made by whoever asked for it. */
    void choose(int next){
        chosen=next;
        for(int i=0;i<parts.length;i++){
            parts[i].setForeground(i==next?CardLook.TEXT:CardLook.QUIET);
            parts[i].getAccessibleContext().setAccessibleName(parts[i].getText()+(i==next?Ui.t(", seçili"):""));
        }
        repaint();
    }
    @Override protected void paintComponent(Graphics original){
        var g=(Graphics2D)original.create();Cards.quality(g);var motion=CardMotion.of(this).frame(true);
        g.setColor(CardLook.RAISED);g.fill(new RoundRectangle2D.Double(0,0,getWidth(),getHeight(),18,18));
        double from=motion.travel("from",edges[chosen]),to=motion.travel("to",edges[chosen+1]);
        g.setColor(CardLook.ACTIVE);g.fill(new RoundRectangle2D.Double(from,2,Math.max(0,to-from),getHeight()-4,14,14));g.dispose();
    }
}
