package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.CardLook.Role.*;
import static orbit.Tools.*;

/** One large number, where it was measured, and a line of the last five minutes that ends in the mark of now.
 * The number only takes a colour when it means something: amber is hot, red is the warning of the driver. */
final class HeatCard {
    /** Where a graphics chip or a PC begins to be hot. Until then a temperature is neither good nor bad. */
    static final double HOT=80;
    private HeatCard(){}

    static Color tone(HeatHub.Reading r,boolean graphics){
        return critical(r,graphics)?CardLook.CRITICAL:r.value(graphics)>=HOT?CardLook.CAUTION:CardLook.TEXT;
    }
    /** The driver names its own warning temperature. Only that turns the number red. */
    static boolean critical(HeatHub.Reading r,boolean graphics){return graphics&&!Double.isNaN(r.limit())&&r.gpu()>=r.limit();}

    static boolean graphics(HeatHub.Reading r,String choice){
        if(Double.isNaN(r.gpu()))return false;
        return Double.isNaN(r.zone())||!choice.equals("zone");
    }
    static double[] band(double low,double high){
        double room=Math.max(8,(high-low)*1.25),middle=(high+low)/2;
        return new double[]{Math.floor((middle-room/2)/2)*2,Math.ceil((middle+room/2)/2)*2};
    }
    static List<HeatHub.Sample> example(){
        double[] load={.27,.32,.25,.37,.44,.48,.42,.62,.75,.65,.55,.42,.45,.38,.46,.56,.54,.63,.69,.74,.70,.66,.54,.36,.42,.63,.78,.71,.63,.68,.76};
        var rows=new ArrayList<HeatHub.Sample>();
        for(int i=0;i<load.length;i++)rows.add(new HeatHub.Sample(i*10_000L,
            new HeatHub.Reading(Math.round((37+28*load[i])*10)/10.,87,1240,Math.round((33+12*load[i])*10)/10.,-1)));
        return rows;
    }
    /** A curve through every reading that never passes its neighbours, so it
     * can not suggest a peak that was not measured. */
    static Path2D curve(List<Point2D> points){
        var path=new Path2D.Double();
        if(points.isEmpty())return path;
        path.moveTo(points.get(0).getX(),points.get(0).getY());
        int n=points.size();if(n<2)return path;
        double[] slope=new double[n-1],tangent=new double[n];
        for(int i=0;i<n-1;i++){
            double dx=points.get(i+1).getX()-points.get(i).getX();
            slope[i]=dx>0?(points.get(i+1).getY()-points.get(i).getY())/dx:0;
        }
        tangent[0]=slope[0];tangent[n-1]=slope[n-2];
        for(int i=1;i<n-1;i++){double a=slope[i-1],b=slope[i];tangent[i]=a*b<=0?0:2*a*b/(a+b);}
        for(int i=1;i<n;i++){
            Point2D a=points.get(i-1),b=points.get(i);double third=(b.getX()-a.getX())/3;
            path.curveTo(a.getX()+third,a.getY()+tangent[i-1]*third,b.getX()-third,b.getY()-tangent[i]*third,b.getX(),b.getY());
        }
        return path;
    }
    /** The line of the last five minutes. The newest reading comes in from the right and pushes the others on, and the
     * dot on the mark of now travels to it. */
    static void trace(Graphics2D g,double x,double y,double w,double h,CardMotion motion,List<HeatHub.Sample> samples,boolean graphics,Color tone,double drawn){
        double low=Double.POSITIVE_INFINITY,high=Double.NEGATIVE_INFINITY,last=Double.NaN;
        for(var s:samples){double v=s.reading().value(graphics);if(!Double.isNaN(v)){low=Math.min(low,v);high=Math.max(high,v);}}
        if(low>high)return;
        double[] band=band(low,high);long end=samples.get(samples.size()-1).time();last=samples.get(samples.size()-1).reading().value(graphics);
        double from=motion.travel("low",band[0]),to=motion.travel("high",band[1]),now=motion.fade("time",end/1000.)*1000;
        var runs=new ArrayList<List<Point2D>>();long before=Long.MIN_VALUE/2;boolean open=false;
        for(var s:samples){
            double v=s.reading().value(graphics);
            if(Double.isNaN(v)){open=false;continue;}
            if(!open||s.time()-before>HeatHub.INTERVAL*3L)runs.add(new ArrayList<>());
            runs.get(runs.size()-1).add(new Point2D.Double(x+w-w*(now-s.time())/HeatHub.WINDOW,y+h-h*(v-from)/(to-from)));
            open=true;before=s.time();
        }
        var line=(Graphics2D)g.create();line.clip(new Rectangle2D.Double(x-2,y-10,(w+2)*drawn,h+20));
        line.setColor(CardLook.TRACE);line.setStroke(new BasicStroke(2,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        for(var run:runs){
            if(run.size()>1)line.draw(curve(run));
            else line.fill(new Ellipse2D.Double(run.get(0).getX()-1,run.get(0).getY()-1,2,2));
        }
        line.dispose();
        if(drawn<1)return;
        double place=Double.isNaN(last)?Double.NaN:motion.travel("dot",y+h-h*(last-band[0])/(band[1]-band[0]));
        CardLook.now(g,x+w,y-8,y+h+8,place,motion.tint("dot",tone.equals(CardLook.TEXT)?CardLook.ACCENT:tone));
        // It has become hot: one ring around the dot.
        double hot=motion.moment("hot",tone.equals(CardLook.CAUTION)||tone.equals(CardLook.CRITICAL));
        if(hot<1&&!Double.isNaN(place)){
            double radius=5+14*CardLook.ease(hot);g.setColor(CardLook.alpha(tone,1-hot));g.setStroke(new BasicStroke(1.5f));
            g.draw(new Ellipse2D.Double(x+w-radius,place-radius,2*radius,2*radius));
        }
    }
    static String number(double value){
        double rounded=Math.round(value*10)/10.;
        return String.format(Ui.format(),rounded==Math.rint(rounded)?"%.0f":"%.1f",rounded);
    }
    /** The two notes under the line: how long it is and between which temperatures, or one sentence about the sensor. */
    static String[] notes(List<HeatHub.Sample> samples,boolean graphics){
        double low=Double.POSITIVE_INFINITY,high=Double.NEGATIVE_INFINITY;int count=0;long first=0,last=0;
        for(var s:samples){
            double v=s.reading().value(graphics);if(Double.isNaN(v))continue;
            if(count++==0)first=s.time();
            last=s.time();low=Math.min(low,v);high=Math.max(high,v);
        }
        long seconds=(last-first)/1000;
        // Some firmware answers with one fixed number forever.
        if(!graphics&&seconds>=120&&high-low<.05)return new String[]{Ui.t("Sensör değeri değişmiyor"),""};
        if(count<2||high-low<.1)return new String[]{Ui.t(graphics?"Ekran kartı sürücüsünden":"Bilgisayarın ısıl bölgesinden"),""};
        String time=seconds<60?seconds+(Ui.en()?" s":" sn"):Math.round(seconds/60.)+(Ui.en()?" min":" dk");
        return new String[]{Ui.t("Son")+" "+time,number(low)+" – "+number(high)+"°"};
    }

    static void build(Card c){
        List<HeatHub.Sample>[] state=samples(c);String[] old={null};Runnable[] update={()->{}};
        var motion=CardMotion.of(c);
        var which=new Segments(n->{
            if(c.preview)return;
            // First the choice, then the words and the number that belong to it.
            c.put("heat",n==0?"gpu":"zone");motion.turn(n==0?-1:1);update[0].run();
        },"Grafik","Sistem");
        which.setVisible(false);
        JComponent face=face(c,(g,w,h)->paint(g,w,h,motion,state[0],c.get("heat",""),HeatHub.shared.failed()&&!c.preview,old[0]));
        face.setLayout(new FlowLayout(FlowLayout.RIGHT,0,0));face.setBorder(BorderFactory.createEmptyBorder(CardLook.INSET,0,0,CardLook.INSET));face.add(which);
        update[0]=()->{
            if(!c.preview){state[0]=HeatHub.shared.samples();old[0]=old(state[0],HeatHub.shared.failed(),System.currentTimeMillis());}
            var r=state[0].isEmpty()?null:state[0].get(state[0].size()-1).reading();
            boolean graphics=r!=null&&graphics(r,c.get("heat",""));
            which.setVisible(r!=null&&!Double.isNaN(r.gpu())&&!Double.isNaN(r.zone()));
            if(which.chosen()!=(graphics?0:1))which.choose(graphics?0:1);
            which.part(0).setToolTipText(Ui.t("Grafik işlemciyi göster"));which.part(1).setToolTipText(Ui.t("Sistem sensörünü göster"));
            // A drawing has no accessible name of its own. The card does.
            c.getAccessibleContext().setAccessibleName(r!=null&&r.any()?title(r,graphics)+" "+number(r.value(graphics))+" °C"+(old[0]==null?"":" · "+old[0]):Ui.t("Sıcaklık paylaşılmıyor"));
            c.repaint();
        };
        face.addMouseListener(new java.awt.event.MouseAdapter(){
            @Override public void mouseClicked(java.awt.event.MouseEvent e){
                if(SwingUtilities.isLeftMouseButton(e)&&!c.preview){HeatHub.shared.retry();update[0].run();}
            }
        });
        Ui.on(c,()->update[0].run());update[0].run();
        HeatHub.shared.watch(c,()->update[0].run());
    }
    private static String title(HeatHub.Reading r,boolean graphics){return Ui.t(r==null||!r.any()?"Sıcaklık":graphics?"Grafik işlemci":"Sistem sensörü");}
    @SuppressWarnings("unchecked") private static List<HeatHub.Sample>[] samples(Card c){
        return new List[]{c.preview?example():List.<HeatHub.Sample>of()};
    }

    /** When the shown number was measured, or null while it is a present one. */
    static String old(List<HeatHub.Sample> samples,boolean failed,long now){
        if(samples.isEmpty())return null;
        long last=samples.get(samples.size()-1).time();
        if(!failed&&now>=last&&now-last<=HeatHub.INTERVAL*6L)return null;
        String at=Ui.t("Son ölçüm")+" "+Ui.clock(java.time.Instant.ofEpochMilli(last).atZone(java.time.ZoneId.systemDefault()));
        return failed?at+"   ·   "+Ui.t("Yeniden denemek için tıkla"):at;
    }
    static void paint(Graphics2D g,int w,int h,CardMotion motion,List<HeatHub.Sample> samples,String choice,boolean failed,String old){
        var r=samples.isEmpty()?null:samples.get(samples.size()-1).reading();motion.frame(r!=null);
        boolean graphics=r!=null&&graphics(r,choice);
        CardLook.text(g,LABEL,title(r,graphics),0,10);
        if(r==null){
            CardLook.text(g,TITLE,failed?CardLook.TEXT:CardLook.QUIET,Ui.t(failed?"Sıcaklık okunamadı":"Ölçülüyor…"),0,48);
            if(failed)CardLook.text(g,LABEL,CardLook.ACCENT,Ui.t("Yeniden denemek için tıkla"),0,70);
            return;
        }
        // An old number is quiet, and the line below says from when it is.
        var lead=(Graphics2D)g.create();motion.appear(lead,motion.arrive(0,3),0,58);
        if(!r.any()){
            // Not a temperature, and it says so.
            if(r.load()<0)CardLook.text(lead,HERO,CardLook.FAINT,"—",0,58);
            else motion.number(lead,"load",HERO,old==null?CardLook.TEXT:CardLook.QUIET,""+Math.round(r.load()*100),"%",0,58);
            lead.dispose();CardLook.text(g,LABEL,Ui.t("İşlemci yükü"),0,82);
            CardLook.text(g,NOTE,old==null?CardLook.FAINT:CardLook.QUIET,old==null?Ui.t("Bu bilgisayar sıcaklık paylaşmıyor"):old,0,h);return;
        }
        var tone=tone(r,graphics);
        motion.number(lead,"hero",HERO,motion.tint("hero",old!=null?CardLook.QUIET:tone),number(r.value(graphics)),"°C",0,58);lead.dispose();
        var rest=(Graphics2D)g.create();motion.turn(rest);
        if(old==null&&graphics&&r.fan()>0)
            CardLook.right(rest,NOTE,CardLook.FAINT,Ui.t("Fan")+" "+String.format(Ui.format(),"%,d",r.fan())+(Ui.en()?" rpm":" dev/dk"),w,46);
        trace(rest,0,78,w-4,22,motion,samples,graphics,old==null?tone:CardLook.QUIET,motion.arrive(1,3));
        if(old!=null)CardLook.text(rest,NOTE,CardLook.QUIET,old,0,h);
        else{
            String[] notes=notes(samples,graphics);double seen=motion.arrive(2,3);
            CardLook.text(rest,NOTE,CardLook.alpha(CardLook.FAINT,seen),notes[0],0,h);CardLook.right(rest,NOTE,CardLook.alpha(CardLook.FAINT,seen),notes[1],w,h);
        }
        rest.dispose();
    }
}
