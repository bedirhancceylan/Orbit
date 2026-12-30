package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import javax.swing.*;

/** City-local hourly forecast. Inspecting a sample does not move the widget or issue a request. */
final class ForecastStrip extends JComponent implements CardGestures.DragRegion {
    record Hour(LocalDateTime time,double temperature,int probability){
        Hour{
            if(time==null||!Double.isFinite(temperature)||Math.abs(temperature)>150||probability<0||probability>100)
                throw new IllegalArgumentException();
        }
        String label(){return Ui.clock(time);}
    }
    private final Tools.Card card;
    private final List<Hour> values;
    private final double min,max;
    private int index;
    private final ResultMotion selection=ResultMotion.of(this);
    private static final int MARGIN=10;
    static String pack(List<Hour> hours){
        var text=new StringBuilder();
        for(Hour hour:hours)text.append(hour.time).append(',').append(hour.temperature).append(',').append(hour.probability).append('|');
        return text.toString();
    }
    static List<Hour> unpack(String encoded){
        if(encoded==null||encoded.isBlank()||encoded.length()>1400)return List.of();
        var result=new ArrayList<Hour>();
        try{
            for(String row:encoded.split("\\|")){
                String[] fields=row.split(",",-1);
                if(fields.length!=3||result.size()>=12)return List.of();
                result.add(new Hour(LocalDateTime.parse(fields[0]),Double.parseDouble(fields[1]),Integer.parseInt(fields[2])));
            }
        }catch(RuntimeException ignored){return List.of();}
        return List.copyOf(result);
    }
    static List<Hour> examples(){
        List<Hour> hours=new ArrayList<>();
        double[] temp={14,14.5,16,17,18,18,18.4,17,16,14.1,14,14.3};
        int[] rain={12,10,5,4,10,29,45,58,84,71,55,48};
        for(int i=0;i<12;i++)hours.add(new Hour(Example.NOW.toLocalDate().atTime(8+i,0),temp[i],rain[i]));
        return List.copyOf(hours);
    }
    ForecastStrip(Tools.Card card,List<Hour> hours){
        this.card=card;values=List.copyOf(hours);
        if(values.size()<2)throw new IllegalArgumentException();
        min=values.stream().mapToDouble(Hour::temperature).min().orElseThrow();
        max=values.stream().mapToDouble(Hour::temperature).max().orElseThrow();
        if(card.preview)return;
        setFocusable(true);setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
        setToolTipText(Ui.t("Saatlik sıcaklık ve yağış olasılığı"));
        var pointer=new MouseAdapter(){
            private void point(MouseEvent e){select(sample(e.getX()));}
            public void mouseMoved(MouseEvent e){point(e);}
            public void mouseDragged(MouseEvent e){point(e);}
            public void mousePressed(MouseEvent e){if(SwingUtilities.isLeftMouseButton(e)){requestFocusInWindow();point(e);}}
        };
        addMouseListener(pointer);addMouseMotionListener(pointer);
        registerKeyboardAction(e->select(index-1),KeyStroke.getKeyStroke("LEFT"),WHEN_FOCUSED);
        registerKeyboardAction(e->select(index+1),KeyStroke.getKeyStroke("RIGHT"),WHEN_FOCUSED);
        select(0);
    }
    @Override public javax.accessibility.AccessibleContext getAccessibleContext(){
        if(accessibleContext==null)accessibleContext=new AccessibleJComponent(){};
        return accessibleContext;
    }
    @Override public boolean tracksDrag(Point p){return contains(p);}
    int sample(int x){
        double f=(x-MARGIN)/(double)Math.max(1,getWidth()-2*MARGIN);
        return (int)Math.round(Math.max(0,Math.min(1,f))*(values.size()-1));
    }
    int selected(){return index;}
    @Override public String getToolTipText(MouseEvent e){
        Hour hour=values.get(sample(e.getX()));
        return Ui.input(false).format(hour.time())+"   ·   "+Math.round(hour.temperature())+"°   ·   "+Ui.t("Yağış")+" "+Ui.percent(hour.probability());
    }
    void select(int i){
        int next=Math.max(0,Math.min(values.size()-1,i));
        if(index!=next&&!card.preview)selection.start();
        index=next;
        var hour=values.get(index);
        getAccessibleContext().setAccessibleName(hour.label()+"   "+Math.round(hour.temperature)+"°   "+Ui.t("Yağış")+" "+Ui.percent(hour.probability));
        repaint();
    }
    private double x(double i){return MARGIN+i*(getWidth()-2.*MARGIN)/(values.size()-1);}
    private double y(int i){return 24+(max-values.get(i).temperature)/Math.max(1,max-min)*Math.max(1,getHeight()-53);}
    @Override protected void paintComponent(Graphics context){
        Graphics2D g=(Graphics2D)context.create();Cards.quality(g);
        int w=getWidth(),h=getHeight(),n=values.size();
        double accent=card.preview?Ink.demoTime(card)/480.:selection.rest();
        double cursor=card.preview?Math.round((n-1)*.45):index;
        int chosen=(int)Math.round(cursor);
        var hour=values.get(chosen);
        g.setFont(Tools.font(Ui.amPm()?11:12));g.setColor(Tools.white);
        g.drawString(hour.label()+"   "+Math.round(hour.temperature)+"°",3,13);
        g.setColor(Tools.blue);String chance=Ui.t("Yağış")+" "+Ui.percent(hour.probability);
        g.drawString(chance,w-g.getFontMetrics().stringWidth(chance)-2,13);
        for(int i=0;i<n;i++){
            double bar=2+14*values.get(i).probability/100.;
            g.setColor(i==chosen?Tools.blue:new Color(81,179,255,92));
            double width=i==chosen?6+3*accent:5;
            g.fill(new RoundRectangle2D.Double(x(i)-width/2,h-1-bar,width,bar,5,5));
        }
        Path2D curve=new Path2D.Double();curve.moveTo(x(0),y(0));
        for(int i=1;i<n;i++)curve.curveTo(x(i-.5),y(i-1),x(i-.5),y(i),x(i),y(i));
        var fill=new Path2D.Double(curve);
        fill.lineTo(x(n-1),h-16);fill.lineTo(x(0),h-16);fill.closePath();
        g.setPaint(new GradientPaint(0,20,new Color(132,245,198,77),0,h-16,new Color(91,204,197,0)));
        g.fill(fill);g.setColor(Tools.green);g.setStroke(new BasicStroke(2f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));g.draw(curve);
        int left=(int)Math.floor(cursor),right=Math.min(n-1,left+1);
        double t=cursor-left,blend=t*t*(3-2*t);
        double x=x(left)+(x(right)-x(left))*(1.5*t-1.5*t*t+t*t*t),y=y(left)+(y(right)-y(left))*blend;
        g.setColor(new Color(171,255,230,49));g.fill(new Ellipse2D.Double(x-7,y-7,14,14));
        if(accent>0){
            g.setColor(new Color(130,245,212,(int)(accent*176)));
            g.setStroke(new BasicStroke(1.8f));double radius=7+4*accent;g.draw(new Ellipse2D.Double(x-radius,y-radius,radius*2,radius*2));
        }
        g.setColor(Tools.white);g.fill(new Ellipse2D.Double(x-3,y-3,6,6));
        if(isFocusOwner()){g.setColor(Tools.blue);g.drawRoundRect(1,1,w-3,h-3,12,12);}
        g.dispose();
    }
}
