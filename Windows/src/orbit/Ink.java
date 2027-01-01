package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.util.List;
import java.util.Properties;
import java.util.stream.Stream;
import javax.swing.*;

/** A face is independent of the board's durable kind, UUID and geometry. */
final class Ink {
    static boolean reduced;
    static long demoTime(JComponent card) {
        return card.getClientProperty("ink.demo") instanceof Long ms ? ms:0;
    }
    static final String flag="orbit.ink";
    static final List<String> picks=List.of("ink.pomodoro","ink.timer","ink.music","ink.cpu","ink.tasks","ink.limits");
    static final List<String> catalog=Stream.concat(picks.stream(),Cards.list.stream()).toList();
    static final Color black=new Color(0x090b10),orange=new Color(0xff983f),lime=new Color(0xc4fa7c);
    static boolean pick(String key){return picks.contains(key);}
    static boolean supports(String kind){return pick("ink."+kind);}
    static String base(String key){return pick(key)?key.substring(4):key;}
    static boolean marked(Properties state){return "1".equals(state.getProperty(flag));}
    static String id(Board.Item item){return marked(item.content)&&supports(item.kind)?"ink."+item.kind:item.kind;}
    static String title(String key){return Ui.t(originalTitle(key));}
    static String originalTitle(String key){return key.equals("ink.cpu")?"CPU ve bellek":Cards.originalName(base(key));}
    static String label(String key){return title(key)+"   ·   Ink 01";}
    static Board.Item item(String key,Point point){
        var item=new Board.Item(base(key),point);
        if(pick(key))item.content.setProperty(flag,"1");
        return item;
    }
    static void apply(JComponent card,boolean enabled){
        card.putClientProperty(flag,enabled);
        card.repaint();
    }
    static boolean active(Component c){return c instanceof JComponent j && Boolean.TRUE.equals(j.getClientProperty(flag));}
    static void flower(Graphics2D g,int x,int y,double progress){
        Graphics2D petal=(Graphics2D)g.create();
        petal.translate(x,y);
        var origin=petal.getTransform();
        Path2D p=new Path2D.Double();
        p.moveTo(0,0);p.curveTo(26,-21,65,-20,100,-5);
        p.curveTo(74,-3,44,28,0,0);
        var edge=new Color(238,255,188,85);
        petal.setStroke(new BasicStroke(.82f));
        for(int j=0;j<7;j++){
            int n=18-j*2;
            double open=Math.max(0,Math.min(1,(progress-.066*(5-j))/.37));
            double radius=(55-j*7.15)*(.85+.15*progress)*(.93+.07*open);
            var fill=new GradientPaint(11,0,new Color(24,53,12,155),100,-5,new Color(155+13*j,219+5*j,61,140+j*14));
            for(int i=0;i<n;i++){
                petal.setTransform(origin);
                petal.rotate(i*2*Math.PI/n+2.39996*j+(1-open)*.75+.035*Math.sin(8*i+j));
                petal.scale(radius/100,radius*(19.0/n)/100);
                petal.setPaint(fill);petal.fill(p);
                petal.setColor(edge);petal.draw(p);petal.drawLine(11,0,100,-5);
            }
        }
        petal.setTransform(origin);
        var dot=new Ellipse2D.Double();
        Color shade=new Color(0x83b328),light=new Color(0xebff61);
        for(int i=0;i<38;i++){
            double a=i*2.39996,r=Math.sqrt(i/38.)*(6+4*progress);
            petal.setColor(i%3==0?shade:light);
            dot.setFrame(Math.cos(a)*r-1,Math.sin(a)*r-1,2,2);petal.fill(dot);
        }
        petal.dispose();
    }
    static double dialAngle(double left){return 2*Math.PI*Math.max(0,Math.min(1,left));}
    static int dialTick(double left){return (int)Math.round(dialAngle(left)*30/Math.PI);}
    static void dial(Graphics2D g,int x,int y,double left){
        Graphics2D d=(Graphics2D)g.create();d.translate(x,y);d.scale(.91,.91);
        int last=dialTick(left);
        var major=new BasicStroke(3,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND);
        var minor=new BasicStroke(2,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND);
        var inactive=new Color(0x404247);
        for(int i=0;i<60;i++){
            d.setStroke(i%5==0?major:minor);
            d.setColor(left>0&&i<=last?orange:inactive);
            d.drawLine(0,-54,0,i%5==0?-40:-46);
            d.rotate(Math.PI/30);
        }
        d.setColor(new Color(0x161719));d.fillOval(-30,-30,60,60);
        d.rotate(dialAngle(left));
        d.setColor(Color.WHITE);d.setStroke(new BasicStroke(2.5f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));d.draw(new Line2D.Float(0,10,0,-42));
        d.setColor(orange);d.fillOval(-5,-5,10,10);d.dispose();
    }
    /** The round label of a record and the dark part of it. They are filled and nothing is cut out with them,
     * because the edge of a clip is never smooth. */
    private static final Ellipse2D LABEL=new Ellipse2D.Double(-28,-28,56,56);
    private static final Area SHADE=new Area(new Arc2D.Double(-29,-2,69,54,0,180,Arc2D.PIE));
    static{SHADE.intersect(new Area(LABEL));}
    static void vinyl(Graphics2D g,BufferedImage cover,double angle){
        Graphics2D v=(Graphics2D)g.create();v.translate(74,88);v.rotate(angle);
        v.setColor(new Color(0x151619));v.fillOval(-61,-61,122,122);
        for(int r=29;r<=61;r+=2){
            v.setPaint(new GradientPaint(-r,-r,new Color(0x5c5e66),r,r,new Color(0x171719)));
            v.drawOval(-r,-r,r*2,r*2);
        }
        if(cover!=null){v.setPaint(new TexturePaint(cover,LABEL.getBounds2D()));v.fill(LABEL);}
        else {
            v.setPaint(new GradientPaint(0,-26,new Color(0xffbd82),0,24,new Color(0xc52019)));
            v.fill(LABEL);v.setColor(new Color(0xffebbb));v.fillOval(-10,-22,12,12);
            v.setColor(new Color(0x7e231b));v.fill(SHADE);
        }
        v.setColor(black);v.fillOval(-3,-3,6,6);v.dispose();
        Graphics2D arm=(Graphics2D)g.create();
        arm.setColor(new Color(0x84868a));arm.fillOval(123,23,16,16);
        arm.setColor(new Color(0xd4d6dd));arm.setStroke(new BasicStroke(3));
        arm.drawLine(131,31,131,90);arm.drawLine(131,90,110,117);
        arm.setColor(new Color(0xeb6159));arm.setStroke(new BasicStroke(7));arm.drawLine(112,115,105,124);arm.dispose();
    }
    // A sequence of real CPU samples, never an invented per-core breakdown.
    static void monitor(Graphics2D g,int w,int h,double[] state,double[] samples,double step,double oldMemory,boolean attempted){
        Color violet=new Color(0xc3a1ff);
        g.setFont(Tools.font(15));g.setColor(violet);g.drawString("CPU",10,23);
        g.setFont(Tools.font(38));g.setColor(Color.WHITE);g.drawString(state[0]<0?"—":Ui.percent(Math.round(state[0]*100)),8,68);
        int x=w-172;
        for(int i=0;i<12;i++){
            double n=samples[samples.length-12+i];
            if(n<0)continue;
            double xx=x+(i+1-step)*14;int y=h-57;double bar=Math.max(3,Math.min(1,n)*(h-70));
            g.setPaint(new GradientPaint(0,(float)(y-bar),violet,0,y,new Color(0x5831ac)));
            g.fill(new RoundRectangle2D.Double(xx,y-bar,11,bar,4,4));
            g.setColor(new Color(0xd7c3ff));g.fill(new RoundRectangle2D.Double(xx,y-bar,11,3,3,3));
        }
        g.setFont(Tools.font(14));g.setColor(new Color(0xc0c3c9));
        g.drawString(state[1]<0?"RAM   ·   "+ToolVisual.unavailable(state,1,attempted):
            "RAM    "+ToolVisual.capacityText(state[3],state[4]),10,h-31);
        long filled=Math.round(ResultMotion.between(oldMemory,state[1],step)*38);
        var empty=new Color(0x32283c);
        for(int i=0;i<38;i++){
            g.setColor(i<filled?violet:empty);
            g.fill(new RoundRectangle2D.Double(10+i*(w-20)/38.,h-21,6,12,3,3));
        }
    }
    static Icon notebook(int i){
        return new Icon(){
            public int getIconWidth(){return 34;}
            public int getIconHeight(){return 23;}
            public void paintIcon(Component c,Graphics graphics,int x,int y) {
                Graphics2D g=(Graphics2D)graphics.create();Cards.quality(g);
                g.translate(x+14,y+11);g.rotate(-.08);
                g.setColor(new Color(0xfbeabe));g.fillRoundRect(-14,-7,28,17,4,4);
                g.setColor(new Color(new int[]{0xbca4ff,0xffae75,0x9acbca}[i%3]));g.fillRoundRect(-14,-10,28,17,4,4);
                g.setColor(new Color(0,0,0,150));g.fillRect(7,-4,3,15);g.dispose();
            }
        };
    }
    static JComponent quota(JComponent source,String period,double percent,String reset,boolean expired,Color color){
        return quota(source,period,percent,reset,expired,color,()->percent);
    }
    static JComponent quota(JComponent source,String period,double percent,String reset,boolean expired,Color color,
                            java.util.function.DoubleSupplier fill){
        return quota(source,period,percent,reset,expired,color,fill,()->reset);
    }
    /** The footer can count down between readings. Selecting the ring still shows the exact time. */
    static JComponent quota(JComponent source,String period,double percent,String reset,boolean expired,Color color,
                            java.util.function.DoubleSupplier fill,java.util.function.Supplier<String> footer){
        JButton face=new JButton(){
            @Override protected void paintComponent(Graphics graphics){
                Graphics2D g=(Graphics2D)graphics.create();Cards.quality(g);
                int w=getWidth(),h=getHeight(),r=Math.min(53,Math.min(w/2-1,(h-(reset.isEmpty()?21:37))/2)),x=w/2,y=r+2;
                Shape circle=new Ellipse2D.Double(x-r,y-r,2*r,2*r);
                g.setColor(color.darker().darker().darker());g.fill(circle);
                g.setColor(color);g.setStroke(new BasicStroke(isFocusOwner()?2.5f:1f));g.draw(circle);
                if(!expired) {
                    Graphics2D fluid=(Graphics2D)g.create();fluid.clip(circle);
                    double level=2*r*fill.getAsDouble()/100.,t=demoTime(source)/410.;
                    if(!reset.isEmpty())t+=ResultMotion.of(this).rest()*1.5;
                    double amplitude=Math.min(3.6,Math.min(level,2*r-level));
                    for(int layer=0;layer<2;layer++){
                        Path2D path=new Path2D.Double();path.moveTo(x-r,y+r);
                        for(int i=-r;i<=r;i+=2)
                            path.lineTo(x+i,y+r-level+amplitude*Math.sin(i*.085+layer*2+t*(layer==0?1:-1)));
                        path.lineTo(x+r,y+r);path.closePath();
                        fluid.setPaint(new GradientPaint(0,(float)(y+r-level),layer==0?color.darker().darker():color.darker(),0,y+r,color.darker().darker().darker()));
                        fluid.fill(path);
                    }
                    // A separate luminance veil under the digits keeps their
                    // contrast independent from the height and hue of the liquid.
                    fluid.setPaint(new LinearGradientPaint(x,y-r,x,y+r,
                        new float[]{0,.30f,.40f,.62f,.75f,1},new Color[]{
                            new Color(0,0,0,0),new Color(0,0,0,30),new Color(0,8,14,106),
                            new Color(0,8,14,106),new Color(0,0,0,30),new Color(0,0,0,0)}));
                    fluid.fill(circle);fluid.dispose();
                }
                boolean reveal=isSelected()&&!reset.isEmpty();
                String value=expired?Ui.t("Yenileniyor"):reveal?reset:UsageCard.percent(percent);
                int size=expired||reveal?13:22;
                while(size>10&&g.getFontMetrics(Tools.font(size)).stringWidth(value)>r*2-5)size--;
                g.setColor(Color.WHITE);g.setFont(Tools.font(size));
                g.drawString(value,x-g.getFontMetrics().stringWidth(value)/2,y+size/3);
                g.setColor(color);g.setFont(Tools.font(13));
                g.drawString(period,x-g.getFontMetrics().stringWidth(period)/2,h-(reset.isEmpty()?4:20));
                if(!reset.isEmpty()){
                    g.setFont(Tools.font(12));g.setColor(CardStyle.SUB);
                    String note=footer.get();
                    if(g.getFontMetrics().stringWidth(note)>w-4)g.setFont(Tools.font(11));
                    g.drawString(note,x-g.getFontMetrics().stringWidth(note)/2,h-4);
                }
                g.dispose();
            }
        };
        face.setContentAreaFilled(false);face.setBorderPainted(false);face.setToolTipText(reset.isEmpty()?null:reset);
        face.getAccessibleContext().setAccessibleName(period+" "+(expired?Ui.t("Yenileniyor"):UsageCard.percent(percent))+" "+reset);
        face.setFocusable(!reset.isEmpty());face.setEnabled(!reset.isEmpty());
        if(!reset.isEmpty())face.addActionListener(e->{face.setSelected(!face.isSelected());ResultMotion.of(face).start();});
        return face;
    }
}
