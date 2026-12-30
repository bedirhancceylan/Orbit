package orbit;

import javax.swing.*;
import javax.swing.Timer;
import javax.swing.table.DefaultTableModel;
import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.nio.file.Path;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.List;

/** One model and one independent alarm per card. All UI work runs on Swing's EDT. */
public final class TimeCards {
    private static final Color BLUE=CardStyle.BLUE;
    private static final Color WHITE=CardStyle.FG;
    private static final Color MUTED=CardStyle.SUB;
    private static final Color MINT=CardStyle.MINT;
    private static final int[] PRESETS={1,3,5,10,25};
    private static TimeHistory history=new TimeHistory(null);
    private static final Set<TimeModel> live=TimerGate.live();
    private TimeCards() {}

    private static boolean shielded;
    private static Rhythm.Goal goal=new Rhythm.Goal(null);
    public static void initialize(Path appDataDirectory) {
        history=new TimeHistory(appDataDirectory);
        goal=new Rhythm.Goal(appDataDirectory);
        shielded=false;
    }
    static TimeHistory history(){return history;}
    static boolean locked(){return shielded;}
    static boolean removeActive(JComponent view){
        return view instanceof Card c&&c.m.focus&&c.m.active();
    }
    static boolean closeStudy(JComponent view){
        if(!(view instanceof Card c)||!c.m.focus)return true;
        if(c.m.running()){c.m.toggle(System.currentTimeMillis());c.changed.run();c.refresh();}
        return c.m.history.flush();
    }
    static boolean busyForUpdate(){
        return shielded || live.stream().anyMatch(m->m.active() || m.data.containsKey("time.session"));
    }
    static Rhythm.Goal goal(){return goal;}
    static Rhythm.Week week(){return Rhythm.week(history,live,ZoneId.systemDefault(),System.currentTimeMillis(),shielded);}
    static void privacy(boolean hidden){
        if(!SwingUtilities.isEventDispatchThread()){SwingUtilities.invokeLater(()->privacy(hidden));return;}
        if(shielded==hidden)return;
        shielded=hidden;
        if(hidden)MenuSelectionManager.defaultManager().clearSelectedPath();
        TaskFocus.protect(hidden);Gallery.privacy();
        long now=System.currentTimeMillis();
        for(var m:live)m.observe(now,hidden);
        RhythmCard.changed();
    }
    static void checkpoint(){
        TaskFocus.checkpoint();
        long now=System.currentTimeMillis();
        for(var m:live)m.checkpoint(now);
    }
    static boolean flushHistory() {return history.flush();}
    public static JComponent create(String kind,Properties data,Runnable changed,boolean preview) {
        return new Card(new TimeModel(kind,data,history),changed,preview);
    }
    static void settleDeadline(JComponent view,long now){
        if(view instanceof Card c)c.pulse(now);
    }
    static void resumeRecovered(JComponent view){
        if(view instanceof Card c&&!c.m.running())c.action(Card.TOGGLE);
    }
    /** Pauses from another card. The time and the round stay where they are. */
    static void pauseRunning(JComponent view){
        if(view instanceof Card c&&c.m.running())c.action(Card.TOGGLE);
    }
    static boolean editing(JComponent card){return card instanceof Card c && c.editor!=null;}
    public static void dispose(JComponent card) {
        if (card instanceof Card c) c.dispose();
    }
    static boolean silence(JComponent card) {
        if (!(card instanceof Card c) || !c.alarm.active()) return false;
        c.alarm.stop();
        c.refresh();
        return true;
    }

