package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.Tools.*;

/** The number stands in the middle and the line below shows the last five
 * minutes. Each colour is a temperature, the same scale as on the Mac. */
final class HeatCard {
    private static final int[] TONES={0x93D2FF,0x5FE6DA,0x86EFAE,0xFFD666,0xFF9450};
    private static final double[] STOPS={32,46,60,78,95};
    static final Color CRITICAL=new Color(0xFF5F57);
    private HeatCard(){}

    static Color tone(double celsius){
        if(celsius<=STOPS[0])return new Color(TONES[0]);
        for(int i=1;i<STOPS.length;i++)if(celsius<STOPS[i]){
            double t=(celsius-STOPS[i-1])/(STOPS[i]-STOPS[i-1]);
            Color a=new Color(TONES[i-1]),b=new Color(TONES[i]);
            return new Color((int)Math.round(a.getRed()+(b.getRed()-a.getRed())*t),
                (int)Math.round(a.getGreen()+(b.getGreen()-a.getGreen())*t),(int)Math.round(a.getBlue()+(b.getBlue()-a.getBlue())*t));
        }
        return new Color(TONES[4]);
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
    static void trace(Graphics2D g,double x,double y,double w,double h,List<HeatHub.Sample> samples,boolean graphics,boolean critical){
        double low=Double.POSITIVE_INFINITY,high=Double.NEGATIVE_INFINITY;
        for(var s:samples){double v=s.reading().value(graphics);if(!Double.isNaN(v)){low=Math.min(low,v);high=Math.max(high,v);}}
        if(low>high)return;
        double[] band=band(low,high);long now=samples.get(samples.size()-1).time();
        float[] at=new float[7];Color[] line=new Color[7],fill=new Color[7];
        for(int i=0;i<7;i++){
            at[i]=i/6f;line[i]=tone(band[1]-(band[1]-band[0])*at[i]);
            fill[i]=new Color(line[i].getRed(),line[i].getGreen(),line[i].getBlue(),Math.round(82*(1-at[i])));
        }
        var paint=new LinearGradientPaint(0,(float)y,0,(float)(y+h),at,line);
        var shade=new LinearGradientPaint(0,(float)y,0,(float)(y+h),at,fill);
        var runs=new ArrayList<List<Point2D>>();long before=Long.MIN_VALUE/2;boolean open=false;
        for(var s:samples){
            double v=s.reading().value(graphics);
            if(Double.isNaN(v)){open=false;continue;}
            if(!open||s.time()-before>HeatHub.INTERVAL*3L)runs.add(new ArrayList<>());
            runs.get(runs.size()-1).add(new Point2D.Double(x+w-w*(now-s.time())/HeatHub.WINDOW,y+h-h*(v-band[0])/(band[1]-band[0])));
            open=true;before=s.time();
        }
        g.setStroke(new BasicStroke(2.4f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        for(var run:runs){
            Point2D end=run.get(run.size()-1);
            if(run.size()>1){
                Path2D path=curve(run),area=new Path2D.Double(path);
                area.lineTo(end.getX(),y+h);area.lineTo(run.get(0).getX(),y+h);area.closePath();
                g.setPaint(shade);g.fill(area);g.setPaint(paint);g.draw(path);
            }
            if(end.getX()>=x+w-.5){g.setPaint(critical?CRITICAL:paint);g.fill(new Ellipse2D.Double(end.getX()-3.6,end.getY()-3.6,7.2,7.2));}
        }
    }
    static String number(double value){
        double rounded=Math.round(value*10)/10.;
        return String.format(Ui.format(),rounded==Math.rint(rounded)?"%.0f":"%.1f",rounded);
    }
    static String caption(List<HeatHub.Sample> samples,boolean graphics){
        double low=Double.POSITIVE_INFINITY,high=Double.NEGATIVE_INFINITY;int count=0;long first=0,last=0;
        for(var s:samples){
            double v=s.reading().value(graphics);if(Double.isNaN(v))continue;
            if(count++==0)first=s.time();
            last=s.time();low=Math.min(low,v);high=Math.max(high,v);
        }
        long seconds=(last-first)/1000;
        // Some firmware answers with one fixed number forever.
        if(!graphics&&seconds>=120&&high-low<.05)return Ui.t("Sensör değeri değişmiyor");
        if(count<2||high-low<.1)return Ui.t(graphics?"Ekran kartı sürücüsünden":"Bilgisayarın ısıl bölgesinden");
        String time=seconds<60?seconds+(Ui.en()?" s":" sn"):Math.round(seconds/60.)+(Ui.en()?" min":" dk");
        return Ui.t("Son")+" "+time+"   "+number(low)+"–"+number(high)+"°";
    }

    static void build(Card c){
        JLabel title=text("",15,white);
        JButton other=button("",()->{});
        JPanel top=row(title,other);
        List<HeatHub.Sample>[] state=samples(c);
        double[] shown={Double.NaN,Double.NaN};String[] old={null};
        var motion=ResultMotion.of(c);
        JComponent face=art((g,w,h)->paint(g,w,h,state[0],c.get("heat",""),HeatHub.shared.failed()&&!c.preview,old[0],shown,motion.fraction()));
        Runnable update=()->{
            if(!c.preview){state[0]=HeatHub.shared.samples();old[0]=old(state[0],HeatHub.shared.failed(),System.currentTimeMillis());}
            var r=state[0].isEmpty()?null:state[0].get(state[0].size()-1).reading();
            boolean graphics=r!=null&&graphics(r,c.get("heat",""));
            boolean both=r!=null&&!Double.isNaN(r.gpu())&&!Double.isNaN(r.zone());
            title.setText(Ui.t(r==null||!r.any()?"Sıcaklık":graphics?"Grafik işlemci":"Sistem sensörü"));
            other.setText(Ui.t(graphics?"Sistem":"Grafik"));other.setVisible(both);
            other.getAccessibleContext().setAccessibleName(Ui.t(graphics?"Sistem sensörünü göster":"Grafik işlemciyi göster"));
            double value=r==null?Double.NaN:r.value(graphics);
            shown[0]=shown[1];shown[1]=value;
            if(!Double.isNaN(shown[0])&&!Double.isNaN(value)&&shown[0]!=value)motion.start();
            // A drawing has no accessible name of its own. The card does.
            c.getAccessibleContext().setAccessibleName(r!=null&&r.any()?title.getText()+" "+number(value)+" °C"+(old[0]==null?"":" · "+old[0]):Ui.t("Sıcaklık paylaşılmıyor"));
            c.repaint();
        };
        // First the choice, then the words and the number that belong to it.
        other.addActionListener(e->{c.put("heat",c.get("heat","").equals("zone")?"gpu":"zone");shown[1]=Double.NaN;update.run();});
        face.addMouseListener(new java.awt.event.MouseAdapter(){
            @Override public void mouseClicked(java.awt.event.MouseEvent e){
                if(SwingUtilities.isLeftMouseButton(e)&&!c.preview){HeatHub.shared.retry();update.run();}
            }
        });
        c.top(top);c.add(face);Ui.on(c,update);update.run();
        HeatHub.shared.watch(c,update);
    }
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
    static void paint(Graphics2D g,int w,int h,List<HeatHub.Sample> samples,String choice,boolean failed,String old,double[] shown,double step){
        var r=samples.isEmpty()?null:samples.get(samples.size()-1).reading();
        if(r==null){
            label(g,Ui.t(failed?"Sıcaklık okunamadı":"Ölçülüyor…"),w/2,h/2-(failed?16:6),15,failed?white:faint);
            if(failed)label(g,Ui.t("Yeniden denemek için tıkla"),w/2,h/2+10,12,green);
            return;
        }
        if(!r.any()){
            // Not a temperature, and it says so.
            label(g,r.load()>=0?Ui.percent(Math.round(r.load()*100)):"—",w/2,h/2-24,44,old==null?blue:faint);
            label(g,Ui.t("İşlemci yükü"),w/2,h/2+14,13,white);
            label(g,old==null?Ui.t("Bu bilgisayar sıcaklık paylaşmıyor"):old,w/2,h-12,12,old==null?faint:white);return;
        }
        boolean graphics=graphics(r,choice);
        double value=r.value(graphics),drawn=Double.isNaN(shown[0])||Double.isNaN(shown[1])?value:shown[0]+(value-shown[0])*step;
        String text=number(drawn);g.setFont(font(46));var m=g.getFontMetrics();
        int left=(w-m.stringWidth(text))/2,base=m.getAscent()-7;
        g.setColor(old!=null?faint:critical(r,graphics)?CRITICAL:tone(drawn));g.drawString(text,left,base);
        g.setFont(font(17));g.setColor(faint);g.drawString("°C",left+m.stringWidth(text)+4,base-m.getAscent()+27);
        String caption=old!=null?old:caption(samples,graphics);
        if(old==null&&graphics&&r.fan()>0)caption+="   ·   "+Ui.t("Fan")+" "+String.format(Ui.format(),"%,d",r.fan())+(Ui.en()?" rpm":" dev/dk");
        int size=12;while(size>10&&g.getFontMetrics(font(size)).stringWidth(caption)>w)size--;
        label(g,caption,w/2,base+18,size,old==null?faint:white);
        double y=base+32;trace(g,0,y,w-5,h-y-1,samples,graphics,critical(r,graphics));
    }
}
