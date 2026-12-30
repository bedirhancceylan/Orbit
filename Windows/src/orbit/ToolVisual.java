package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.io.IOException;
import java.nio.file.*;
import java.lang.management.ManagementFactory;
import java.time.*;
import java.util.Arrays;
import javax.swing.*;
import static orbit.Tools.*;

final class ToolVisual {
    static void build(Card c){
        switch(c.kind){
            case "system","ram","cpu","disks" -> monitor(c);
            case "water" -> water(c);
            case "moon" -> moon(c);
            default -> animate(c);
        }
    }
    private static void bar(Graphics2D g,int y,int w,double pct,Color tint){
        g.setColor(new Color(255,255,255,33));g.fillRoundRect(0,y,w,9,9,9);
        if(!(pct>0&&pct<=1))return;
        g.setColor(tint);g.fillRoundRect(0,y,(int)Math.round(pct*w),9,9,9);
    }
    // One unavailable counter must not blank the other two. A negative value is unknown, zero is a valid sample.
    record Capacity(long total,long free){
        boolean valid(){return total>0 && free>=0 && free<=total;}
        double used(){return (total-free)/(double)total;}
    }
    interface Metrics{
        double cpu();
        Capacity memory();
        Capacity disk();
    }
    private static final class Drive {
        private static Path root(){
            try{return Path.of(System.getProperty("java.home")).toAbsolutePath().getRoot();}
            catch(RuntimeException unavailable){return null;}
        }
        static final Path root=root();
        static String label(){return driveTitle(root==null?"":root.toString());}
    }
    // A strict drive letter is the only part of a filesystem name suitable for display.
    static String driveTitle(String root){
        return root.matches("[A-Za-z]:[/\\\\]?")?"Disk "+Character.toUpperCase(root.charAt(0))+":":"Disk";
    }
    static double diskShare(double free,double total,boolean overview){
        if(!(total>0&&free>=0&&free<=total)||!Double.isFinite(total))return -1;
        return overview?(total-free)/total:free/total;
    }
    static String diskHeading(String drive,boolean overview){
        if(overview)return Ui.t("Disk kullanımı")+(drive.equals("Disk")?"":" · "+drive.substring(5));
        if(Ui.en())drive=drive.replaceFirst("^Disk","Drive");
        return Ui.t("Boş alan · ")+drive;
    }
    static String driveStatus(double ratio,double free,boolean attempted){
        if(ratio<0)return attempted?Ui.t("Disk okunamadı"):Ui.t("Ölçüm bekleniyor");
        return String.format(Ui.format(),Ui.t("%.1f GiB boş"),free);
    }
    private static final Metrics local=new Metrics(){
        private com.sun.management.OperatingSystemMXBean os(){
            return (com.sun.management.OperatingSystemMXBean)ManagementFactory.getOperatingSystemMXBean();
        }
        public double cpu(){return os().getCpuLoad();}
        public Capacity memory(){
            var bean=os();
            return new Capacity(bean.getTotalMemorySize(),bean.getFreeMemorySize());
        }
        public Capacity disk(){
            if(Drive.root==null)return new Capacity(-1,-1);
            try{
                var store=Files.getFileStore(Drive.root);
                return new Capacity(store.getTotalSpace(),store.getUnallocatedSpace());
            }catch(IOException unavailable){return new Capacity(-1,-1);}
        }
    };
    static double[] sample(String kind){return sample(kind,local);}
    static double[] sample(String kind,Metrics source){
        double[] out={-1,-1,-1,-1,-1,-1,-1};
        if(!kind.equals("disks")&&!kind.equals("ram"))try{
            double n=source.cpu();
            if(n>=0&&n<=1)out[0]=n;
        }catch(RuntimeException|LinkageError unavailable){/* unsupported counter */}
        if(!kind.equals("disks")&&!kind.equals("cpu"))try{
            Capacity m=source.memory();
            if(m.valid()){
                out[1]=m.used();out[3]=(m.total-m.free)/1073741824.0;out[4]=m.total/1073741824.0;
            }
        }catch(RuntimeException|LinkageError unavailable){/* unsupported memory source */}
        if(kind.equals("disks")||kind.equals("system"))try{
            Capacity d=source.disk();
            if(d.valid()){
                out[2]=d.used();out[5]=d.free/1073741824.0;out[6]=d.total/1073741824.0;
            }
        }catch(RuntimeException unavailable){/* unavailable drive */}
        return out;
    }
    static void append(double[] history,double next){
        System.arraycopy(history,1,history,0,history.length-1);
        history[history.length-1]=next;
    }
    static String capacityText(double used,double total){return String.format(Ui.format(),"%.1f / %.1f GiB",used,total);}
    private static String percent(double ratio){return ratio>=0?Ui.percent(Math.round(ratio*100)):"—";}
    static double[] history(boolean preview,double newest){
        double[] samples=new double[40];Arrays.fill(samples,-1);
        if(preview){
            int[] history={18,25,22,33,39,48,48,32,26,17,12,14,18,26,33,21,
                24,31,45,46,41,46,58,62,56,39,35,45,29,22,27};
            for(int value:history)append(samples,value/100.);
            append(samples,newest);
        }
        return samples;
    }
    private static void monitor(Card c){
        boolean all=c.kind.equals("system");
        int index=switch(c.kind){case "ram"->1;case "disks"->2;default->0;};
        String drive=c.preview?"Disk C:":(all||index==2)?Drive.label():"Disk";
        Color[] tones={blue,violet,green};
        boolean[] measured={c.preview};
        double[][] state={c.preview?new double[]{0.38,9.8/16,0.75,9.8,16,128,512}:new double[]{-1,-1,-1,-1,-1,-1,-1}};
        double[] samples=history(c.preview,state[0][0]);
        var chart=art((g,w,h)->{
            double[] data=state[0];g.setFont(font(14).deriveFont(Font.BOLD));
            if(c.preview && index==0 && !all && Ink.demoTime(c)>0){
                double t=Ink.demoTime(c)/1200.;
                for(int i=0;i<samples.length;i++)samples[i]=.4+.22*Math.sin((i+t)*.4)+.08*Math.sin((i+t)*1.7);
                data[0]=samples[samples.length-1];
            }
            if(Ink.active(c) && c.kind.equals("cpu")){Ink.monitor(g,w,h,data,samples);return;}
            String[] names={all?Ui.t("İşlemci"):Ui.t("İşlemci yükü"),Ui.t("Bellek"),diskHeading(drive,all)};
            if(all){
                for(int i=0;i<3;i++){
                    int y=i*(h/3);g.setColor(white);
                    double share=i==2?diskShare(data[5],data[6],true):data[i];
                    g.drawString(i==2&&measured[0]&&share<0?Ui.t("Disk okunamadı"):names[i],0,y+18);
                    g.setColor(tones[i]);String value=percent(share);
                    g.drawString(value,w-g.getFontMetrics().stringWidth(value),y+18);bar(g,y+29,w,share,tones[i]);
                }
            }else{
                g.setColor(white);g.setFont(font(16));g.drawString(names[index],0,21);g.setColor(tones[index]);g.setFont(font(27));
                double share=index==2?diskShare(data[5],data[6],false):data[index];
                String current=percent(share);
                g.drawString(current,w-g.getFontMetrics().stringWidth(current),25);
                if(index==0){
                    for(int i=0;i<samples.length;i++){
                        if(samples[i]<0)continue;
                        double bh=Math.max(2,samples[i]*(h-45));
                        Color tone=i==samples.length-1?green:samples[i]>.85?coral:blue;
                        g.setPaint(new GradientPaint(0,h-4,tone.darker(),0,(float)(h-bh-4),tone));
                        g.fill(new RoundRectangle2D.Double(i*(w/40.),h-bh-4,5.5,bh,5,5));
                    }
                }else{
                    String value=index==2?driveStatus(share,data[5],measured[0]):
                        share<0?Ui.t("Ölçüm bekleniyor"):capacityText(data[3],data[4]);
                    int size=28;
                    while(size>14&&g.getFontMetrics(font(size)).stringWidth(value)>w-4)size--;
                    label(g,value,w/2,64,size,white);
                    if(share>=0)label(g,index==2?String.format(Ui.format(),Ui.t("Toplam %.1f GiB"),data[6]):Ui.t("Kullanılan / Toplam"),w/2,97,13,faint);
                    bar(g,h-21,w,share,tones[index]);
                }
            }
        });
        c.add(chart);
        MetricHub.shared.watch(c,new MetricHub.Target(){
            public void measured(double[] data){
                measured[0]=true;state[0]=data;append(samples,data[0]);
                if(all||index==2)chart.setToolTipText(data[2]>=0&&drive.equals("Disk")?Ui.t("Tek sürücü ölçüldü"):null);
                c.repaint();
            }
            public void reset(){
                measured[0]=false;chart.setToolTipText(null);
                state[0]=new double[]{-1,-1,-1,-1,-1,-1,-1};Arrays.fill(samples,-1);c.repaint();
            }
        });
    }
    private static void water(Card c){
        JLabel title=text("",16,white);int[] n={0},target={0};
        class Pour{
            int previous;long start;
            final javax.swing.Timer animation=c.tick(16,this::advance);
            Pour(){c.running(animation,false);}
            void advance(){if(Ink.reduced||System.nanoTime()-start>=440_000_000L)c.running(animation,false);c.repaint();}
            void begin(int value){
                if(Ink.reduced||value==n[0])return;
                start=System.nanoTime();previous=value;c.running(animation,true);
            }
            double displayed(){
                double f=Math.min(1,Math.max(0,(System.nanoTime()-start)/440_000_000.));
                return start==0||Ink.reduced?n[0]:previous+(n[0]-previous)*(.5-.5*Math.cos(Math.PI*f));
            }
        }
        Pour pour=new Pour();
        Runnable update=()->{
            n[0]=c.preview?5:c.get("day","").equals(LocalDate.now().toString())?Math.max(0,c.number("cups",0)):0;
            target[0]=Math.max(1,Math.min(40,c.number("goal",8)));title.setText("Bugün  ·  "+n[0]+" / "+target[0]+" bardak");c.repaint();
        };
        c.top(row(title,button("Hedef",()->{
            String value=c.ask("Günlük bardak hedefi (1–40)",""+target[0]);if(value==null)return;
            try{int i=Integer.parseInt(value);if(i<1||i>40)throw new NumberFormatException();c.put("goal",""+i);update.run();}
            catch(NumberFormatException ex){c.error("1 ile 40 arasında tam sayı gir.");}
        })));
        c.add(art((g,w,h)->{
            int cols=Math.min(12,target[0]),rows=(target[0]+cols-1)/cols;
            double cw=w/(double)cols,ch=h/(double)rows,level=pour.displayed();
            double phase=c.preview?Ink.demoTime(c)/630.:(level-n[0])*3;
            for(int i=0;i<target[0];i++){
                double x=i%cols*cw+3,y=i/cols*ch+2,a=cw-6,b=ch-4,r=Math.min(14,b*.45);
                Shape glass=new RoundRectangle2D.Double(x,y,a,b,r,r);
                g.setColor(new Color(120,180,239,22));g.fill(glass);
                double amount=Math.max(0,Math.min(1,level-i));
                if(amount>0){
                    double top=y+b*(1-.89*amount);
                    Graphics2D liquid=(Graphics2D)g.create();liquid.clip(glass);
                    for(int j=0;j<2;j++){
                        double wave=Math.min(5,b*.09)*Math.sin(i*.9+phase+j*2);
                        Path2D path=new Path2D.Double();path.moveTo(x,y+b);path.lineTo(x,top+wave);
                        path.curveTo(x+a*.33,top+wave*1.4,x+a*.67,top-wave*1.4,x+a,top-wave);path.lineTo(x+a,y+b);path.closePath();
                        liquid.setPaint(new GradientPaint(0,(float)top,j==0?new Color(0x4484b0):new Color(0x84f0ea),0,(float)(y+b),new Color(0x3467cb)));
                        liquid.fill(path);
                    }
                    liquid.dispose();
                }
                g.setColor(new Color(159,227,255,93));g.draw(glass);
            }
        }));
        JPanel actions=grid(1,2);
        for(int step:new int[]{-1,1})actions.add(button(step<0?"− Geri al":"+ Bardak",()->{
            if(c.preview)return;update.run();int previous=n[0];c.data.setProperty("day",LocalDate.now().toString());
            c.data.setProperty("cups",""+Math.min(999,Math.max(0,n[0]+step)));c.changed.run();update.run();pour.begin(previous);
        }));
        c.foot(actions);update.run();c.tick(30000,update);
    }
    static double moonPhase(Instant instant){
        double cycles=(instant.getEpochSecond()-947182440.0)/86400/29.530588853;
        return cycles-Math.floor(cycles);
    }
    private static void moon(Card c){
        int[] offset={0};
        c.add(art((g,w,h)->{
            double phase=moonPhase(Instant.now().plusSeconds(offset[0]*86400L));
            double k=Math.cos(phase*2*Math.PI);int x=58,y=h/2,r=47;
            g.setColor(new Color(34,39,68));g.fillOval(x-r,y-r,2*r,2*r);g.setColor(new Color(251,239,200));
            Path2D light=new Path2D.Double();
            double side=phase<.5?1:-1;
            light.moveTo(x,y-r);
            for(int i=1;i<=96;i++){
                double a=Math.PI*i/96;
                light.lineTo(x+side*r*Math.sin(a),y-r*Math.cos(a));
            }
            for(int i=96;i>=0;i--){
                double a=Math.PI*i/96;
                light.lineTo(x+side*k*r*Math.sin(a),y-r*Math.cos(a));
            }
            light.closePath();
            g.setPaint(new RadialGradientPaint(x-15,y-19,84,new float[]{0,1},new Color[]{new Color(0xfff5dc),new Color(0xd7b79a)}));
            g.fill(light);
            label(g,"%"+Math.round((1-k)*50)+" aydınlık",218,33,20,white);
            label(g,(phase<.5?"Büyüyen":"Küçülen")+" Ay · Yaklaşık",218,61,13,faint);
            label(g,ToolTime.day.format(LocalDate.now().plusDays(offset[0])),218,85,13,blue);
        }));
        c.foot(grid(1,3,button("‹ Dün",()->{offset[0]--;c.repaint();}),button("Bugün",()->{offset[0]=0;c.repaint();}),
            button("Yarın ›",()->{offset[0]++;c.repaint();})));c.tick(60000,c::repaint);
    }
    private static void animate(Card c){
        boolean breath=c.kind.equals("breathe"),cube=c.kind.equals("cube");
        boolean[] active={!breath&&!c.preview};long[] started={System.nanoTime()};double[] base={c.preview?1.4:0};
        javax.swing.Timer animation=c.frames(breath);c.running(animation,active[0]);
        JButton go=button(active[0]?"Duraklat":"Başlat",()->{});
        go.addActionListener(e->{
            if(active[0])base[0]=breath?0:base[0]+(System.nanoTime()-started[0])/1e9;
            started[0]=System.nanoTime();active[0]=!active[0];c.running(animation,active[0]);go.setText(active[0]?(breath?"Bitir":"Duraklat"):"Başlat");c.repaint();
        });
        c.foot(row(text(breath?"4 sn al  ·  6 sn ver":Tools.name(c.kind),14,faint),go));
        c.add(art((g,w,h)->{
            double t=base[0]+(active[0]?(System.nanoTime()-started[0])/1e9:Ink.demoTime(c)/1000.);
            if(Ink.reduced&&!breath)t=1.4;
            if(breath){
                double p=t%10;
                double amount=.5-.5*Math.cos(Math.PI*(p<4?p/4:(10-p)/6));
                double r=Ink.reduced?39:26+25*amount;
                for(int i=0;i<6;i++){
                    double angle=i*Math.PI/3+(Ink.reduced?0:t/4);
                    double x=w*.5+Math.cos(angle)*r*.43,y=h*.5+Math.sin(angle)*r*.43;
                    var petal=new Ellipse2D.Double(x-r*2/3,y-r*2/3,r*4/3,r*4/3);
                    g.setPaint(new GradientPaint((float)(x-r),(float)y,new Color(55,222,199,116),(float)(x+r),(float)y,new Color(88,179,255,50)));
                    g.fill(petal);g.setColor(new Color(182,255,251,84));g.draw(petal);
                }
                label(g,!active[0]&&Ink.demoTime(c)==0?"Nefes":p<4?"Al":"Ver",w/2,h/2,16,white);
                if(active[0])label(g,""+(int)Math.ceil((p<4?4:10)-p),w-40,h/2,31,blue);
            }else if(cube){
                double a=t*.75,b=t*.43;double[] X=new double[8],Y=new double[8];
                for(int i=0;i<8;i++){
                    int x=(i&1)*2-1,y=(i&2)-1,z=(i&4)/2-1;
                    double u=Math.cos(a)*x-Math.sin(a)*z,v=Math.sin(a)*x+Math.cos(a)*z;
                    double f=164/(6+Math.sin(b)*y+Math.cos(b)*v);
                    X[i]=w*.5+u*f;Y[i]=h*.5+(Math.cos(b)*y-Math.sin(b)*v)*f;
                }
                g.setStroke(new BasicStroke(2));g.setPaint(new GradientPaint(w/2-50,0,green,w/2+50,h,violet));
                for(int i=0;i<8;i++)for(int step:new int[]{1,2,4})if((i&step)==0)
                    g.draw(new Line2D.Double(X[i],Y[i],X[i+step],Y[i+step]));
            }else{
                for(int i=1;i<=145;i++){
                    double z=1-((i*.618+t*.135)%1),r=.7+2.7*(1-z);
                    double x=w*.5+w*.46*Math.sin(i*4.46)/(z*3),y=h*.5+h*.48*Math.cos(i*8.91)/(z*3);
                    if(x<0||x>w||y<0||y>h)continue;
                    g.setColor(i%3==0?blue:i%5==0?violet:white);g.fill(new Ellipse2D.Double(x,y,r,r));
                }
            }
        }));
    }
}