    private static final class Card extends JComponent implements CardGestures.PressRegion {
        final TimeModel m;
        final Runnable changed;
        final boolean preview;
        final Timer ticker;
        final TimeChime alarm=new TimeChime();
        boolean disposed;
        int hover=-1,pressed=-1;
        @Override public javax.accessibility.AccessibleContext getAccessibleContext(){
            if(accessibleContext==null)accessibleContext=new ClockAccess();
            return accessibleContext;
        }
        private final class ClockAccess extends AccessibleJComponent implements javax.accessibility.AccessibleAction {
            @Override public String getAccessibleName(){
                return (m.watch?Ui.t("Kronometre"):m.focus?Ui.t(m.stage()):Ui.t("Zamanlayıcı"))
                    +" · "+TimeModel.clock(m.value(System.currentTimeMillis()),m.watch);
            }
            @Override public javax.accessibility.AccessibleAction getAccessibleAction(){return this;}
            private int[] actions(){
                if(preview||disposed||editor!=null||shielded)return new int[0];
                if(alarm.active())return new int[]{TOGGLE};
                if(m.watch)return new int[]{TOGGLE,LAP,LAPS,RESET};
                if(compact())return new int[]{TOGGLE,EDIT,RESET};
                return m.focus?new int[]{TOGGLE,EDIT,RESET,HISTORY,SKIP,PRESET,PRESET+1}:
                    new int[]{TOGGLE,EDIT,RESET,PRESET,PRESET+1,PRESET+2,PRESET+3,PRESET+4};
            }
            public int getAccessibleActionCount(){return actions().length;}
            public String getAccessibleActionDescription(int index){
                int[] choices=actions();
                return index>=0&&index<choices.length?description(choices[index]):null;
            }
            public boolean doAccessibleAction(int index){
                int[] choices=actions();if(index<0||index>=choices.length)return false;
                int command=choices[index];
                long revision=m.revision();
                if(SwingUtilities.isEventDispatchThread())action(command);
                else SwingUtilities.invokeLater(()->{if(revision==m.revision())action(command);});
                return true;
            }
        }
        TimeEditor editor;
        static final int TOGGLE=0,EDIT=1,RESET=2,HISTORY=3,SKIP=4,LAP=5,LAPS=6,PRESET=10;
        Card(TimeModel model,Runnable changed,boolean preview) {
            m=model;this.changed=changed;this.preview=preview;
            setOpaque(false);
            setPreferredSize(new Dimension(352,176));
            setLayout(new BorderLayout());
            ticker=new Timer(50,e->pulse(System.currentTimeMillis()));
            ticker.setCoalesce(true);
            if (preview) return;
            if (m.focus) m.attach(System.currentTimeMillis(),shielded);
            TimerGate.register(m,this);
            if(m.running()||m.focus)TaskFocus.changed();
            setFocusable(true);
            addHierarchyListener(e->{if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0)refresh();});
            if(!m.watch)registerKeyboardAction(e->action(EDIT),KeyStroke.getKeyStroke("ENTER"),WHEN_FOCUSED);
            setToolTipText("");
            MouseAdapter pointer=new MouseAdapter(){
                public void mousePressed(MouseEvent e){
                    if(SwingUtilities.isLeftMouseButton(e)&&tracksPress(e.getPoint())){pressed=hit(e);repaint();}
                }
                public void mouseReleased(MouseEvent e){if(pressed>=0){pressed=-1;repaint();}}
                public void mouseClicked(MouseEvent e) {
                    if (SwingUtilities.isLeftMouseButton(e) && e.getClickCount()==1 && !e.isConsumed()
                            && !e.isControlDown() && !e.isShiftDown()) {
                        requestFocusInWindow();
                        action(hit(e));
                    }
                }
                public void mouseMoved(MouseEvent e) {highlight(hit(e));}
                public void mouseExited(MouseEvent e) {highlight(-1);}
            };
            addMouseListener(pointer);addMouseMotionListener(pointer);
            getInputMap().put(KeyStroke.getKeyStroke("SPACE"),"toggle");
            getActionMap().put("toggle",new AbstractAction() {
                public void actionPerformed(ActionEvent e) {action(TOGGLE);}
            });
            // The host needs to finish registering the card before a recovered
            // deadline is allowed to trigger the first persistence callback.
            SwingUtilities.invokeLater(()->pulse(System.currentTimeMillis()));
        }
        void dispose() {
            if (disposed) return;
            disposed=true;ticker.stop();alarm.stop();if(editor!=null)editor.close();
            if (!preview) {
                TimerGate.unregister(m);TaskFocus.changed();
                if (m.focus) {
                    var entry=m.activeEntry(System.currentTimeMillis());
                    if (entry!=null) m.history.save(entry);
                }
            }
        }
        int option(String key,int count) {
            try {
                int n=Integer.parseInt(m.data.getProperty("time."+key,"0"));
                return n>=0 && n<count ? n:0;
            } catch (NumberFormatException ex) {return 0;}
        }
        void pulse(long now) {
            if (disposed || preview) return;
            m.observe(now,shielded);
            OptionalLong end=m.expire(now);
            if (end.isPresent()) {
                closeEditor();
                changed.run();TaskFocus.changed();
                if (m.audible(end.getAsLong(),now)) alarm.play(option("sound",TimeChime.NAMES.length),option("repeat",TimeChime.DURATIONS.length));
            }
            refresh();
        }
        void refresh() {
            if (!disposed && (m.running() || alarm.active())) {
                int interval=(!isShowing()||editor!=null||shielded)?250:Ink.reduced?100:(m.watch||Ink.active(this)&&!m.focus)?16:50;
                if(ticker.getDelay()!=interval){ticker.setDelay(interval);ticker.setInitialDelay(interval);}
                if (!ticker.isRunning()) ticker.start();
            } else ticker.stop();
            if(editor==null&&isShowing()&&!shielded)repaint();
        }
        void highlight(int hit) {
            if (hover==hit) return;
            hover=hit;
            setCursor(Cursor.getPredefinedCursor(hit<0 ? Cursor.DEFAULT_CURSOR:Cursor.HAND_CURSOR));
            repaint();
        }
        boolean compact() {return !m.watch && !m.focus && getWidth()<getHeight()*1.5;}
        @Override public boolean tracksPress(Point point){
            if(editor!=null||preview||disposed)return false;
            int x=point.x*(compact()?176:352)/Math.max(1,getWidth());
            int y=point.y*176/Math.max(1,getHeight());
            if(y<9||y>165||x<10||x>(compact()?166:342))return false;
            if(compact())return x>=135||y>=45&&y<=131;
            if(Ink.active(this)&&!m.watch)return y>=110||x<=190&&y>=18;
            return y>=117||x<=104&&y<102||x>=296||!m.watch&&y>=25&&y<=79;
        }
        int hit(MouseEvent e) {
            if(editor!=null)return -1;
            if (alarm.active()) return TOGGLE;
            int x=e.getX()*(compact()?176:352)/Math.max(1,getWidth());
            int y=e.getY()*176/Math.max(1,getHeight());
            if (compact()) {
                if (x>131 && y<46) return EDIT;
                if (x>131 && y>130) return RESET;
                return y>=47 && y<=91 ? EDIT:TOGGLE;
            }
            if (Ink.active(this) && !m.watch) {
                if(y<110)return EDIT;
                if(x<110)return TOGGLE;
                if(x<150)return RESET;
                if(x<185)return EDIT;
                if(m.focus)return x<220?PRESET:x<254?PRESET+1:x<307?HISTORY:SKIP;
                return PRESET+Math.min(4,(x-185)/32);
            }
            if (y>=117) {
                if (m.watch) return x<123 ? LAP:x<229 ? LAPS:RESET;
                if (m.focus) return x<91 ? PRESET:x<169 ? PRESET+1:x<274 ? HISTORY:SKIP;
                return PRESET+Math.max(0,Math.min(4,(x-16)/65));
            }
            if (x<110) return TOGGLE;
            if (x>=296) return y<56 && !m.watch ? EDIT:RESET;
            return m.watch ? TOGGLE:EDIT;
        }
        @Override public String getToolTipText(MouseEvent e) {
            if(editor!=null)return null;
            if (alarm.active()) return Ui.t("Alarmı sustur");
            return description(hit(e));
        }
        String description(int cmd){
            if(alarm.active())return Ui.t("Alarmı sustur");
            return switch (cmd) {
                case TOGGLE->{
                    var source=preview||m.running()||shielded?null:TimerGate.blocker(m);
                    yield m.running()?Ui.t("Duraklat"):source==null?Ui.t("Başlat / devam et"):source.reason()+" "+Ui.t("Karta git");
                }
                case EDIT->Ui.t("Süre, etiket ve alarm sesi");
                case RESET->Ui.t("Sıfırla");
                case LAP->Ui.t("Tur kaydet");
                case LAPS->Ui.t("Tur sürelerini gör");
                case HISTORY->Ui.t("Konuya göre günlük çalışma");
                case SKIP->Ui.t("Sonraki aşamaya geç");
                default->cmd<PRESET?Ui.t("Hazır süreyi seç"):
                    (m.focus?(cmd==PRESET?"25/5":"50/10"):""+PRESETS[cmd-PRESET])+Ui.t(" dk");
            };
        }
        void action(int cmd) {
            if (disposed || preview || shielded || editor!=null || cmd<0) return;
            long now=System.currentTimeMillis(),revision=m.revision();
            pulse(now);
            if(revision!=m.revision())return;
            if (alarm.active()) {alarm.stop();refresh();return;}
            if (cmd==EDIT) {settings();return;}
            if (cmd==HISTORY) {showHistory();return;}
            if (cmd==LAPS) {showLaps();return;}
            if(cmd>=PRESET && m.active()){
                settings();editor.preset(m.focus?(cmd==PRESET?25:50):PRESETS[cmd-PRESET]);return;
            }
            if (cmd==RESET || cmd>=PRESET) {
                if (m.active() && JOptionPane.showConfirmDialog(this,
                        m.focus ? Ui.t("Geçen çalışma süresi kaydedilecek. Turu sıfırla?") : Ui.t("Geçerli süreyi sıfırla?"),
                        "Orbit",JOptionPane.OK_CANCEL_OPTION)!=JOptionPane.OK_OPTION) return;
                if (disposed) return;
                m.reset(System.currentTimeMillis());
                if (cmd>=PRESET) {
                    int min=m.focus ? (cmd==PRESET?25:50):PRESETS[cmd-PRESET];
                    m.data.setProperty("time.duration0",Long.toString(min*60000L));
                    if (m.focus) m.data.setProperty("time.duration1",min==25?"300000":"600000");
                }
            } else if (cmd==LAP) {
                if (!m.split(now)) return;
            } else if (cmd==SKIP) m.skip(now);
            else if(!m.running()&&TimerGate.explain(this,m))return;
            else m.toggle(now);
            alarm.stop();changed.run();refresh();TaskFocus.changed();
        }

