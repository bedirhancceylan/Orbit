package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.PeerWire.*;

/** A sample never observes real names, registers a listener or opens a connection. */
final class NearbyCard extends JPanel {
    private static final Set<NearbyCard> visible=Collections.newSetFromMap(new WeakHashMap<>());
    private static Nearby current;
    private static final Color mint=new Color(0x82f2cb), amber=new Color(0xffc274);
    private final boolean preview;
    private final JButton open;
    private final List<Peers.Person> sample=List.of(
        new Peers.Person(null,"Deniz",false,WORK),new Peers.Person(null,"Ada",false,BREAK),
        new Peers.Person(null,"Mert",false,CLEAR));
    private List<Peers.Person> list=List.of();
    private final javax.swing.Timer motion=new javax.swing.Timer(17,e->repaint(0,40,84,130));
    static void bind(Nearby nearby){
        current=nearby;
        for(NearbyCard card:List.copyOf(visible))card.sync();
    }
    NearbyCard(boolean preview){
        this.preview=preview;
        setLayout(null);setOpaque(false);
        open=Gallery.button("Yönet",()->{if(!preview&&current!=null)current.open();});
        open.setBounds(236,14,94,30);open.setForeground(mint);add(open);
        addHierarchyListener(e->{if((e.getChangeFlags()&java.awt.event.HierarchyEvent.SHOWING_CHANGED)!=0)sync();});
        sync();
    }
    @Override public void addNotify(){super.addNotify();if(!preview){visible.add(this);sync();}}
    @Override public void removeNotify(){visible.remove(this);motion.stop();super.removeNotify();}
    private void sync(){
        list=preview?sample:current!=null&&current.view()!=null?current.view().friends():List.of();
        open.setText(list.isEmpty()?"Kişi ekle":"Yönet");
        if(!preview && current!=null && isShowing() && !Ink.reduced && list.stream().anyMatch(p->p.state()==WORK))motion.start();
        else motion.stop();
        getAccessibleContext().setAccessibleName(list.stream().map(p->p.name()+" "+state(p.state()))
            .reduce("Yakınlar",(a,b)->a+", "+b));
        repaint();
    }
    private static String state(int code){return code==WORK?"Çalışıyor":code==BREAK?"Molada":"Durum bilinmiyor";}
    @Override protected void paintComponent(Graphics graphics){
        Graphics2D g=(Graphics2D)graphics.create();Cards.quality(g);
        g.setColor(Color.WHITE);g.setFont(new Font("Dialog",Font.BOLD,19));g.drawString("Yakınlar",23,36);
        double t=Ink.reduced?0:preview?Ink.demoTime(this)/1000.0:System.nanoTime()/1e9;
        if(list.isEmpty()){
            g.setStroke(new BasicStroke(2));g.setColor(mint);
            for(int i=0;i<3;i++){
                g.draw(new Ellipse2D.Double(22+i*19,76+i%2*14,34,34));
            }
            g.setFont(new Font("Dialog",Font.BOLD,15));g.drawString("Birlikte çalış",114,88);
            g.setColor(Cards.muted);g.setFont(new Font("Dialog",Font.PLAIN,13));
            g.drawString("Bir arkadaşını davet et.",114,111);
        }
        for(int i=0;i<list.size();i++){
            var p=list.get(i);
            int y=104+(2*i-list.size()+1)*18;
            Color shade=p.state()==WORK?mint:p.state()==BREAK?amber:Cards.muted;
            g.setColor(shade);
            for(int j=0;j<7;j++){
                double height=switch(p.state()){
                    case WORK->4+18*Math.sin((j+1)*Math.PI/8)*(.6+.4*Math.sin(5*t+.96*j));
                    case BREAK->j==2||j==4?15:0;
                    default->j%2==0?4:0;
                };
                if(height>0)g.fill(new RoundRectangle2D.Double(23+6*j,y-height/2,4,height,4,4));
            }
            g.setColor(Color.WHITE);g.setFont(new Font("Dialog",Font.BOLD,15));
            String alias=p.name();int n=alias.length();
            while(n>0&&g.getFontMetrics().stringWidth(alias.substring(0,n)+(n<alias.length()?"…":""))>118)n=alias.offsetByCodePoints(n,-1);
            g.drawString(alias.substring(0,n)+(n<alias.length()?"…":""),79,y+5);
            g.setColor(shade);g.setFont(new Font("Dialog",Font.PLAIN,13));
            String status=state(p.state());g.drawString(status,329-g.getFontMetrics().stringWidth(status),y+5);
        }
        g.dispose();
    }
}
