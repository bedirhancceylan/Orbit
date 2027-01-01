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
    private final boolean preview;
    private final JButton open;
    private final List<Peers.Person> sample=List.of(
        new Peers.Person(null,"Deniz",false,WORK),new Peers.Person(null,"Ada",false,BREAK),
        new Peers.Person(null,"Mert",false,CLEAR));
    private List<Peers.Person> list=List.of();
    private final Set<UUID> fresh=new HashSet<>();

    static void bind(Nearby nearby){
        current=nearby;
        for(NearbyCard card:List.copyOf(visible))card.sync();
    }
    NearbyCard(boolean preview){
        this.preview=preview;
        setLayout(null);setOpaque(false);
        open=new CardStyle.Button("Yönet");open.addActionListener(e->{if(!preview&&current!=null)current.open();});
        // Words without a plate. They end where the card ends, the plate under a pointer is a little wider.
        open.setBackground(new Color(0,0,0,0));open.setForeground(CardLook.ACCENT);if(!preview)add(open);
        addHierarchyListener(e->{if((e.getChangeFlags()&java.awt.event.HierarchyEvent.SHOWING_CHANGED)!=0)sync();});
        Ui.on(this,this::sync);sync();
    }
    @Override public void addNotify(){super.addNotify();if(!preview){visible.add(this);sync();}}
    @Override public void removeNotify(){visible.remove(this);super.removeNotify();}
    private void sync(){show(preview?sample:current!=null&&current.view()!=null?current.view().friends():List.of());}
    void show(List<Peers.Person> next){
        // Whoever comes to the others appears. The first ones arrive with the card.
        if(!list.isEmpty())for(var person:next)if(list.stream().noneMatch(old->Objects.equals(old.id(),person.id())))fresh.add(person.id());
        list=next;
        open.setText(list.isEmpty()?Ui.t("Kişi ekle"):Ui.t("Yönet"));
        int wide=open.getPreferredSize().width;open.setBounds(WidgetSize.WIDTH-CardLook.INSET-wide+9,14,wide,28);
        getAccessibleContext().setAccessibleName(list.stream().map(p->p.name()+" "+state(p.state()))
            .reduce(Ui.t("Yakınlar, ")+permission(list),(a,b)->a+", "+b));
        repaint();
    }
    static String permission(List<Peers.Person> list){
        long allowed=list.stream().filter(Peers.Person::sharing).count();
        if(allowed==0)return Ui.t("Paylaşım kapalı");
        return Ui.en()?"Sharing enabled for "+allowed:allowed+" kişiye izin verdin";
    }
    static String state(int code){return code==WORK?Ui.t("Çalışıyor"):code==BREAK?Ui.t("Molada"):Ui.t("Güncel durum yok");}
    /** The accent is for somebody who works right now. */
    private static Color tone(int code){return code==WORK?CardLook.ACCENT:code==BREAK?CardLook.DATA:CardLook.FAINT;}
    /** One sign for three states. The ring draws itself, the two bars grow and the line opens, each from where it is. */
    private static void sign(Graphics2D g,double x,double y,double work,double rest,double none){
        g.setStroke(new BasicStroke(2,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        if(work>.01){
            g.draw(new Arc2D.Double(x-9,y-9,18,18,90,-285*work,Arc2D.OPEN));
            g.fill(new Ellipse2D.Double(x-3*work,y-3*work,6*work,6*work));
        }
        if(rest>.01)for(int side=-1;side<2;side+=2)g.fill(new RoundRectangle2D.Double(x+side*4-2,y-7*rest,4,14*rest,4,4));
        if(none>.01)g.draw(new Line2D.Double(x-6*none,y,x+6*none,y));
    }
    @Override protected void paintComponent(Graphics graphics){
        Graphics2D g=(Graphics2D)graphics.create();Cards.quality(g);
        paint(g,CardMotion.of(this).frame(!list.isEmpty()),list,fresh);g.dispose();
    }
    static void paint(Graphics2D g,CardMotion motion,List<Peers.Person> list,Set<UUID> fresh){
        int left=CardLook.INSET,right=WidgetSize.WIDTH-CardLook.INSET,n=list.size();
        CardLook.text(g,CardLook.Role.TITLE,Ui.t("Yakınlar"),left,33);
        CardLook.text(g,CardLook.Role.NOTE,permission(list),left,52);
        if(list.isEmpty()){
            // Three places that wait for somebody.
            g.setStroke(new BasicStroke(2));g.setColor(CardLook.TRACE);
            for(int i=0;i<3;i++)g.draw(new Ellipse2D.Double(left+1+i*24,96,34,34));
            CardLook.text(g,CardLook.Role.TITLE,Ui.t("Birlikte çalış"),left+104,109);
            CardLook.text(g,CardLook.Role.LABEL,Ui.t("Bir arkadaşını davet et."),left+104,130);
        }
        for(int i=0;i<n;i++){
            var person=list.get(i);String key=person.id()==null?""+i:person.id().toString();
            var row=(Graphics2D)g.create();
            // Everybody keeps a place while others come and go.
            double y=motion.travel(key+".y",110+(2*i-n+1)*14);
            if(fresh.remove(person.id()))motion.fade(key+".here",0);
            motion.appear(row,Math.min(motion.arrive(i,n),motion.fade(key+".here",1)),left,y);
            if(i>0){row.setColor(CardLook.TRACK);row.fill(new Rectangle2D.Double(left,y-14.5,right-left,1));}
            int code=person.state();var tone=motion.tint(key+".tone",tone(code));
            row.setColor(tone);sign(row,left+10,y,motion.fade(key+".work",code==WORK?1:0),motion.fade(key+".rest",code==BREAK?1:0),motion.fade(key+".none",code==CLEAR?1:0));
            String status=state(code);double wide=CardLook.width(row,CardLook.Role.LABEL,status);
            var name=CardLook.Role.TITLE;int room=(int)(right-wide-14-left-32);
            CardLook.text(row,name,CardStyle.fit(row.getFontMetrics(name.font),person.name(),room),left+32,y+5);
            CardLook.text(row,CardLook.Role.LABEL,tone,status,right-wide,y+5);row.dispose();
        }
    }
}
