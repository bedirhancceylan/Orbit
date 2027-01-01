package orbit;

import javax.swing.*;
import javax.swing.Timer;
import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.nio.file.Path;
import java.time.*;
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
        return shielded || live.stream().anyMatch(m->m.data.containsKey("time.session"));
    }
    static boolean focusing(){return live.stream().anyMatch(m->m.running()&&m.studying());}
    static Rhythm.Goal goal(){return goal;}
    static Rhythm.Week week(LocalDate day){return Rhythm.week(history,live,ZoneId.systemDefault(),System.currentTimeMillis(),shielded,day,Ui.first());}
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
    /** What a countdown keeps for now and then. Empty for the stopwatch, which shows all it has. */
    static JPopupMenu more(JComponent card){
        var menu=new JPopupMenu();
        if(card instanceof Card c&&!c.m.watch)for(int command:c.m.focus?new int[]{Card.EDIT,Card.SKIP,Card.RESET}:new int[]{Card.EDIT,Card.RESET}){
            // Starting over stands apart, so nobody meets it by accident.
            if(command==Card.RESET)menu.addSeparator();
            menu.add(c.description(command)).addActionListener(e->c.action(command));
        }
        return menu;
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
        // The keyboard is in use here, not only the mouse.
        private boolean keyed;
        @Override public javax.accessibility.AccessibleContext getAccessibleContext(){
            if(accessibleContext==null)accessibleContext=new ClockAccess();
            return accessibleContext;
        }
        private final class ClockAccess extends AccessibleJComponent implements javax.accessibility.AccessibleAction {
            @Override public String getAccessibleName(){
                String topic=m.focus?StudyTopics.named(m.topic()):null;
                return (m.watch?Ui.t("Kronometre"):m.focus?Ui.t(m.stage()):Ui.t("Zamanlayıcı"))
                    +(topic==null?"":" · "+topic)+" · "+TimeModel.clock(m.value(System.currentTimeMillis()),m.watch);
            }
            @Override public javax.accessibility.AccessibleAction getAccessibleAction(){return this;}
            private int[] actions(){
                if(preview||disposed||editor!=null||shielded)return new int[0];
                if(alarm.active())return new int[]{TOGGLE};
                if(m.watch)return new int[]{TOGGLE,LAP,LAPS,RESET};
                return m.focus?new int[]{TOGGLE,TOPIC,EDIT,RESET,HISTORY,SKIP,PRESET,PRESET+1}:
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
        static final int TOGGLE=0,EDIT=1,RESET=2,HISTORY=3,SKIP=4,LAP=5,LAPS=6,TOPIC=7,MORE=8,PRESET=10;
        Card(TimeModel model,Runnable changed,boolean preview) {
            m=model;this.changed=changed;this.preview=preview;
            setOpaque(false);
            setPreferredSize(WidgetSize.WIDE.size());
            setLayout(new BorderLayout());
            ticker=new Timer(50,e->pulse(System.currentTimeMillis()));
            ticker.setCoalesce(true);
            if (preview) return;
            if (m.focus) m.attach(System.currentTimeMillis(),shielded);
            TimerGate.register(m,this);
            if(m.running()||m.focus)TaskFocus.changed();
            setFocusable(true);
            addHierarchyListener(e->{if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0)refresh();});
            if(!m.watch){
                registerKeyboardAction(e->action(EDIT),KeyStroke.getKeyStroke("ENTER"),WHEN_FOCUSED);
                registerKeyboardAction(e->action(TOPIC),KeyStroke.getKeyStroke("F2"),WHEN_FOCUSED);
                for(String key:new String[]{"CONTEXT_MENU","shift F10"})
                    registerKeyboardAction(e->action(MORE),KeyStroke.getKeyStroke(key),WHEN_FOCUSED);
            }
            addFocusListener(new FocusAdapter(){
                public void focusGained(FocusEvent e){
                    if(e.getCause()==FocusEvent.Cause.TRAVERSAL_FORWARD||e.getCause()==FocusEvent.Cause.TRAVERSAL_BACKWARD)keyed=true;
                    repaint();
                }
                public void focusLost(FocusEvent e){repaint();}
            });
            addKeyListener(new KeyAdapter(){
                public void keyPressed(KeyEvent e){if(!keyed){keyed=true;repaint();}}
            });
            setToolTipText("");
            MouseAdapter pointer=new MouseAdapter(){
                public void mousePressed(MouseEvent e){
                    keyed=false;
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
                int interval=(!isShowing()&&!onPage()||editor!=null||shielded)?250:Ink.reduced?100:(m.watch||Ink.active(this)&&!m.focus)?16:50;
                if(ticker.getDelay()!=interval){ticker.setDelay(interval);ticker.setInitialDelay(interval);}
                if (!ticker.isRunning()) ticker.start();
            } else ticker.stop();
            if(editor==null&&isShowing()&&!shielded)repaint();
            if(onPage()&&!shielded)total.repaint();
        }
        void highlight(int hit) {
            if (hover==hit) return;
            hover=hit;
            setCursor(Cursor.getPredefinedCursor(hit<0 ? Cursor.DEFAULT_CURSOR:Cursor.HAND_CURSOR));
            repaint();
        }
        /** Every coordinate below belongs to a wide card at its natural size. */
        private Point local(int x,int y){
            return new Point(x*WidgetSize.WIDTH/Math.max(1,getWidth()),y*WidgetSize.WIDE.height/Math.max(1,getHeight()));
        }
        @Override public boolean tracksPress(Point point){
            if(editor!=null||preview||disposed)return false;
            Point at=local(point.x,point.y);int x=at.x,y=at.y;
            if(y<9||y>159||x<10||x>310)return false;
            if(onTopic(x,y))return true;
            if(Ink.active(this)&&!m.watch)return y>=104||x<=176&&y>=18;
            return y>=111||x<=102&&y<98||!m.watch&&y>=23&&y<=76;
        }
        /** The place of the topic. Ring, time, icons and pills start outside it. */
        private boolean onTopic(int x,int y){
            if(!m.focus)return false;
            return Ink.active(this)?x>=14&&x<186&&y>=11&&y<37:x>=106&&x<268&&y>=8&&y<33;
        }
        int hit(MouseEvent e) {
            if(editor!=null)return -1;
            if (alarm.active()) return TOGGLE;
            Point at=local(e.getX(),e.getY());int x=at.x,y=at.y;
            if (onTopic(x,y)) return TOPIC;
            if (Ink.active(this) && !m.watch) {
                if(y<104)return EDIT;
                if(x<104)return TOGGLE;
                if(m.focus)return x<143?PRESET:x<176?PRESET+1:x<262?HISTORY:MORE;
                return x>=262?MORE:PRESET+Math.max(0,Math.min(4,(x-111)/29));
            }
            if (y>=111) {
                if (m.watch) return x<109 ? LAP:x<205 ? LAPS:RESET;
                if (m.focus) return x<83 ? PRESET:x<153 ? PRESET+1:x<249 ? HISTORY:MORE;
                int place=Math.max(0,Math.min(5,(x-13)/49));return place==5?MORE:PRESET+place;
            }
            if (x<104) return TOGGLE;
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
                case EDIT->Ui.t(m.focus?"Süre, konu ve alarm sesi":"Süre, etiket ve alarm sesi");
                // The word in front keeps a name with a tag from being read as markup.
                case TOPIC->{
                    String topic=StudyTopics.named(m.topic());
                    yield topic==null?Ui.t("Ne için çalıştığını yaz"):Ui.t("Konu: ")+topic;
                }
                case RESET->Ui.t("Sıfırla");
                case LAP->Ui.t("Tur kaydet");
                case LAPS->Ui.t("Tur sürelerini gör");
                case HISTORY->Ui.t("Konuya göre günlük çalışma");
                case SKIP->Ui.t("Sonraki aşamaya geç");
                case MORE->Ui.t("Kart işlemleri");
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
            if (cmd==TOPIC) {settings();editor.subject();return;}
            if (cmd==HISTORY) {showHistory();return;}
            if (cmd==LAPS) {showLaps();return;}
            if (cmd==MORE) {
                var menu=more(this);var size=menu.getPreferredSize();
                menu.show(this,getWidth()-18-size.width,getHeight()-14);return;
            }
            if(cmd>=PRESET && m.active()){
                settings();editor.preset(m.focus?(cmd==PRESET?25:50):PRESETS[cmd-PRESET]);return;
            }
            if ((cmd==RESET || cmd>=PRESET) && m.active()) {
                CardSheet.ask(CardSheet.surface(this),m.focus?"Tur sıfırlansın mı?":"Süre sıfırlansın mı?",
                    m.focus?"Geçen çalışma süresi kaydedilir.":m.watch?"Ölçülen süre ve turlar silinir.":"Sayaç başa döner.","Sıfırla",()->{
                        // The time may have run out and ring below the question. The answer still counts.
                        if(!disposed&&!shielded)apply(cmd,System.currentTimeMillis());
                    });
                return;
            }
            apply(cmd,now);
        }
        private void apply(int cmd,long now) {
            if (cmd==RESET || cmd>=PRESET) {
                m.reset(now);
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
                Cards.quality(g);
                g.scale(getWidth()/(double)WidgetSize.WIDTH,getHeight()/(double)WidgetSize.WIDE.height);
                if(isFocusOwner()){
                    g.setColor(CardStyle.CYAN);g.setStroke(new BasicStroke(2));
                    g.drawRoundRect(5,5,309,157,60,60);
                }
                long now=System.currentTimeMillis();
                long value=m.value(now);
                if(preview)value=m.watch?186_510L:m.focus?715000L:202000L;
                String time=TimeModel.clock(value,m.watch);
                Color accent=alarm.active()?CardStyle.ROSE:m.watch?BLUE:m.focus?(m.studying()?MINT:CardStyle.CYAN):CardStyle.GOLD;
                double fraction=m.watch ? (value%60000)/60000.0:(double)value/m.length();
                if (!m.watch && Ink.active(this)) {
                    ink(g,time,value,fraction);return;
                }
                int diameter=80,x=18,y=16;
                g.setStroke(new BasicStroke(4.2f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                g.setColor(CardStyle.TRACK);g.drawOval(x,y,diameter,diameter);
                g.setPaint(new GradientPaint(x,y,accent.brighter(),x+diameter,y+diameter,accent));
                g.draw(new Arc2D.Double(x,y,diameter,diameter,90,-360*fraction,Arc2D.OPEN));
                double angle=2*Math.PI*fraction;
                g.setColor(accent);
                g.fill(new Ellipse2D.Double(x+diameter*(1+Math.sin(angle))/2-3.5,
                    y+diameter*(1-Math.cos(angle))/2-3.5,7,7));
                play(g,58,56);
                text(g,time,112,m.focus?64:60,m.watch?190:160,39,false,WHITE);
                String label;
                if (alarm.active()) label=Ui.t("Alarmı sustur");
                else if (alarm.unavailable()) label=Ui.t("Ses aygıtı kullanılamıyor");
                else if (m.focus) label=(m.running()?"":m.active()?Ui.t("Durdu · "):"")+Ui.t(m.stage())+" · "+(m.phase()/2+1)+"/4";
                else if (m.watch) label=m.running()||preview?Ui.t("Kronometre"):m.active()?Ui.t("Duraklatıldı"):Ui.t("Başlatmaya hazır");
                else label=m.done()?Ui.t("Süre doldu"):m.active()&&!m.running()?Ui.t("Duraklatıldı"):TimeModel.editable(m.length())+(m.length()%60000==0?Ui.t(" dk"):Ui.t(" süre"));
                if(m.watch&&!m.laps().isEmpty()){
                    long last=m.laps().get(m.laps().size()-1);
                    text(g,Ui.t("Tur")+" "+m.laps().size()+"   "+TimeModel.clock(last,true),113,23,160,13,false,accent);
                }
                if(!m.watch&&!m.focus&&!alarm.active()&&!alarm.unavailable()&&!m.done())
                    label+="  ·  "+Ui.t(TimeChime.NAMES[option("sound",TimeChime.NAMES.length)]);
                if (!m.watch) {
                    if (m.focus) topic(g,111,9,22,156,13,null);
                    else text(g,m.topic().isEmpty()?Ui.t("Zamanlayıcı"):m.topic(),113,24,186,13,false,MUTED);
                }
                text(g,label,113,m.focus?86:83,160,14,false,alarm.active()?accent:MUTED);
                if (m.focus) {
                    for(int i=0;i<4;i++) {
                        double share=i<m.phase()/2?1:i>m.phase()/2?0:m.studying()?1-fraction:1;
                        g.setColor(CardStyle.TRACK);g.fillRoundRect(114+i*38,97,33,5,5,5);
                        g.setColor(accent);if(share>0)g.fill(new RoundRectangle2D.Double(114+i*38,97,33*share,5,5,5));
                    }
                    pill(g,15,66,"25/5",PRESET,m.duration(0)==1500000 && m.duration(1)==300000);
                    pill(g,85,66,"50/10",PRESET+1,m.duration(0)==3000000 && m.duration(1)==600000);
                    pill(g,155,92,Ui.t("Günlük"),HISTORY,false);pill(g,251,55,"",MORE,false);dots(g,278.5,133);
                } else if (m.watch) {
                    pill(g,15,92,Ui.t("Tur"),LAP,m.running());
                    pill(g,111,92,Ui.t("Turlar · ")+m.laps().size(),LAPS,false);
                    pill(g,207,99,Ui.t("Sıfırla"),RESET,false);
                } else {
                    for (int i=0;i<5;i++) pill(g,15+i*49,45,Integer.toString(PRESETS[i]),PRESET+i,m.length()==PRESETS[i]*60000L);
                    pill(g,260,45,"",MORE,false);dots(g,282.5,133);
                }
            } finally {g.dispose();}
        }
        void ink(Graphics2D g,String time,long value,double fraction) {
            Color tint=m.focus?(m.studying()?Ink.lime:CardStyle.CYAN):Ink.orange;
            String state=alarm.unavailable()?Ui.t("Ses aygıtı yok"):m.done()?Ui.t("Süre doldu"):!m.running()&&m.active()?Ui.t("Duraklatıldı"):null;
            if(m.focus)topic(g,m.studying()?19:12,12,24,164,15,m.studying()?null:tint);
            else text(g,state!=null?state:m.topic().isBlank()?TimeModel.editable(m.length())+(m.length()%60000==0?Ui.t(" dk"):""):m.topic(),22,29,150,16,false,tint);
            text(g,time,19,m.focus?76:75,162,47,false,WHITE);
            String context=m.focus?(state==null?Ui.t(m.stage()):state)+" · "+(m.phase()/2+1)+"/4":Ui.t(TimeChime.NAMES[option("sound",TimeChime.NAMES.length)]);
            if(m.running()&&!m.watch)context+="  ·  "+Ui.clock(Instant.ofEpochMilli(m.deadline()).atZone(ZoneId.systemDefault()));
            text(g,context,22,97,156,13,false,MUTED);
            if(m.focus){
                var leaves=(Graphics2D)g.create();
                double scale=1+Ink.demoTime(this)/18000.;
                leaves.translate(243,63);leaves.scale(scale,scale);
                if(m.studying())Ink.flower(leaves,0,0,1-fraction);
                else{
                    leaves.setStroke(new BasicStroke(4,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                    leaves.setColor(tint);leaves.draw(new Arc2D.Double(-48,-48,96,96,90,-360*fraction,Arc2D.OPEN));
                    leaves.fillRoundRect(-11,-20,8,40,8,8);leaves.fillRoundRect(4,-20,8,40,8,8);
                }
                leaves.dispose();
            }
            else Ink.dial(g,243,62,fraction);
            g.setColor(pressed==TOGGLE?tint.darker():tint);g.fillRoundRect(17,113,86,36,36,36);
            text(g,alarm.active()?Ui.t("Sustur"):m.running() || preview?Ui.t("Duraklat"):m.active()?Ui.t("Devam et"):Ui.t("Başlat"),20,136,80,14,true,Ink.black);
            if(m.focus) {
                text(g,"25",112,136,30,15,true,m.duration(0)==1500000?tint:WHITE);
                text(g,"50",144,136,30,15,true,m.duration(0)==3000000?tint:WHITE);
                text(g,Ui.t("Geçmiş"),182,136,76,14,true,WHITE);
            }else for(int i=0;i<5;i++)text(g,""+PRESETS[i],111+i*29,136,29,15,true,m.length()==PRESETS[i]*60000L?tint:WHITE);
            g.setColor(new Color(255,255,255,pressed==MORE?90:hover==MORE?54:18));g.fillRoundRect(266,113,36,36,36,36);dots(g,284,131);
        }
        /** What the time is for, or the break that is running. The shape says that it can be pressed. */
        private void topic(Graphics2D g,int x,int y,int height,int most,int size,Color rest){
            String name=preview?"CS 301":StudyTopics.named(m.topic());
            boolean empty=rest==null&&name==null,over=hover==TOPIC||pressed==TOPIC;
            int slot=preview?0:colors().preview(name,System.currentTimeMillis());
            var font=CardStyle.font(Font.BOLD,empty?size-1:size);
            var metrics=g.getFontMetrics(font);
            boolean key=keyed&&isFocusOwner();
            int lead=rest!=null?10:empty?24:23,room=most-(key?27:0);
            name=CardStyle.fit(metrics,rest!=null?Ui.t(m.stage()):empty?Ui.t("Konu ekle"):name,room-lead-10);
            int width=lead+metrics.stringWidth(name)+10;
            var shape=new RoundRectangle2D.Double(x,y,width,height,height,height);
            if(over||!empty&&rest==null){
                g.setColor(pressed==TOPIC?new Color(0x465063):over?CardStyle.TRACK:CardStyle.FIELD);g.fill(shape);
            }
            if(empty){
                g.setColor(over?WHITE:new Color(0x7d8696));
                g.setStroke(new BasicStroke(1,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND,1,new float[]{3,3},0));
                g.draw(new RoundRectangle2D.Double(x+.5,y+.5,width-1,height-1,height-1,height-1));
                g.setColor(over?WHITE:MUTED);g.setStroke(new BasicStroke(1.6f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                double cx=x+14,cy=y+height/2.;
                g.draw(new Line2D.Double(cx-3.5,cy,cx+3.5,cy));g.draw(new Line2D.Double(cx,cy-3.5,cx,cy+3.5));
            }else if(rest==null)TopicInk.dot(g,slot,x+9,y+height/2.-4,8,WHITE);
            g.setFont(font);g.setColor(rest!=null?rest:empty&&!over?MUTED:WHITE);
            g.drawString(name,x+lead,(float)(y+height/2.+font.getSize2D()*.36));
            if(!key)return;
            g.setColor(CardStyle.CYAN);g.setStroke(new BasicStroke(1.5f));g.draw(shape);
            g.setFont(CardStyle.font(Font.BOLD,11));
            g.drawString("F2",x+width+7,(float)(y+height/2.+4));
        }
        private StudyTopics.Palette colors(){return m.history.palette(live,System.currentTimeMillis());}
        void play(Graphics2D g,int x,int y) {
            if (hover==TOGGLE||pressed==TOGGLE) {
                g.setColor(new Color(255,255,255,pressed==TOGGLE?95:hover==TOGGLE?50:25));
                g.fillOval(x-17,y-17,34,34);
            }
            g.setColor(WHITE);
            if (alarm.active()) g.fillRoundRect(x-7,y-7,14,14,4,4);
            else if (m.running() || preview) {
                g.fillRoundRect(x-8,y-10,6,20,4,4);g.fillRoundRect(x+2,y-10,6,20,4,4);
            } else {
                int size=11;
                g.fillPolygon(new int[]{x-size+3,x-size+3,x+size+3},new int[]{y-size-1,y+size+1,y},3);
            }
        }
        private static void dots(Graphics2D g,double x,double y){
            g.setColor(WHITE);for(int i=-1;i<=1;i++)g.fill(new Ellipse2D.Double(x+6*i-1.9,y-1.9,3.8,3.8));
        }
        void pill(Graphics2D g,int x,int w,String title,int cmd,boolean selected) {
            Color tint=m.watch?BLUE:m.focus?MINT:CardStyle.GOLD;
            g.setColor(pressed==cmd?(selected?tint.darker():CardStyle.TRACK):selected?tint:hover==cmd?CardStyle.TRACK:CardStyle.FIELD);
            g.fillRoundRect(x,115,w,36,18,18);
            text(g,title,x+3,138,w-6,13,true,selected?CardStyle.ON:WHITE);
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
            editor=new TimeEditor(m,option("sound",TimeChime.NAMES.length),option("repeat",TimeChime.DURATIONS.length),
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
        /** The newest lap first, the quickest and the slowest one in colour. */
        void showLaps() {
            if(CardSheet.open(CardSheet.surface(this)))return;
            List<Long> times=m.laps();var list=new RowList(24,3);
            long[] single=new long[times.size()];for(int i=0;i<single.length;i++)single[i]=times.get(i)-(i==0?0:times.get(i-1));
            long best=Arrays.stream(single).min().orElse(0),worst=Arrays.stream(single).max().orElse(0);
            for(int i=single.length-1;i>=0;i--){
                Color tint=single.length<3?WHITE:single[i]==best?MINT:single[i]==worst?CardStyle.ROSE:WHITE;
                var lap=Tools.text(TimeModel.clock(single[i],true),14,tint);var whole=Tools.text(TimeModel.clock(times.get(i),true),13,MUTED);
                lap.setHorizontalAlignment(SwingConstants.RIGHT);whole.setHorizontalAlignment(SwingConstants.RIGHT);
                var row=Tools.grid(1,3,Tools.text(Ui.t("Tur ")+(i+1),13,MUTED),lap,whole);
                row.getAccessibleContext().setAccessibleName(Ui.t("Tur ")+(i+1)+", "+lap.getText()+", "+Ui.t("Toplam")+" "+whole.getText());list.append(row);
            }
            if(times.isEmpty())list.empty("Saat ve sayaç","Henüz tur yok","Kronometre çalışırken Tur’a bas.");
            total=new Total();CardSheet.show(CardSheet.surface(this),"Tur süreleri",total,list);refresh();
        }
        private Total total;
        private boolean onPage(){return total!=null&&total.isShowing();}
        /** The page with the laps covers the time. It goes on in the head of the page, from the same clock
         * and in the same digits. It ends at a fixed edge and every digit has the same room, so it stands still. */
        private final class Total extends JComponent {
            Total(){Ui.tip(this,"Toplam");}
            private String time(){return TimeModel.clock(m.value(System.currentTimeMillis()),true);}
            @Override public javax.accessibility.AccessibleContext getAccessibleContext(){
                if(accessibleContext==null)accessibleContext=new AccessibleJComponent(){
                    @Override public String getAccessibleName(){return Ui.t("Toplam")+" "+time();}
                    @Override public javax.accessibility.AccessibleRole getAccessibleRole(){return javax.accessibility.AccessibleRole.LABEL;}
                };
                return accessibleContext;
            }
            @Override protected void paintComponent(Graphics original){
                var g=(Graphics2D)original.create();Cards.quality(g);String time=time();
                int size=22;double wide;
                do{g.setFont(CardStyle.font(Font.BOLD,size));wide=ToolTime.steady(g,time,0,0,false);}while(wide>getWidth()&&--size>=12);
                var metrics=g.getFontMetrics();g.setColor(WHITE);
                ToolTime.steady(g,time,getWidth()-wide,(getHeight()+metrics.getAscent()-metrics.getDescent())/2.,true);g.dispose();
            }
        }
        void showHistory() {
            m.history.flush();
            StudyDay.open(this,m.history,live);
        }
    }
}