        @Override protected void paintComponent(Graphics original) {
            if(editor!=null)return;
            Graphics2D g=(Graphics2D)original.create();
            try {
                g.setRenderingHint(RenderingHints.KEY_ANTIALIASING,RenderingHints.VALUE_ANTIALIAS_ON);
                g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
                g.setRenderingHint(RenderingHints.KEY_FRACTIONALMETRICS,RenderingHints.VALUE_FRACTIONALMETRICS_ON);
                boolean small=compact();
                g.scale(getWidth()/(small?176.0:352.0),getHeight()/176.0);
                if(isFocusOwner()){
                    g.setColor(CardStyle.CYAN);g.setStroke(new BasicStroke(2));
                    g.drawRoundRect(5,5,small?165:341,165,small?44:60,small?44:60);
                }
                long now=System.currentTimeMillis();
                long value=m.value(now);
                if(preview)value=m.watch?186_510L:m.focus?715000L:202000L;
                String time=TimeModel.clock(value,m.watch);
                Color accent=alarm.active()?CardStyle.ROSE:m.watch?BLUE:m.focus?(m.studying()?MINT:CardStyle.CYAN):CardStyle.GOLD;
                double fraction=m.watch ? (value%60000)/60000.0:(double)value/m.length();
                if (!small && !m.watch && Ink.active(this)) {
                    ink(g,time,value,fraction);return;
                }
                int diameter=small?132:82;
                int x=small?22:18,y=small?22:18;
                g.setStroke(new BasicStroke(small?5f:4.2f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                g.setColor(CardStyle.TRACK);g.drawOval(x,y,diameter,diameter);
                g.setPaint(new GradientPaint(x,y,accent.brighter(),x+diameter,y+diameter,accent));
                g.draw(new Arc2D.Double(x,y,diameter,diameter,90,-360*fraction,Arc2D.OPEN));
                double angle=2*Math.PI*fraction;
                g.setColor(accent);
                g.fill(new Ellipse2D.Double(x+diameter*(1+Math.sin(angle))/2-3.5,
                    y+diameter*(1-Math.cos(angle))/2-3.5,7,7));
                if (small) {
                    text(g,time,33,82,110,28,true,WHITE);
                    play(g,88,111,true);
                    icon(g,154,22,true);
                    icon(g,154,154,false);
                    if (alarm.active()) text(g,Ui.t("Sustur"),52,48,72,12,true,accent);
                    else if(alarm.unavailable())text(g,Ui.t("Ses aygıtı yok"),34,53,108,12,true,CardStyle.ROSE);
                    return;
                }
                play(g,59,59,false);
                text(g,time,117,63,181,39,false,WHITE);
                String label;
                if (alarm.active()) label=Ui.t("Alarmı sustur");
                else if (alarm.unavailable()) label=Ui.t("Ses aygıtı kullanılamıyor");
                else if (m.focus) label=(m.running()?"":m.active()?Ui.t("Durdu · "):"")+Ui.t(m.stage())+" · "+(m.phase()/2+1)+"/4";
                else if (m.watch) label=m.running()||preview?Ui.t("Kronometre"):m.active()?Ui.t("Duraklatıldı"):Ui.t("Başlatmaya hazır");
                else label=m.done()?Ui.t("Süre doldu"):m.active()&&!m.running()?Ui.t("Duraklatıldı"):TimeModel.editable(m.length())+(m.length()%60000==0?Ui.t(" dk"):Ui.t(" süre"));
                if(m.watch&&!m.laps().isEmpty()){
                    long last=m.laps().get(m.laps().size()-1);
                    text(g,Ui.t("Tur")+" "+m.laps().size()+"   "+TimeModel.clock(last,true),118,23,192,13,false,accent);
                }
                if(!m.watch&&!m.focus&&!alarm.active()&&!alarm.unavailable()&&!m.done())
                    label+="  ·  "+Ui.t(TimeChime.NAMES[option("sound",TimeChime.NAMES.length)]);
                if (!m.watch) {
                    String title=m.displayTopic();
                    if (title.isEmpty()) title=Ui.t("Zamanlayıcı");
                    text(g,title,118,25,182,13,false,MUTED);
                    icon(g,321,29,true);icon(g,321,85,false);
                } else icon(g,318,57,false);
                text(g,label,118,88,180,14,false,alarm.active()?accent:MUTED);
                if (m.focus) {
                    for(int i=0;i<4;i++) {
                        double share=i<m.phase()/2?1:i>m.phase()/2?0:m.studying()?1-fraction:1;
                        g.setColor(CardStyle.TRACK);g.fillRoundRect(119+i*40,99,35,5,5,5);
                        g.setColor(accent);if(share>0)g.fill(new RoundRectangle2D.Double(119+i*40,99,35*share,5,5,5));
                    }
                    pill(g,15,73,"25/5",PRESET,m.duration(0)==1500000 && m.duration(1)==300000);
                    pill(g,92,73,"50/10",PRESET+1,m.duration(0)==3000000 && m.duration(1)==600000);
                    pill(g,169,101,Ui.t("Günlük"),HISTORY,false);pill(g,274,64,Ui.t("Atla"),SKIP,false);
                } else if (m.watch) {
                    pill(g,15,102,Ui.t("Tur"),LAP,m.running());
                    pill(g,123,102,Ui.t("Turlar · ")+m.laps().size(),LAPS,false);
                    pill(g,231,106,Ui.t("Sıfırla"),RESET,false);
                } else {
                    for (int i=0;i<5;i++) pill(g,15+i*65,61,Integer.toString(PRESETS[i]),PRESET+i,m.length()==PRESETS[i]*60000L);
                }
            } finally {g.dispose();}
        }
        void ink(Graphics2D g,String time,long value,double fraction) {
            Color tint=m.focus?(m.studying()?Ink.lime:CardStyle.CYAN):Ink.orange;
            String label=m.focus?(m.studying()?m.displayTopic():Ui.t(m.stage())):TimeModel.editable(m.length())+(m.length()%60000==0?Ui.t(" dk"):"");
            if(!m.focus&&!m.displayTopic().isBlank())label=m.displayTopic();
            if(!m.running() && m.active())label=Ui.t("Duraklatıldı");
            if(m.done())label=Ui.t("Süre doldu");
            if(alarm.unavailable())label=Ui.t("Ses aygıtı yok");
            text(g,label,22,29,162,16,false,tint);
            text(g,time,19,78,174,48,false,WHITE);
            String context=m.focus?Ui.t(m.stage())+" · "+(m.phase()/2+1)+"/4":Ui.t(TimeChime.NAMES[option("sound",TimeChime.NAMES.length)]);
            if(m.running()&&!m.watch)context+="  ·  "+Ui.clock(Instant.ofEpochMilli(m.deadline()).atZone(ZoneId.systemDefault()));
            text(g,context,22,101,169,13,false,MUTED);
            if(m.focus){
                var leaves=(Graphics2D)g.create();
                double scale=1+Ink.demoTime(this)/18000.;
                leaves.translate(258,65);leaves.scale(scale,scale);
                if(m.studying())Ink.flower(leaves,0,0,1-fraction);
                else{
                    leaves.setStroke(new BasicStroke(4,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                    leaves.setColor(tint);leaves.draw(new Arc2D.Double(-48,-48,96,96,90,-360*fraction,Arc2D.OPEN));
                    leaves.fillRoundRect(-11,-20,8,40,8,8);leaves.fillRoundRect(4,-20,8,40,8,8);
                }
                leaves.dispose();
            }
            else Ink.dial(g,258,64,fraction);
            g.setColor(pressed==TOGGLE?tint.darker():tint);g.fillRoundRect(17,119,92,36,36,36);
            text(g,alarm.active()?Ui.t("Sustur"):m.running() || preview?Ui.t("Duraklat"):m.active()?Ui.t("Devam et"):Ui.t("Başlat"),20,142,86,14,true,Ink.black);
            icon(g,130,137,false);icon(g,166,137,true);
            if(m.focus) {
                text(g,"25",186,142,33,14,true,m.duration(0)==1500000?tint:WHITE);
                text(g,"50",221,142,32,14,true,m.duration(0)==3000000?tint:WHITE);
                text(g,Ui.t("Geçmiş"),254,142,52,12,true,WHITE);
                text(g,Ui.t("Atla"),307,142,33,12,true,WHITE);
            } else for(int i=0;i<5;i++)text(g,""+PRESETS[i],185+i*32,142,32,14,true,m.length()==PRESETS[i]*60000L?tint:WHITE);
        }
        void play(Graphics2D g,int x,int y,boolean small) {
            if (small || hover==TOGGLE||pressed==TOGGLE) {
                g.setColor(new Color(255,255,255,pressed==TOGGLE?95:hover==TOGGLE?50:25));
                g.fillOval(x-17,y-17,34,34);
            }
            g.setColor(WHITE);
            if (alarm.active()) g.fillRoundRect(x-7,y-7,14,14,4,4);
            else if (m.running() || preview) {
                g.fillRoundRect(x-8,y-10,6,20,4,4);g.fillRoundRect(x+2,y-10,6,20,4,4);
            } else {
                int size=small?7:11;
                g.fillPolygon(new int[]{x-size+3,x-size+3,x+size+3},new int[]{y-size-1,y+size+1,y},3);
            }
        }
        void icon(Graphics2D g,int x,int y,boolean edit) {
            g.setColor(new Color(255,255,255,pressed==(edit?EDIT:RESET)?90:hover==(edit?EDIT:RESET)?54:18));
            g.fillOval(x-14,y-14,28,28);
            g.setColor(WHITE);g.setStroke(new BasicStroke(1.4f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
            if (edit) {
                for(int j=-1;j<=1;j++) {
                    int k=j==0 ? 3:-3;
                    g.drawLine(x-7,y+j*5,x+7,y+j*5);g.fillOval(x+k-2,y+j*5-2,4,4);
                }
            } else {
                g.drawArc(x-6,y-6,12,12,85,-300);
                g.drawPolyline(new int[]{x+2,x-1,x+2},new int[]{y-9,y-6,y-3},3);
            }
        }
        void pill(Graphics2D g,int x,int w,String title,int cmd,boolean selected) {
            Color tint=m.watch?BLUE:m.focus?MINT:CardStyle.GOLD;
            g.setColor(pressed==cmd?(selected?tint.darker():CardStyle.TRACK):selected?tint:hover==cmd?CardStyle.TRACK:CardStyle.FIELD);
            g.fillRoundRect(x,121,w,36,18,18);
            text(g,title,x+4,144,w-8,13,true,selected?CardStyle.ON:WHITE);
        }
        static void text(Graphics2D g,String s,int x,int baseline,int w,int size,boolean center,Color color) {
            Font f=CardStyle.font(Font.BOLD,size);
            FontMetrics metrics=g.getFontMetrics(f);
            while (metrics.stringWidth(s)>w && size>12) metrics=g.getFontMetrics(f=f.deriveFont((float)--size));
            s=CardStyle.fit(metrics,s,w);
            g.setFont(f);g.setColor(color);
            g.drawString(s,x+(center?(w-metrics.stringWidth(s))/2:0),baseline);
        }

        void settings(){
            editor=new TimeEditor(m,compact(),option("sound",TimeChime.NAMES.length),option("repeat",TimeChime.DURATIONS.length),
                ()->{
                    long now=System.currentTimeMillis();pulse(now);
                    if(editor==null || !editor.commit(now))return;
                    closeEditor();changed.run();refresh();
                },this::closeEditor);
            add(editor);highlight(-1);revalidate();repaint();
        }
        void closeEditor(){
            if(editor==null)return;
            editor.close();remove(editor);editor=null;revalidate();repaint();requestFocusInWindow();
        }
        static JTable table(String... columns) {
            JTable table=new JTable(new DefaultTableModel(columns,0){
                public boolean isCellEditable(int row,int col) {return false;}
            });
            table.setRowHeight(30);table.setShowGrid(false);
            table.getTableHeader().setReorderingAllowed(false);
            table.setPreferredScrollableViewportSize(new Dimension(416,208));
            return table;
        }
        void showLaps() {
            JTable table=table(Ui.t("Tur"),Ui.t("Süre"),Ui.t("Toplam"));
            DefaultTableModel rows=(DefaultTableModel)table.getModel();
            List<Long> times=m.laps();
            for (int i=times.size()-1;i>=0;i--) {
                long ms=times.get(i);
                rows.addRow(new Object[]{i+1,TimeModel.clock(ms-(i==0?0:times.get(i-1)),true),TimeModel.clock(ms,true)});
            }
            JOptionPane.showMessageDialog(this,times.isEmpty()?Ui.t("Kronometre çalışırken Tur düğmesine bas."):new JScrollPane(table),
                    Ui.t("Tur süreleri"),JOptionPane.PLAIN_MESSAGE);
        }
        void showHistory() {
            m.history.flush();
            ZoneId zone=ZoneId.systemDefault();
            DateTimeFormatter format=Ui.pattern(Ui.monthFirst()?"EEEE, MMMM d, uuuu":"d MMMM uuuu · EEEE");
            LocalDate[] day={LocalDate.now(zone)};
            JButton before=new JButton("‹"),today=new JButton(Ui.t("Bugün")),after=new JButton("›");
            JLabel title=new JLabel(),summary=new JLabel();
            JTable table=table(Ui.t("Çalışma konusu"),Ui.t("Toplam süre"));
            table.getColumnModel().getColumn(0).setPreferredWidth(277);
            var rows=(DefaultTableModel)table.getModel();
            Runnable show=()->{
                title.setText(format.format(day[0]));
                after.setEnabled(day[0].isBefore(LocalDate.now(zone)));
                var totals=m.history.totals(day[0],zone,live,System.currentTimeMillis());
                long sum=totals.values().stream().mapToLong(Long::longValue).sum();
                rows.setRowCount(0);
                totals.entrySet().stream().sorted(Map.Entry.<String,Long>comparingByValue().reversed()).forEach(pair->
                        rows.addRow(new Object[]{pair.getKey(),TimeModel.clock(pair.getValue(),false)}));
                summary.setText(sum==0?Ui.t("Bu gün için kayıt yok"):totals.size()+Ui.t(" konu  •  ")+TimeModel.clock(sum,false)+Ui.t(" konu toplamı"));
            };
            before.addActionListener(e->{day[0]=day[0].minusDays(1);show.run();});
            after.addActionListener(e->{day[0]=day[0].plusDays(1);show.run();});
            today.addActionListener(e->{day[0]=LocalDate.now(zone);show.run();});
            show.run();
            JPanel navigation=new JPanel(new BorderLayout());
            JPanel step=new JPanel(new FlowLayout(FlowLayout.RIGHT,5,0));
            step.add(before);step.add(today);step.add(after);
            navigation.add(title);navigation.add(step,BorderLayout.EAST);
            JPanel body=new JPanel(new BorderLayout(0,13));
            body.add(navigation,BorderLayout.NORTH);body.add(new JScrollPane(table));body.add(summary,BorderLayout.SOUTH);
            if (m.history.warning()) {
                JPanel footer=new JPanel(new GridLayout(0,1,0,5));
                footer.add(summary);
                if(m.history.unreadable())footer.add(new JLabel(Ui.t("Bazı kayıtlar okunamadı.")));
                if(m.history.pending())footer.add(new JLabel(Ui.t("Kaydedilemeyen süre var. Günlüğü yeniden açarak dene.")));
                body.add(footer,BorderLayout.SOUTH);
            }
            JOptionPane.showMessageDialog(this,body,Ui.t("Günlük çalışma"),JOptionPane.PLAIN_MESSAGE);
        }
    }
}
