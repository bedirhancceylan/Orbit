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
        double width=pct*w;
        g.setPaint(new GradientPaint(0,y,tint.darker(),(float)width,y,tint));
        g.fill(new RoundRectangle2D.Double(0,y,width,9,9,9));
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
    /** The counter of the system tells the load since it was asked before. The first answer
     * covers no time and says 0 %, one after a long pause covers the whole pause. */
    static final class Load{
        private static final long PAUSE=10_000_000_000L;
        private long last;
        private boolean begun;
        synchronized double read(java.util.function.DoubleSupplier counter,java.util.function.LongSupplier nanos,Runnable wait){
            if(!begun||nanos.getAsLong()-last>PAUSE){counter.getAsDouble();wait.run();}
            begun=true;double load=counter.getAsDouble();last=nanos.getAsLong();return load;
        }
    }
    private static final Metrics local=new Metrics(){
        private final Load load=new Load();
        private com.sun.management.OperatingSystemMXBean os(){
            return (com.sun.management.OperatingSystemMXBean)ManagementFactory.getOperatingSystemMXBean();
        }
        public double cpu(){
            // Runs beside the event thread, the card says that it is waiting.
            return load.read(()->os().getCpuLoad(),System::nanoTime,()->{
                try{Thread.sleep(600);}catch(InterruptedException stopped){Thread.currentThread().interrupt();}
            });
        }
        public Capacity memory(){
            var bean=os();
            return new Capacity(bean.getTotalMemorySize(),bean.getFreeMemorySize());
        }
        public Capacity disk(){
            if(Drive.root==null)return new Capacity(-1,-1);
            try{
                var store=Files.getFileStore(Drive.root);
                return new Capacity(store.getTotalSpace(),store.getUnallocatedSpace());
            }catch(AccessDeniedException forbidden){throw new SecurityException(forbidden);}
            catch(IOException unavailable){return new Capacity(-1,-1);}
        }
    };
    static double[] sample(String kind){return sample(kind,local);}
    static double[] sample(String kind,Metrics source){
        // Entry 7 carries permission failure bits, distinct from an unavailable sample.
        double[] out={-1,-1,-1,-1,-1,-1,-1,0};
        if(!kind.equals("disks")&&!kind.equals("ram"))try{
            double n=source.cpu();
            if(n>=0&&n<=1)out[0]=n;
        }catch(SecurityException denied){out[7]+=1;}
        catch(RuntimeException|LinkageError unavailable){/* unsupported counter */}
        if(!kind.equals("disks")&&!kind.equals("cpu"))try{
            Capacity m=source.memory();
            if(m.valid()){
                out[1]=m.used();out[3]=(m.total-m.free)/1073741824.0;out[4]=m.total/1073741824.0;
            }
        }catch(SecurityException denied){out[7]+=2;}
        catch(RuntimeException|LinkageError unavailable){/* unsupported memory source */}
        if(kind.equals("disks")||kind.equals("system"))try{
            Capacity d=source.disk();
            if(d.valid()){
                out[2]=d.used();out[5]=d.free/1073741824.0;out[6]=d.total/1073741824.0;
            }
        }catch(SecurityException denied){out[7]+=4;}
        catch(RuntimeException unavailable){/* unavailable drive */}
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
    static boolean denied(double[] data,int index){return data.length>7&&(((int)data[7]>>index)&1)==1;}
    static String unavailable(double[] data,int index,boolean attempted){
        if(!attempted)return Ui.t("Ölçüm bekleniyor");
        if(denied(data,index))return Ui.t("Erişim izni yok");
        return Ui.t(index==2?"Disk okunamadı":"Ölçüm alınamadı");
    }
    private static void monitor(Card c){
        monitor(c,c.preview?"Disk C:":c.kind.equals("system")||c.kind.equals("disks")?Drive.label():"Disk");
    }
    static void monitor(Card c,String drive){
        boolean all=c.kind.equals("system");
        int index=switch(c.kind){case "ram"->1;case "disks"->2;default->0;};
        Color[] tones={blue,violet,green};
        boolean[] measured={c.preview};
        double[][] state={c.preview?new double[]{0.38,9.8/16,0.75,9.8,16,128,512}:new double[]{-1,-1,-1,-1,-1,-1,-1}};
        double[] samples=history(c.preview,state[0][0]);
        double[][] previous={state[0]};
        var change=ResultMotion.of(c);
        var chart=art((g,w,h)->{
            double step=change.fraction();
            double[] data=state[0];g.setFont(font(14).deriveFont(Font.BOLD));
            if(Ink.active(c)&&c.kind.equals("cpu")){
                Ink.monitor(g,w,h,data,samples,step,previous[0][1],measured[0]);
                if(data[0]<0)label(g,unavailable(data,0,measured[0]),w-88,30,13,faint);
                return;
            }
            String[] names={all?Ui.t("İşlemci"):Ui.t("İşlemci yükü"),Ui.t("Bellek"),diskHeading(drive,all)};
            if(all){
                for(int i=0;i<3;i++){
                    int y=i*(h/3);g.setColor(white);
                    double share=i==2?diskShare(data[5],data[6],true):data[i];
                    g.drawString(names[i],0,y+18);
                    g.setColor(tones[i]);String value=share<0&&(measured[0]||i==0)?unavailable(data,i,measured[0]):percent(share);
                    g.setFont(font(14).deriveFont(Font.BOLD));
                    g.drawString(value,w-g.getFontMetrics().stringWidth(value),y+18);bar(g,y+29,w,ResultMotion.between(previous[0][i],share,step),tones[i]);
                }
            }else{
                g.setColor(white);g.setFont(font(16));g.drawString(names[index],0,21);g.setColor(tones[index]);g.setFont(font(27));
                double share=index==2?diskShare(data[5],data[6],false):data[index];
                String current=percent(share);
                g.drawString(current,w-g.getFontMetrics().stringWidth(current),25);
                if(index==0){
                    if(data[0]<0)label(g,unavailable(data,0,measured[0]),w/2,45,14,faint);
                    for(int i=0;i<samples.length;i++){
                        if(samples[i]<0)continue;
                        double bh=Math.max(2,samples[i]*(h-45));
                        Color tone=i==samples.length-1?green:samples[i]>.85?coral:blue;
                        g.setPaint(new GradientPaint(0,h-4,tone.darker(),0,(float)(h-bh-4),tone));
                        g.fill(new RoundRectangle2D.Double((i+1-step)*(w/40.),h-bh-4,5.5,bh,5,5));
                    }
                }else{
                    String value=share<0?unavailable(data,index,measured[0]):index==2?
                        driveStatus(share,data[5],true):capacityText(data[3],data[4]);
                    int size=28;
                    while(size>14&&g.getFontMetrics(font(size)).stringWidth(value)>w-4)size--;
                    label(g,value,w/2,64,size,white);
                    if(share>=0)label(g,index==2?String.format(Ui.format(),Ui.t("Toplam %.1f GiB"),data[6]):Ui.t("Kullanılan / Toplam"),w/2,97,13,faint);
                    double before=index==2?diskShare(previous[0][5],previous[0][6],false):previous[0][1];
                    bar(g,h-21,w,ResultMotion.between(before,share,step),tones[index]);
                }
            }
        });
        c.add(chart);
        MetricHub.shared.watch(c,new MetricHub.Target(){
            public void measured(double[] data){
                previous[0]=state[0];state[0]=data;
                if(denied(data,0))Arrays.fill(samples,-1);else append(samples,data[0]);
                boolean adjacent=measured[0]&&(index==0&&data[0]>=0&&previous[0][0]>=0);
                boolean modified=false;
                for(int i=0;i<3;i++)if((i==index||all)&&previous[0][i]>=0&&data[i]>=0&&data[i]!=previous[0][i])modified=true;
                if(adjacent||modified)change.start();else change.stop();
                measured[0]=true;
                if(all||index==2)chart.setToolTipText(data[2]>=0&&drive.equals("Disk")?Ui.t("Tek sürücü ölçüldü"):null);
                c.repaint();
            }
            public void reset(){
                change.stop();measured[0]=false;chart.setToolTipText(null);
                state[0]=new double[]{-1,-1,-1,-1,-1,-1,-1};Arrays.fill(samples,-1);c.repaint();
            }
        });
    }
    private static void water(Card c){
        JLabel title=text("",16,white);int[] n={0},target={0};
        var pour=ResultMotion.of(c);
        double[] prior={0};
        Runnable update=()->{
            n[0]=c.preview?5:c.get("day","").equals(LocalDate.now(Tools.time).toString())?Math.max(0,c.number("cups",0)):0;
            target[0]=Math.max(1,Math.min(40,c.number("goal",8)));title.setText(Ui.t("Bugün  ·  ")+n[0]+" / "+target[0]+Ui.t(" bardak"));c.repaint();
        };
        Ui.on(c,update);
        c.top(c.preview?title:row(title,button("Hedef",()->{
            var glasses=input(""+target[0],"Bardak");glasses.setFont(font(18));glasses.setHorizontalAlignment(SwingConstants.CENTER);
            CardSheet.form(c,"Günlük hedef",glasses,"1 ile 40 bardak arasında","Kaydet",glasses,()->{
                int goal;try{goal=Integer.parseInt(glasses.getText().strip());}catch(NumberFormatException ex){goal=0;}
                if(goal<1||goal>40)return "1 ile 40 arasında tam sayı gir.";
                c.put("goal",""+goal);update.run();return null;
            });
        })));
        c.add(art((g,w,h)->{
            int cols=Math.min(12,target[0]),rows=(target[0]+cols-1)/cols;
            double cw=w/(double)cols,ch=h/(double)rows,level=ResultMotion.between(prior[0],n[0],pour.fraction());
            double phase=c.preview?Ink.demoTime(c)/630.:(level-n[0])*3;
            for(int i=0;i<target[0];i++){
                double b=ch-4,a=Math.min(cw-7,Math.max(11,b*.68)),x=i%cols*cw+(cw-a)/2,y=i/cols*ch+2;
                Path2D glass=new Path2D.Double();
                glass.moveTo(x,y);glass.lineTo(x+a,y);glass.lineTo(x+a*.87,y+b-2);
                glass.quadTo(x+a*.86,y+b,x+a*.78,y+b);glass.lineTo(x+a*.22,y+b);
                glass.quadTo(x+a*.14,y+b,x+a*.13,y+b-2);glass.closePath();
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
                g.setColor(new Color(159,227,255,150));g.draw(glass);
            }
        }));
        JPanel actions=grid(1,2);
        for(int step:new int[]{-1,1})actions.add(button(step<0?"− Geri al":"+ Bardak",()->{
            if(c.preview)return;update.run();int previous=n[0];c.data.setProperty("day",LocalDate.now(Tools.time).toString());
            c.data.setProperty("cups",""+Math.min(999,Math.max(0,n[0]+step)));c.changed.run();update.run();
            if(previous!=n[0]){
                prior[0]=ResultMotion.between(prior[0],previous,pour.fraction());pour.start();
            }
        }));
        CardStyle.accent((JButton)actions.getComponent(1),blue);
        if(!c.preview)c.foot(actions);update.run();c.tick(30000,update);
    }
    static double moonPhase(Instant instant){
        double cycles=(instant.getEpochSecond()-947182440.0)/86400/29.530588853;
        return cycles-Math.floor(cycles);
    }
    static Instant moonDay(ZonedDateTime now,int relative){return now.plusDays(relative).toInstant();}
    private static int distance(LocalDate today,LocalDate day){return day==null?0:(int)java.time.temporal.ChronoUnit.DAYS.between(today,day);}
    /** The middle of the room beside the moon. */
    private static final int MOON=199;
    private static String lit(double phase){return Ui.percent(Math.round((1-Math.cos(phase*2*Math.PI))*50))+Ui.t(" aydınlık");}
    private static String stage(double phase){return (phase<.5?Ui.t("Büyüyen"):Ui.t("Küçülen"))+Ui.t(" Ay · Yaklaşık");}
    private static void moon(Card c){
        // A chosen day stays when midnight passes. Without one the card follows the calendar.
        LocalDate[] day={null},prior={null};
        var phaseShift=ResultMotion.of(c);Runnable[] shown={()->{}};
        java.util.function.Consumer<LocalDate> move=next->{
            var to=next.equals(LocalDate.now(Tools.time))?null:next;
            if(java.util.Objects.equals(day[0],to))return;
            prior[0]=day[0];day[0]=to;shown[0].run();phaseShift.start();c.repaint();
        };
        java.util.function.IntConsumer step=days->move.accept((day[0]==null?LocalDate.now(Tools.time):day[0]).plusDays(days));
        var sky=art((g,w,h)->{
            var now=c.preview?Example.NOW:ZonedDateTime.now(Tools.time);
            var today=now.toLocalDate();int offset=distance(today,day[0]);double target=moonPhase(moonDay(now,offset));
            double phase=target;
            if(phaseShift.running()){
                double from=moonPhase(moonDay(now,distance(today,prior[0])));
                double distance=Math.IEEEremainder(target-from,1);
                phase=target-distance*phaseShift.rest();
                phase-=Math.floor(phase);
            }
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
            var texture=(Graphics2D)g.create();texture.clip(light);
            texture.setColor(new Color(135,109,72,31));
            for(int i=1;i<37;i++){
                double crater=2.5+6*Math.pow(Math.sin(i*4.7),4);
                texture.fill(new Ellipse2D.Double(x+Math.cos(i*19.3)*i*1.2-crater/2,
                    y+Math.sin(i*19.3)*i*1.2-crater/2,crater,crater));
            }
            texture.dispose();
            label(g,lit(target),MOON,37,22,white);label(g,stage(target),MOON,63,13,faint);
            label(g,Ui.shortDate(today.plusDays(offset)),MOON,91,14,blue);
        });
        // The arrows stand on both sides of the date that they change. The way back is only there on another day.
        var arrows=new JButton[2];
        var back=today(()->{move.accept(LocalDate.now(Tools.time));arrows[1].requestFocusInWindow();});
        var place=new JPanel(null){
            @Override public void doLayout(){
                for(int i=0;i<2;i++)arrows[i].setBounds(MOON+i*124-76,77,28,28);
                int wide=back.getPreferredSize().width;back.setBounds(MOON-wide/2,107,wide,28);sky.setBounds(0,0,getWidth(),getHeight());
            }
        };
        place.setOpaque(false);
        for(int i=0;i<2;i++){
            int way=2*i-1;
            arrows[i]=small(way<0?"Önceki":"Sonraki",way<0?"Önceki gün":"Sonraki gün",()->{if(!c.preview)step.accept(way);});arrows[i].setForeground(white);place.add(arrows[i]);
        }
        place.add(back);place.add(sky);c.add(place);back.setVisible(false);shown[0]=()->back.setVisible(day[0]!=null);
        c.speak(()->{
            var now=c.preview?Example.NOW:ZonedDateTime.now(Tools.time);int offset=distance(now.toLocalDate(),day[0]);double phase=moonPhase(moonDay(now,offset));
            return Tools.name(c.kind)+", "+lit(phase)+", "+stage(phase)+", "+Ui.date(now.toLocalDate().plusDays(offset));
        });
        c.tick(60000,()->{shown[0].run();c.repaint();});
    }
    private static final String MOTION="orbit.motion";
    static final class Motion {
        private final Card card;
        private final javax.swing.Timer timer;
        private final JLabel title;
        private final JButton toggle;
        private final boolean breath;
        boolean requested,advancing,away;
        private String said;
        private double held;
        private long started;
        Motion(Card c,boolean isBreath){
            card=c;breath=isBreath;requested=!breath;timer=c.frames(breath);
            // A scene rests while nobody can see it and goes on from there. An exercise keeps its time.
            away=!breath&&!card.isShowing();
            if(!breath)card.addHierarchyListener(e->{
                if(away!=card.isShowing())return;
                if(away)started=System.nanoTime();else held=time();
                away=!away;
            });
            title=text("",14,faint);toggle=button("",this::toggle);
            card.foot(row(title,toggle));
            if(breath)CardStyle.accent(toggle,green);
            card.putClientProperty(MOTION,this);Ui.on(card,this::sync);
            sync();
        }
        double time(){
            if(card.preview)return 1.4+Ink.demoTime(card)/1000.;
            return held+(advancing&&!away?(System.nanoTime()-started)/1e9:0);
        }
        /** The step of the breath for whoever cannot see the circle. The keyboard rests on this button. */
        void say(double time){
            String step=advancing?breathPhase(time)+" "+(time%10<4?4:6)+(Ui.en()?" s":" sn"):"";
            if(step.equals(said))return;
            said=step;card.speak(()->Ui.t("Nefes")+(said.isEmpty()?"":", "+said));
            toggle.getAccessibleContext().setAccessibleName(step.isEmpty()?null:toggle.getText()+", "+step);
        }
        void toggle(){
            if(card.preview||card.closed()||!breath&&Ink.reduced)return;
            requested=!requested;sync();
        }
        void sync(){
            boolean run=requested&&(breath||!Ink.reduced)&&!card.preview;
            if(run!=advancing){
                held=breath&&!run?0:time();
                started=System.nanoTime();advancing=run;
                card.running(timer,run);
            }else if(!run)card.running(timer,false);
            toggle.setText(requested?(breath?Ui.t("Bitir"):Ui.t("Duraklat")):Ui.t("Başlat"));
            toggle.setVisible(breath||!Ink.reduced);
            title.setText(breath?Ui.t("Nefes"):Ink.reduced?Ui.t("Hareket azaltıldı"):Tools.name(card.kind));
            card.revalidate();card.repaint();
        }
    }
    static Motion motion(JComponent card){
        return card.getClientProperty(MOTION) instanceof Motion m ? m:null;
    }
    static String motionLabel(JComponent card){
        Motion m=motion(card);
        return m==null||m.breath||Ink.reduced?null:m.requested?Ui.t("Hareketi durdur"):Ui.t("Hareketi sürdür");
    }
    static int breathSeconds(double elapsed){
        double position=elapsed%10;
        return (int)Math.ceil((position<4?4:10)-position);
    }
    static String breathPhase(double elapsed){return elapsed%10<4?Ui.t("Al"):Ui.t("Ver");}
    static void breathing(Graphics2D g,int w,int h,double time,boolean active){
        double p=time%10;
        double expansion=!active||Ink.reduced?1:.5-.5*Math.cos(Math.PI*(p<4?p/4:(10-p)/6));
        int x=w/4,y=h/2;
        double radius=Math.min(55,h*.44)*(.70+.30*expansion);
        var outline=new Ellipse2D.Double(x-radius,y-radius,2*radius,2*radius);
        g.setPaint(new RadialGradientPaint(x,y,(float)radius,new float[]{0,.67f,1},
            new Color[]{new Color(14,42,49,15),new Color(29,116,134,52),new Color(88,212,211,109)}));
        g.fill(outline);
        g.setPaint(new GradientPaint(x-32,y+48,new Color(0x457dd4),x+32,y-48,new Color(0x8cf2c2)));
        g.setStroke(new BasicStroke(8f));g.draw(outline);
        g.setStroke(new BasicStroke(1.2f));g.setColor(new Color(222,255,251,130));
        g.draw(new Ellipse2D.Double(x-radius+4,y-radius+4,2*radius-8,2*radius-8));
        if(active)label(g,Integer.toString(breathSeconds(time)),x,y,32,white);
        for(int i=0;i<2;i++){
            boolean selected=!active||i==(p<4?0:1);
            int baseline=y+(i==0?-13:33),left=w/2+6;
            g.setColor(selected?(i==0?green:blue):faint);g.setFont(font(28));
            g.drawString((i==0?"4":"6")+(Ui.en()?" s":" sn"),left,baseline);
            g.setColor(selected?white:faint);g.setFont(font(16));g.drawString(Ui.t(i==0?"Al":"Ver"),left+79,baseline-1);
        }
    }
    // Perspective projection of all eight vertices, with the eye at z=-6.
    // sqrt(3)/sqrt(36-3) is the maximum projected radius before scaling.
    static void project(int w,int h,double a,double b,double[] x,double[] y){
        double size=Math.min(w,h)*1.42;
        double ca=Math.cos(a),sa=Math.sin(a),cb=Math.cos(b),sb=Math.sin(b);
        for(int i=0;i<8;i++){
            int u=(i&1)*2-1,v=(i&2)-1,z=(i&4)/2-1;
            double right=ca*u-sa*z,back=sa*u+ca*z;
            double f=size/(6+sb*v+cb*back);
            x[i]=w*.5+right*f;y[i]=h*.5+(cb*v-sb*back)*f;
        }
    }
    static void cube(Graphics2D g,int w,int h,double time){
        double a=time*.75,b=time*.43;
        double[] x=new double[8],y=new double[8];
        project(w,h,a,b,x,y);
        double[] nz={Math.sin(a)*Math.cos(b),Math.sin(b),Math.cos(a)*Math.cos(b)};
        var edge=new Line2D.Double();
        for(int pass=0;pass<2;pass++){
            g.setStroke(new BasicStroke(pass==0?1.3f:2.8f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
            g.setPaint(pass==0?new Color(127,158,208,133):new GradientPaint(w/2-55,14,green,w/2+55,h-14,violet));
            for(int vertex=0;vertex<8;vertex++)for(int axis=0;axis<3;axis++){
                int bit=1<<axis;if((vertex&bit)!=0)continue;
                boolean front=false;
                for(int j=0;j<3;j++)if(j!=axis){
                    double facing=nz[j]*((vertex&(1<<j))==0?-1:1);
                    if(facing< -1./6)front=true;
                }
                if(front==(pass==1)){
                    edge.setLine(x[vertex],y[vertex],x[vertex+bit],y[vertex+bit]);g.draw(edge);
                }
            }
        }
    }
    static void stars(Graphics2D g,int w,int h,double time,double highlight){
        var point=new Ellipse2D.Double();
        for(int layer=0;layer<2;layer++)for(int i=1;i<=(layer==0?218:98);i++){
            double z=1-((i*.618+layer*.46+time*(layer==0?.026:.085))%1);
            double size=(layer==0?.7:1.2)+(layer==0?.9:2.6)*(1-z);
            double x=w*.5+w*.52*Math.sin(i*4.46+layer*1.32)/(z*2.46);
            double y=h*.5+h*.52*Math.cos(i*8.91+layer*2.73)/(z*2.46);
            if(x<0||x>w||y<0||y>h)continue;
            Color hue=i%3==0?blue:i%5==0?violet:white;
            double fade=Math.min(1,(1-z)*7)*Math.min(1,z*20);
            int alpha=(int)((layer==0?103+115*highlight:232)*fade);
            g.setColor(new Color(hue.getRed(),hue.getGreen(),hue.getBlue(),alpha));
            point.setFrame(x-size/2,y-size/2,size,size);
            g.fill(point);
        }
    }
    private static void animate(Card c){
        boolean breath=c.kind.equals("breathe"),cube=c.kind.equals("cube");
        Motion motion=new Motion(c,breath);
        c.add(art((g,w,h)->{
            double time=motion.time();
            if(breath){motion.say(time);breathing(g,w,h,time,motion.requested);}
            else if(cube)cube(g,w,h,time);
            else stars(g,w,h,time,0);
        }));
    }
}
