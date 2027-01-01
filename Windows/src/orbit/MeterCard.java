package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.util.Arrays;
import static orbit.CardLook.*;
import static orbit.CardLook.Role.*;

/** Processor, memory and disk: a name, one large number and the picture of it below. Data that is neither good nor bad
 * is neutral. What is measured right now has the accent, and only what is nearly full turns amber. */
final class MeterCard {
    private MeterCard(){}
    /** From here on a load or a store is nearly full. */
    private static final double FULL=.9;
    static final int CELLS=20;

    static void build(Tools.Card c,String drive){
        boolean all=c.kind.equals("system");
        int index=switch(c.kind){case "ram"->1;case "disks"->2;default->0;};
        boolean[] measured={c.preview};int[] count={0};
        double[][] state={c.preview?new double[]{0.38,9.8/16,0.75,9.8,16,128,512}:new double[]{-1,-1,-1,-1,-1,-1,-1}};
        double[] samples=ToolVisual.history(c.preview,state[0][0]);
        var motion=CardMotion.of(c);
        var chart=Tools.face(c,(g,w,h)->paint(g,w,h,motion.frame(measured[0]),Ink.active(c)&&c.kind.equals("cpu")?"both":c.kind,drive,state[0],samples,count[0],measured[0]));
        c.speak(()->spoken(Ink.active(c)&&c.kind.equals("cpu")?"both":c.kind,drive,state[0],measured[0]));
        MetricHub.shared.watch(c,new MetricHub.Target(){
            public void measured(double[] data){
                state[0]=data;count[0]++;measured[0]=true;
                if(ToolVisual.denied(data,0))Arrays.fill(samples,-1);else ToolVisual.append(samples,data[0]);
                if(all||index==2)chart.setToolTipText(data[2]>=0&&drive.equals("Disk")?Ui.t("Tek sürücü ölçüldü"):null);
                c.repaint();
            }
            public void reset(){
                measured[0]=false;chart.setToolTipText(null);
                state[0]=new double[]{-1,-1,-1,-1,-1,-1,-1};Arrays.fill(samples,-1);c.repaint();
            }
        });
    }
    /** What the picture shows, for whoever cannot see it. */
    static String spoken(String kind,String drive,double[] data,boolean attempted){
        boolean all=kind.equals("system");var parts=new java.util.ArrayList<String>();
        for(int i=0;i<3;i++){
            if(!all&&i!=(kind.equals("ram")?1:kind.equals("disks")?2:0)&&!(kind.equals("both")&&i==1))continue;
            double share=i==2?ToolVisual.diskShare(data[5],data[6],all):data[i];
            String name=i==1?Ui.t("Bellek"):i==2?ToolVisual.diskHeading(drive,all):Ui.t("İşlemci yükü");
            String value=share<0?ToolVisual.unavailable(data,i,attempted):Ui.percent(Math.round(share*100));
            if(share>=0&&!all&&i>0)value+=i==1?", "+amount(data[3])+" / "+amount(data[4])+" GiB":", "+amount(data[5])+" / "+amount(data[6])+" GiB";
            parts.add(name+" "+value);
        }
        return String.join(", ",parts);
    }
    /** One digit after the point, and none where it says nothing. */
    static String amount(double value){
        double tenths=Math.round(value*10)/10.;
        return String.format(Ui.format(),value>=1000||tenths==Math.rint(tenths)?"%.0f":"%.1f",tenths);
    }
    static void paint(Graphics2D g,int w,int h,CardMotion motion,String kind,String drive,double[] data,double[] samples,int count,boolean attempted){
        if(kind.equals("system")){overview(g,w,h,motion,drive,data,attempted);return;}
        int index=kind.equals("ram")?1:kind.equals("disks")?2:0;
        double share=index==2?ToolVisual.diskShare(data[5],data[6],false):data[index];
        // The name is there before any number. The number leads, the picture follows it from left to right.
        text(g,LABEL,index==1?Ui.t("Bellek"):index==2?ToolVisual.diskHeading(drive,false):Ui.t(kind.equals("both")?"İşlemci":"İşlemci yükü"),0,10);
        var lead=(Graphics2D)g.create();double arrived=motion.arrive(0,4);motion.appear(lead,arrived,0,58);
        // Without a number its place says why.
        if(share<0)text(g,TITLE,QUIET,ToolVisual.unavailable(data,index,attempted),0,48);
        else if(index==2)motion.number(lead,"hero",HERO,TEXT,amount(data[5]),"GiB",0,58);
        else motion.number(lead,"hero",HERO,motion.tint("hero",share>=FULL?CAUTION:TEXT),""+Math.round(share*100),"%",0,58);
        lead.dispose();
        switch(kind){
            case "cpu"->{
                right(g,NOTE,FAINT,Ui.t("Son")+" 1"+(Ui.en()?" min":" dk"),w,10);
                bars(g,motion,samples,count,40,0,76,w,h-76);
            }
            case "both"->{
                bars(g,motion,samples,count,12,132,0,w-132,60);
                memory(g,w,h,motion,data,attempted);
            }
            case "ram"->{
                if(share>=0)used(g,w,10,motion,data);
                cells(g,w,h,motion,share,share>=FULL);
            }
            default->{
                if(share>=0){
                    right(g,LABEL,QUIET,Ui.percent(Math.round(share*100))+Ui.t(" boş"),w,10);
                    right(g,NOTE,FAINT,Ui.t("Toplam ")+amount(data[6])+" GiB",w,28);
                }
                cells(g,w,h,motion,share,share>=0&&share<=1-FULL);
            }
        }
    }
    /** "9,8 / 16 GiB", the part that changes in white. */
    private static void used(Graphics2D g,int w,double baseline,CardMotion motion,double[] data){
        String whole=" / "+amount(data[4])+" GiB",part=amount(data[3]);
        double end=right(g,LABEL,QUIET,whole,w,baseline);
        motion.number(g,"used",LABEL,TEXT,part,w-end-RollingDigits.width(g,LABEL.font,part),baseline);
    }
    private static void memory(Graphics2D g,int w,int h,CardMotion motion,double[] data,boolean attempted){
        var part=(Graphics2D)g.create();motion.appear(part,motion.arrive(2,4),0,h-22);
        text(part,LABEL,Ui.t("Bellek"),0,h-22);
        if(data[1]<0)right(part,LABEL,FAINT,ToolVisual.unavailable(data,1,attempted),w,h-22);else used(part,w,h-22,motion,data);
        part.dispose();
        bar(g,0,h-8,w,8,motion.share("memory",Math.max(0,data[1]))*motion.arrive(3,4),motion.tint("memory",data[1]>=FULL?CAUTION:DATA));
    }
    /** The last measurements, the newest at the right edge. A new one pushes the others on. */
    private static void bars(Graphics2D g,CardMotion motion,double[] samples,int count,int shown,double x,double y,double w,double h){
        double pitch=(w+2)/shown,wide=pitch-(shown>20?2:3),shift=count-motion.fade("shift",count);
        double full=motion.moment("full",samples[samples.length-1]>=FULL);
        var area=(Graphics2D)g.create();area.clip(new Rectangle2D.Double(x,y-1,w+1,h+2));
        for(int i=-1;i<shown;i++){
            int at=samples.length-shown+i;if(at<0||samples[at]<0)continue;
            double value=samples[at],high=Math.max(3,Math.min(1,value)*h)*motion.arrive(Math.max(0,i),shown),left=x+(i+shift)*pitch;
            // The value of now is the lit one. It hands its light on while it moves away.
            double lit=i==shown-1?1-Math.min(1,shift):i==shown-2?Math.min(1,shift):0;
            area.setColor(mix(mix(value>=FULL?CAUTION:DATA,value>=FULL?CAUTION:ACCENT,lit),CAUTION,CardMotion.glow(full,Math.max(0,i),shown)));
            area.fill(new RoundRectangle2D.Double(left,y+h-high,wide,high,Math.min(6,wide),Math.min(6,wide)));
        }
        area.dispose();
    }
    /** A store as a row of cells, like a battery. The cell at the edge is lit as far as it is reached. */
    private static void cells(Graphics2D g,int w,int h,CardMotion motion,double share,boolean late){
        double lit=Math.max(0,motion.share("cells",Math.max(0,share)))*CELLS,pitch=(w+4.)/CELLS;
        var tone=motion.tint("cells",late?CAUTION:DATA);double full=motion.moment("cells",late);
        for(int i=0;i<CELLS;i++){
            double part=Math.max(0,Math.min(1,lit-i)),arrived=motion.arrive(i,CELLS),high=44*(.96+.04*arrived);
            g.setColor(mix(mix(TRACK,tone,part*arrived),TEXT,.8*CardMotion.glow(full,i,CELLS)));g.fill(new RoundRectangle2D.Double(i*pitch,h-high,pitch-4,high,6,6));
        }
    }
    private static void overview(Graphics2D g,int w,int h,CardMotion motion,String drive,double[] data,boolean attempted){
        String[] names={Ui.t("İşlemci"),Ui.t("Bellek"),ToolVisual.diskHeading(drive,true)};
        for(int i=0;i<3;i++){
            double share=i==2?ToolVisual.diskShare(data[5],data[6],true):data[i],y=i*(h-26)/2.;
            var row=(Graphics2D)g.create();motion.appear(row,motion.arrive(i,3),0,y+10);
            text(row,LABEL,names[i],0,y+10);
            if(share<0)right(row,LABEL,FAINT,attempted||i==0?ToolVisual.unavailable(data,i,attempted):"—",w,y+10);
            else{
                String value=""+Math.round(share*100);boolean first=Ui.percent(1).startsWith("%");
                double wide=RollingDigits.width(g,LABEL.font,value),sign=width(g,LABEL,"%");
                text(row,LABEL,QUIET,"%",first?w-wide-sign:w-sign,y+10);
                motion.number(row,"share"+i,LABEL,TEXT,value,first?w-wide:w-sign-wide,y+10);
            }
            row.dispose();
            bar(g,0,y+18,w,8,motion.share("bar"+i,Math.max(0,share))*motion.arrive(i,3),motion.tint("bar"+i,share>=FULL?CAUTION:DATA));
        }
    }
}
