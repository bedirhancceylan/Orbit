package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.io.File;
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
        if(pct<0)return;
        g.setColor(tint);g.fillRoundRect(0,y,(int)(Math.min(pct,1)*w),9,9,9);
    }
    static double[] sample(String kind){
        double[] out={-1,-1,-1,-1,-1,-1,-1};
        if(!kind.equals("disks")&&ManagementFactory.getOperatingSystemMXBean() instanceof com.sun.management.OperatingSystemMXBean bean){
            if(!kind.equals("ram"))out[0]=bean.getCpuLoad();
            if(!kind.equals("cpu")){
                long total=bean.getTotalMemorySize(),free=bean.getFreeMemorySize();
                if(total>0&&free>=0){out[1]=1-(double)free/total;out[3]=(total-free)/1073741824.0;out[4]=total/1073741824.0;}
            }
        }
        if(kind.equals("disks")||kind.equals("system")){
            File drive=new File(System.getProperty("java.home")).toPath().toAbsolutePath().getRoot().toFile();
            long total=drive.getTotalSpace(),free=drive.getFreeSpace();
            if(total>0){out[2]=1-(double)free/total;out[5]=free/1073741824.0;out[6]=total/1073741824.0;}
        }
        return out;
    }
    private static String percent(double ratio){return ratio>=0?"%"+Math.round(ratio*100):"—";}
    private static void monitor(Card c){
        boolean all=c.kind.equals("system");
        int index=switch(c.kind){case "ram"->1;case "disks"->2;default->0;};
        String[] names={"İşlemci","Bellek","Orbit’in bulunduğu disk"};Color[] tones={blue,green,violet};
        double[][] state={c.preview?new double[]{0.38,0.61,0.72,9.8,16,143.2,512}:new double[]{-1,-1,-1,-1,-1,-1,-1}};
        double[] samples=new double[40];Arrays.fill(samples,-1);
        if(c.preview)for(int i=0;i<40;i++)samples[i]=0.4+0.22*Math.sin(i*0.4)+0.08*Math.sin(i*1.7);
        c.add(art((g,w,h)->{
            double[] data=state[0];g.setFont(font(14));
            if(c.preview && index==0 && !all && Ink.demoTime(c)>0){
                double t=Ink.demoTime(c)/1200.;
                for(int i=0;i<samples.length;i++)samples[i]=.4+.22*Math.sin((i+t)*.4)+.08*Math.sin((i+t)*1.7);
                data[0]=samples[samples.length-1];
            }
            if(Ink.active(c) && c.kind.equals("cpu")){Ink.monitor(g,w,h,data,samples);return;}
            if(all){
                for(int i=0;i<3;i++){
                    int y=i*(h/3);g.setColor(white);g.drawString(names[i],0,y+18);
                    g.setColor(tones[i]);g.drawString(percent(data[i]),w-45,y+18);bar(g,y+29,w,data[i],tones[i]);
                }
            }else{
                g.setColor(faint);g.drawString(names[index],0,18);g.setColor(tones[index]);g.setFont(font(24));
                g.drawString(percent(data[index]),w-80,22);
                if(index==0){
                    for(int i=0;i<samples.length;i++){
                        double bh=Math.max(3,samples[i]*(h-45));g.setColor(samples[i]<0?new Color(255,255,255,48):samples[i]>.85?coral:blue);
                        g.fill(new RoundRectangle2D.Double(i*(w/40.),h-bh-4,5,bh,5,5));
                    }
                }else{
                    double used=index==1?data[3]:data[6]-data[5];
                    label(g,data[index]<0?"Ölçüm bekleniyor":String.format(tr,"%.1f / %.1f GiB",used,data[2*index+2]),w/2,64,25,white);
                    label(g,"Kullanılan / Toplam",w/2,97,13,faint);
                    bar(g,h-21,w,data[index],tones[index]);
                }
            }
        }));
        c.tick(index==2?10000:all?2500:1500,()->{
            String source=Ink.active(c) && c.kind.equals("cpu")?"ink":c.kind;
            c.async(()->sample(source),data->{
            state[0]=data;System.arraycopy(samples,1,samples,0,samples.length-1);samples[samples.length-1]=data[0];c.repaint();
        },()->{Arrays.fill(state[0],-1);Arrays.fill(samples,-1);c.repaint();});});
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
