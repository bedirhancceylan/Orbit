package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.time.*;
import java.util.*;
import java.util.List;
import java.util.function.Consumer;
import javax.swing.*;

/** The bars of a week, or the hours of one day. Both stand on the same ground, so another view changes only the bars. */
final class RhythmPlot extends JPanel {
    static final int WIDTH=276,HEIGHT=126;
    /** The line that the bars stand on, the tallest bar above it and the width of one day. */
    private static final int GROUND=84,TALLEST=66,STEP=34,DAYS=7*STEP,BAR=20;
    /** The values of the lines stand right of the days, so the bars begin at the edge of the text. */
    private static final int GUTTER=WIDTH-DAYS-4;
    private static final Color FG=CardStyle.FG,SUB=CardStyle.SUB,LINE=new Color(0x495162),ICE=new Color(0x96daff),
        GOAL=CardStyle.VIOLET,NIGHT=new Color(0x10141b),FAR=new Color(0x7f8896);
    private static final long MINUTE=60_000L;
    private final Consumer<LocalDate> choose;
    private final List<Column> columns=new ArrayList<>();
    private final Hours hours=new Hours();
    /** Carries the light from one day to the next. The plot itself carries a change of the week or of the view. */
    private final JPanel days=Tools.panel(null);
    private final ResultMotion slide=ResultMotion.of(days),turn=ResultMotion.of(this);
    private Rhythm.Week week;
    private LocalDate picked;
    private int goal,side;
    private double from;
    private String only,note="";
    private boolean hourly,keyed;
    private long minute;

    RhythmPlot(Consumer<LocalDate> choose){
        super(null);this.choose=choose;setOpaque(false);
        for(int i=0;i<7;i++){
            var column=new Column(i);column.setName("day"+i);column.setBounds(STEP*i,0,STEP,HEIGHT);
            columns.add(column);days.add(column);
        }
        days.setBounds(0,0,DAYS,HEIGHT);hours.setBounds(0,0,DAYS,GROUND);
        add(days);add(hours);hours.setVisible(false);
    }

    /** A round value above the tallest bar and the goal. A running clock changes it rarely, so the other days stay as they are. */
    static long scale(Rhythm.Week week,int goal){
        long peak=Math.max(Math.max(goal,1)*MINUTE,week.days().stream().mapToLong(Rhythm.Day::net).max().orElse(0));
        long step=peak<10*MINUTE?MINUTE:peak<60*MINUTE?5*MINUTE:peak<240*MINUTE?15*MINUTE:60*MINUTE;
        return (long)Math.ceil(peak*1.06/step)*step;
    }
    /** At most two lines on round values, the goal, and a place for its name beside them. Negative without a goal. */
    record Guides(List<Long> lines,double goal,double name){
        /** Room for one line of small text. */
        private static final int ROOM=13;
        static double height(long value,long scale){return GROUND-TALLEST*(double)value/scale;}
        static Guides of(long scale,int minutes){
            long step=720*MINUTE;
            for(int each:new int[]{1,2,5,10,15,30,60,120,240,480})if(scale<3*each*MINUTE){step=each*MINUTE;break;}
            var lines=new ArrayList<Long>();
            for(long value=step;value<=scale;value+=step)lines.add(value);
            if(minutes==0)return new Guides(List.copyOf(lines),-1,-1);
            double goal=height(minutes*MINUTE,scale),name=goal;
            // The value of a line stays at its line. The name of the goal makes way for it.
            for(long value:lines){
                double near=height(value,scale);
                if(Math.abs(near-goal)<ROOM)name=near+(goal<=near?-ROOM:ROOM);
            }
            return new Guides(List.copyOf(lines),goal,name);
        }
    }
    private static String value(long ms){return ms<60*MINUTE?ms/MINUTE+Ui.t(" dk"):ms/(60*MINUTE)+Ui.t(" sa");}

    void show(Rhythm.Week next,LocalDate day,int minutes,String topic,boolean byHour,String words){
        boolean first=week==null,sameWeek=!first&&week.days().get(0).date().equals(next.days().get(0).date()),sameView=hourly==byHour;
        int old=first?0:index(picked);long before=first?0:scale(week,goal);
        side=first||sameWeek?0:next.days().get(0).date().isAfter(week.days().get(0).date())?1:-1;
        boolean moved=!first&&sameWeek&&!day.equals(picked);
        if(moved)from=between(from,old,slide);
        week=next;picked=day;goal=minutes;only=topic;hourly=byHour;note=words;
        if(moved&&sameView&&!hourly)slide.start();else{slide.stop();from=index(day);}
        long scale=scale(week,goal);
        for(var column:columns)column.update(before,scale,sameWeek);
        days.setVisible(!hourly);hours.setVisible(hourly);hours.describe();
        if(!first&&(!sameWeek||!sameView||hourly&&moved))turn.start();
        repaint();
    }
    private static double between(double from,double to,ResultMotion motion){return ResultMotion.between(from,to,motion.fraction());}
    private int index(LocalDate day){return (int)(day.toEpochDay()-week.days().get(0).date().toEpochDay());}
    /** The mark of the present moment goes on while the hours are in sight. */
    void pulse(){
        long now=Tools.time.millis()/(5*MINUTE);
        if(now!=minute){minute=now;if(hourly)repaint();}
    }
    /** Only the chosen day takes the keyboard, and the arrows go on from there. One Tab passes the chart. */
    void focus(boolean keys){
        keyed=keys;
        if(!hourly)columns.get(index(picked)).requestFocusInWindow();
    }
    boolean focused(){return !hourly&&columns.stream().anyMatch(Component::isFocusOwner);}

    @Override protected void paintComponent(Graphics original){
        if(week==null)return;
        var g=(Graphics2D)original.create();Cards.quality(g);
        g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL,RenderingHints.VALUE_STROKE_PURE);
        g.setColor(LINE);g.fill(new Rectangle2D.Double(0,GROUND,DAYS,1));
        double rest=turn.rest();
        if(rest>0){g.clipRect(0,0,WIDTH,HEIGHT);g.translate(side*18*rest,0);g.setComposite(AlphaComposite.SrcOver.derive((float)(1-rest)));}
        if(hourly)byHour(g);else byDay(g);
        g.dispose();
    }
    private void guide(Graphics2D g,double y,String words,Color color){
        g.setColor(new Color(255,255,255,24));g.fill(new Rectangle2D.Double(0,y-.5,DAYS,1));
        mark(g,words,color,y);
    }
    /** Ends at the right edge of the card's text. */
    private static void mark(Graphics2D g,String words,Color color,double y){
        g.setFont(CardStyle.font(Font.PLAIN,11));var m=g.getFontMetrics();g.setColor(color);
        String fitted=CardStyle.fit(m,words,GUTTER);
        g.drawString(fitted,WIDTH-m.stringWidth(fitted)-1f,(float)(y+(m.getAscent()-m.getDescent())/2.));
    }
    private static void center(Graphics2D g,String words,double x,double y){
        var m=g.getFontMetrics();
        g.drawString(words,(float)(x-g.getFont().getStringBounds(words,g.getFontRenderContext()).getWidth()/2),(float)(y+(m.getAscent()-m.getDescent())/2.));
    }
    private void notice(Graphics2D g){g.setFont(CardStyle.font(Font.PLAIN,12));g.setColor(SUB);center(g,CardStyle.fit(g.getFontMetrics(),note,DAYS),DAYS/2.,46);}
    private void byDay(Graphics2D g){
        long scale=scale(week,goal);var guides=Guides.of(scale,goal);
        double at=STEP*between(from,index(picked),slide);
        // The chosen day stands in a soft light. Nothing has a frame.
        g.setPaint(new GradientPaint(0,12,new Color(255,255,255,4),0,GROUND,new Color(255,255,255,34)));
        var light=new Path2D.Double();light.append(new RoundRectangle2D.Double(at+1,12,STEP-2,GROUND-12+9,18,18),false);
        var lit=new Area(light);lit.intersect(new Area(new Rectangle2D.Double(at,0,STEP,GROUND)));g.fill(lit);
        if(note.isEmpty())for(long line:guides.lines()){
            double y=Guides.height(line,scale);
            // A goal on the line shares its color with the value, so the two read as one.
            guide(g,y,value(line),Math.abs(y-guides.goal())<.5?GOAL:SUB);
        }else notice(g);
        for(var column:columns)column.bar(g,scale);
        if(guides.goal()>=0){
            g.setStroke(new BasicStroke(1.5f,BasicStroke.CAP_BUTT,BasicStroke.JOIN_MITER,10,new float[]{4,4},0));
            // A dark line below keeps the goal readable on a bar of any color.
            g.setColor(NIGHT);g.draw(new Line2D.Double(0,guides.goal()+1.2,DAYS,guides.goal()+1.2));
            g.setColor(GOAL);g.draw(new Line2D.Double(0,guides.goal(),DAYS,guides.goal()));
            mark(g,Ui.t("Hedef"),GOAL,note.isEmpty()?guides.name():guides.goal());
        }
        for(var column:columns)column.name(g,false);
        // A number turns dark where the light lies on it, also while that is on its way to another day.
        var pill=new RoundRectangle2D.Double(at+3,104,28,19,19,19);
        g.setColor(picked.equals(week.now())?ICE:FG);g.fill(pill);g.clip(pill);
        for(var column:columns)if(Math.abs(STEP*column.index-at)<STEP)column.name(g,true);
    }
    private void byHour(Graphics2D g){
        if(!note.isEmpty()){notice(g);}
        else guide(g,GROUND-TALLEST,value(60*MINUTE),SUB);
        double step=(double)DAYS/hours.all.size();
        long now=Tools.time.millis();
        for(int i=0;i<hours.all.size();i++){
            var hour=hours.all.get(i);double x=step*i;
            if(hour.net()>0){
                double high=Math.max(2,TALLEST*Math.min(1,hour.net()/3_600_000d));
                TopicInk.bar(g,hour.pieces(),week.colors(),only,x+1,GROUND-high,step-2,high);
            }
            var local=Instant.ofEpochMilli(hour.from()).atZone(week.zone());
            if(local.getMinute()==0&&local.getHour()%6==0){
                g.setColor(LINE);g.fill(new Rectangle2D.Double(x,GROUND,1,5));
                g.setFont(CardStyle.font(Font.PLAIN,11));g.setColor(SUB);
                g.drawString(Ui.amPm()?Ui.pattern("h a").format(local):Ui.pattern("HH").format(local),(float)x,GROUND+18f);
            }
            if(picked.equals(week.now())&&hour.from()<=now&&now<hour.to()){
                double at=x+step*(now-hour.from())/(hour.to()-hour.from());
                g.setPaint(new GradientPaint(0,GROUND-TALLEST,new Color(0x96,0xda,0xff,0),0,GROUND,ICE));
                g.fill(new Rectangle2D.Double(at-.75,GROUND-TALLEST,1.5,TALLEST));
            }
        }
    }

    private final class Column extends JButton implements CardGestures.DragRegion {
        private final int index;
        private final ResultMotion level=ResultMotion.of(this);
        private double previous;
        private Rhythm.Day day;
        Column(int index){
            this.index=index;setBorder(null);setOpaque(false);setContentAreaFilled(false);setFocusPainted(false);
            setRolloverEnabled(true);setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
            addActionListener(e->choose.accept(day.date()));
            addMouseListener(new MouseAdapter(){@Override public void mousePressed(MouseEvent e){keyed=false;}});
            addFocusListener(new FocusAdapter(){
                @Override public void focusGained(FocusEvent e){
                    if(e.getCause()==FocusEvent.Cause.TRAVERSAL_FORWARD||e.getCause()==FocusEvent.Cause.TRAVERSAL_BACKWARD)keyed=true;
                    RhythmPlot.this.repaint();
                }
                @Override public void focusLost(FocusEvent e){if(!chosen())setFocusable(false);RhythmPlot.this.repaint();}
            });
            // Enter presses it like the space bar.
            getInputMap().put(KeyStroke.getKeyStroke("ENTER"),"pressed");getInputMap().put(KeyStroke.getKeyStroke("released ENTER"),"released");
        }
        private boolean chosen(){return day!=null&&day.date().equals(picked);}
        private double share(long scale){return scale<=0?0:(double)day.net()/scale;}
        /** A bar only moves for its own day, and only when the change can be seen. */
        void update(long before,long scale,boolean same){
            double seen=same?ResultMotion.between(previous,share(before),level.fraction()):0;
            day=week.days().get(index);
            if(!same)level.stop();
            else if(Math.abs(seen-share(scale))*TALLEST>=.5){previous=seen;level.start();}
            else if(!level.running())previous=seen;
            boolean chosen=chosen();
            // The one that has the keyboard gives it to the next day first. Swing would pass it on to something else.
            if(chosen)setFocusable(true);else if(!isFocusOwner())setFocusable(false);
            var words=new StringJoiner(", ");words.add(Ui.date(day.date()));
            if(day.date().equals(week.now()))words.add(Ui.t("Bugün"));
            words.add(week.coming(day)?Ui.t("Henüz başlamadı"):day.known()?StudyDay.amount(day.net()):Ui.t("Kayıt yok"));
            for(var share:StudyTopics.labels(day.pieces()))words.add(StudyTopics.title(share.topic())+" "+StudyDay.amount(share.net()));
            String said=words.toString();
            if(!said.equals(getToolTipText()))setToolTipText(said);
            getAccessibleContext().setAccessibleName(said+(chosen?Ui.t(", seçili"):""));
        }
        @Override public JToolTip createToolTip(){
            return brief(this,Ui.date(day.date()),week.coming(day)?Ui.t("Henüz başlamadı"):day.known()?StudyDay.amount(day.net()):Ui.t("Kayıt yok"),day.pieces());
        }
        @Override public boolean tracksDrag(Point where){return true;}
        void bar(Graphics2D g,long scale){
            double x=STEP*index+STEP/2.;
            double high=TALLEST*ResultMotion.between(previous,share(scale),level.fraction());
            if(day.net()>0)TopicInk.bar(g,day.pieces(),week.colors(),only,x-BAR/2.,GROUND-Math.max(2,high),BAR,Math.max(2,high));
            else if(!week.coming(day)){
                // One quiet mark for a day without time. It is fainter before the first record, and a day to come has none.
                g.setColor(new Color(255,255,255,day.known()?96:40));g.fill(new RoundRectangle2D.Double(x-5,GROUND-4,10,2.5,2.5,2.5));
            }
        }
        void name(Graphics2D g,boolean lit){
            double x=STEP*index+STEP/2.;boolean chosen=chosen(),today=day.date().equals(week.now());
            Color words=today?ICE:week.coming(day)?FAR:SUB;
            if(!lit){
                g.setFont(CardStyle.font(chosen?Font.BOLD:Font.PLAIN,11));g.setColor(chosen?FG:words);
                center(g,Ui.pattern("EEE").format(day.date()),x,95.5);
            }
            g.setFont(CardStyle.font(Font.BOLD,13));g.setColor(lit?NIGHT:today?ICE:week.coming(day)?FAR:FG);
            center(g,Integer.toString(day.date().getDayOfMonth()),x,113.5);
        }
        @Override protected void paintComponent(Graphics original){
            var g=(Graphics2D)original.create();Cards.quality(g);
            if(getModel().isRollover()&&!chosen()){g.setColor(new Color(255,255,255,16));g.fillRoundRect(1,8,STEP-2,getHeight()-9,16,16);}
            // A press of the mouse never leaves the mark of the keyboard behind.
            if(isFocusOwner()&&keyed){g.setColor(CardStyle.CYAN);g.setStroke(new BasicStroke(2));g.drawRoundRect(1,1,STEP-2,getHeight()-2,16,16);}
            g.dispose();
        }
    }

    /** The hour under the pointer in words. The list of the day says the same for the keyboard. */
    private final class Hours extends JPanel {
        List<Rhythm.Hour> all=List.of();
        Hours(){setOpaque(false);}
        private Rhythm.Hour under;
        void describe(){
            if(!hourly)return;
            all=Rhythm.hours(week.day(picked),week.zone());
            var words=new StringJoiner(", ");
            for(var hour:all)if(hour.net()>0)words.add(span(hour)+" "+StudyDay.amount(hour.net()));
            getAccessibleContext().setAccessibleName(words.length()==0?note:words.toString());
            setToolTipText("");
        }
        private String span(Rhythm.Hour hour){return RhythmCard.hour(hour.from(),week.zone())+" – "+RhythmCard.hour(hour.to(),week.zone());}
        // Starts with an hour, so a name is never read as markup.
        @Override public String getToolTipText(MouseEvent e){
            int index=(int)((double)e.getX()/getWidth()*all.size());
            under=index>=0&&index<all.size()&&all.get(index).net()>0?all.get(index):null;
            return under==null?null:span(under);
        }
        @Override public JToolTip createToolTip(){
            return under==null?super.createToolTip():brief(this,span(under),StudyDay.amount(under.net()),under.pieces());
        }
    }

    private JToolTip brief(JComponent owner,String title,String sum,List<StudyTopics.Piece> pieces){
        var lines=Tools.grid(0,1,Tools.row(word(title,true,FG),word(sum,true,FG)));
        for(var share:StudyTopics.labels(pieces)){
            var name=word("",false,share.topic()==null?SUB:FG);
            name.setIcon(new TopicInk.Dot(week.colors().slot(share.topic())));name.setIconTextGap(7);
            name.setText(CardStyle.fit(name.getFontMetrics(name.getFont()),StudyTopics.title(share.topic()),190));
            lines.add(Tools.row(name,word(StudyDay.amount(share.net()),true,FG)));
        }
        return new Brief(owner,lines);
    }
    private static JLabel word(String value,boolean bold,Color color){
        var label=Tools.text("",12,color);label.setFont(CardStyle.font(bold?Font.BOLD:Font.PLAIN,12));label.setText(value);return label;
    }
    /** What lies under the pointer, on the surface of the card. A name is painted as text and never read as markup. */
    private static final class Brief extends JToolTip {
        Brief(JComponent owner,JComponent lines){
            setComponent(owner);setLayout(new BorderLayout());add(lines);
            setBorder(BorderFactory.createCompoundBorder(BorderFactory.createLineBorder(LINE),BorderFactory.createEmptyBorder(8,11,9,11)));
        }
        // The letters of a scaled screen are a little wider.
        @Override public Dimension getPreferredSize(){var size=getLayout().preferredLayoutSize(this);size.width+=12;return size;}
        @Override protected void paintComponent(Graphics g){g.setColor(new Color(0x1b212b));g.fillRect(0,0,getWidth(),getHeight());}
    }
}
