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
            disposed=true;ticker.stop();moment.stop();alarm.stop();if(editor!=null)editor.close();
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
            var tint=tint();OptionalLong end=m.expire(now);
            if (end.isPresent()) {
                closeEditor();
                changed.run();TaskFocus.changed();
                if (m.audible(end.getAsLong(),now)) {finish(tint);alarm.play(option("sound",TimeChime.NAMES.length),option("repeat",TimeChime.DURATIONS.length));}
                refresh();
            }else{
                pace();
                if(editor==null&&isShowing()&&!shielded&&!CardMotion.of(this).running()&&due(now))repaint();
                if(onPage()&&!shielded)total.repaint();
            }
        }
        /** What the last picture showed. */
        private String written="";
        private double drawn;
        private String look(long now){return TimeModel.clock(m.value(now),m.watch)+alarm.active()+alarm.unavailable()+m.done()+m.phase();}
        /** The ring of a long time moves by less than half a pixel in most steps. Nobody would see those pictures. */
        private boolean due(long now){return !look(now).equals(written)||Math.abs(share(m.value(now))-drawn)*RING*Math.PI>=.5;}
        private double share(long value){return m.watch?(value%60000)/60000.0:(double)value/m.length();}
        void refresh() {
            pace();
            if(editor==null&&isShowing()&&!shielded)repaint();
            if(onPage()&&!shielded)total.repaint();
        }
        private void pace() {
            if (!disposed && (m.running() || alarm.active())) {
                int interval=(!isShowing()&&!onPage()||editor!=null||shielded)?250:Ink.reduced?100:(m.watch||Ink.active(this)&&!m.focus)?16:50;
                if(ticker.getDelay()!=interval){ticker.setDelay(interval);ticker.setInitialDelay(interval);}
                if (!ticker.isRunning()) ticker.start();
            } else ticker.stop();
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
            return Ink.active(this)?x>=10&&x<186&&y>=12&&y<39:x>=106&&x<268&&y>=12&&y<38;
        }
        /** The controls below the time, from one inset to the other. Painting and pressing read the same places. */
        private record Place(int command,double x,double width){double end(){return x+width;}}
        private static final List<Place> WATCH=List.of(new Place(LAP,20,88),new Place(LAPS,116,88),new Place(RESET,212,88)),
            FOCUS=List.of(new Place(PRESET,20,64),new Place(PRESET+1,84,64),new Place(HISTORY,156,96),new Place(MORE,260,40)),
            TIMER=List.of(new Place(PRESET,20,46.4),new Place(PRESET+1,66.4,46.4),new Place(PRESET+2,112.8,46.4),new Place(PRESET+3,159.2,46.4),new Place(PRESET+4,205.6,46.4),new Place(MORE,260,40));
        private List<Place> places(){return m.watch?WATCH:m.focus?FOCUS:TIMER;}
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
                // The gap between two controls belongs to both halves.
                var all=places();int i=0;while(i<all.size()-1&&x>=(all.get(i).end()+all.get(i+1).x())/2)i++;
                return all.get(i).command();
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

        /** The line of the ring in its middle. Its outer edge keeps the inset of the cards. */
        private static final double RING=76,MIDDLE=60;
        private static final int COLUMN=116,KEYS=112,HIGH=36;
        private Color tint(){return m.focus&&!m.studying()?BLUE:MINT;}
        // A finished round closes its ring and draws a check, once and only for whoever sees it.
        private static final long MOMENT=1_600_000_000L;
        private final Timer moment=new Timer((int)(MOMENT/1_000_000),e->refresh());
        private long finished;
        private Color finish=MINT;
        private void finish(Color tint){finished=System.nanoTime();finish=tint;moment.setRepeats(false);moment.restart();}
        private boolean closing(){return finished!=0&&System.nanoTime()-finished<MOMENT&&!m.running();}
        /** What the keyboard does is there at once. */
        private double glide(double moving,double goal){return keyed&&isFocusOwner()?goal:moving;}
        private double ringAt,ringMoved;
        private List<Object> ringCause;
        /** How much of the ring is lit. Time turns it without any help. Only what somebody did to it travels:
         * another length, a new start, the end of a round. */
        private double ring(CardMotion motion,double share,boolean closing){
            List<Object> cause=List.of(m.revision(),m.length(),closing);
            if(ringCause!=null&&!cause.equals(ringCause)&&Math.abs(share-ringAt)>.01)ringMoved+=share-ringAt;
            ringCause=cause;ringAt=share;
            return Math.max(0,Math.min(1,glide(share+motion.travel("ring",ringMoved)-ringMoved,share)));
        }
        /** The time rolls digit by digit. A long one gets smaller as a whole, so nothing is cut. */
        private void time(Graphics2D g,CardMotion motion,String time,double x,double baseline,double room){
            int dot=m.watch?time.lastIndexOf('.'):-1;String whole=dot<0?time:time.substring(0,dot),rest=dot<0?"":time.substring(dot);
            var small=CardStyle.font(Font.BOLD,24);
            double wide=RollingDigits.width(g,CardLook.Role.HERO.font,whole),tail=rest.isEmpty()?0:RollingDigits.width(g,small,rest)+1,size=Math.min(1,room/(wide+tail));
            var line=(Graphics2D)g.create();line.translate(x,baseline);line.scale(size,size);
            motion.appear(line,motion.arrive(0,8),wide/2,-16);motion.number(line,"time",CardLook.Role.HERO,WHITE,whole,0,0);
            if(!rest.isEmpty()){line.setFont(small);line.setColor(MUTED);ToolTime.steady(line,rest,wide+1,0,true);}
            line.dispose();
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
                var motion=CardMotion.of(this).frame(!preview);boolean closing=closing();
                double fraction=share(value);written=look(now);drawn=fraction;
                double ring=ring(motion,closing?1:fraction,closing),lit=ring*motion.arrive(1,8);
                if (!m.watch && Ink.active(this)) {
                    ink(g,motion,time,lit,(1-ring)*motion.arrive(1,8),closing);return;
                }
                Color accent=closing?finish:tint();
                g.setStroke(new BasicStroke(4,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                g.setColor(CardLook.TRACK);g.draw(new Ellipse2D.Double(MIDDLE-RING/2,MIDDLE-RING/2,RING,RING));
                g.setColor(accent);
                if(lit>0)g.draw(new Arc2D.Double(MIDDLE-RING/2,MIDDLE-RING/2,RING,RING,90,-360*lit,Arc2D.OPEN));
                if(!closing){
                    // The mark of now at the end of the line.
                    double angle=2*Math.PI*lit;
                    g.setColor(WHITE);g.fill(new Ellipse2D.Double(MIDDLE+RING/2*Math.sin(angle)-4,MIDDLE-RING/2*Math.cos(angle)-4,8,8));
                }
                play(g,motion,closing);
                time(g,motion,time,COLUMN-1,m.focus?72:74,CardLook.ROOM-COLUMN+CardLook.INSET);
                String label;
                if (alarm.active()) label=Ui.t("Alarmı sustur");
                else if (alarm.unavailable()) label=Ui.t("Ses aygıtı kullanılamıyor");
                else if (m.focus) label=(m.running()?"":m.active()?Ui.t("Durdu · "):"")+Ui.t(m.stage())+" · "+(m.phase()/2+1)+"/4";
                else if (m.watch) label=m.running()||preview?Ui.t("Kronometre"):m.active()?Ui.t("Duraklatıldı"):Ui.t("Başlatmaya hazır");
                else label=m.done()?Ui.t("Süre doldu"):m.active()&&!m.running()?Ui.t("Duraklatıldı"):TimeModel.editable(m.length())+(m.length()%60000==0?Ui.t(" dk"):Ui.t(" süre"));
                if(!m.watch&&!m.focus&&!alarm.active()&&!alarm.unavailable()&&!m.done())
                    label+="  ·  "+Ui.t(TimeChime.NAMES[option("sound",TimeChime.NAMES.length)]);
                var words=(Graphics2D)g.create();motion.appear(words,motion.arrive(2,8),COLUMN,60);
                if(m.watch){
                    int laps=m.laps().size();double turn=glide(motion.travel("laps",laps),laps),in=Math.max(0,Math.min(1,1-Math.abs(laps-turn)));
                    if(laps>0){
                        // The newest lap comes up from below the one before.
                        var lap=(Graphics2D)words.create();if(in<1)lap.setComposite(AlphaComposite.SrcOver.derive((float)(in*motion.arrive(2,8))));
                        text(lap,Ui.t("Tur")+" "+laps+"   "+TimeModel.clock(m.laps().get(laps-1),true),COLUMN,(int)Math.round(30+6*(1-in)),184,13,false,MUTED);lap.dispose();
                    }
                }else if(m.focus)topic(words,motion,COLUMN-9,14,22,161,13,null);
                else text(words,m.topic().isEmpty()?Ui.t("Zamanlayıcı"):m.topic(),COLUMN,30,184,13,false,MUTED);
                text(words,label,COLUMN,m.focus?89:95,184,13,false,alarm.active()?accent:MUTED);
                if(m.focus)for(int i=0;i<4;i++){
                    double part=i<m.phase()/2?1:i>m.phase()/2?0:m.studying()?1-fraction:1;
                    CardLook.bar(words,COLUMN+i*47,96,43,4,part,accent);
                }
                words.dispose();
                keys(g,motion);
            } finally {g.dispose();}
        }
        /** The row of controls. The lengths share one bed, and the plate of the chosen one slides under the words. */
        private void keys(Graphics2D g,CardMotion motion){
            var all=places();int chosen=-1,lengths=0;
            for(var place:all)if(place.command()>=PRESET){
                lengths++;int i=place.command()-PRESET;
                if(m.focus?m.duration(0)==(i==0?1500000:3000000)&&m.duration(1)==(i==0?300000:600000):m.length()==PRESETS[i]*60000L)chosen=i;
            }
            if(lengths>0){
                var bed=(Graphics2D)g.create();motion.appear(bed,motion.arrive(3,8),160,KEYS+HIGH/2.);
                double wide=all.get(0).width(),end=all.get(lengths-1).end();
                bed.setColor(CardLook.RAISED);bed.fill(new RoundRectangle2D.Double(CardLook.INSET,KEYS,end-CardLook.INSET,HIGH,24,24));
                if(chosen>=0)plate=all.get(chosen).x();
                double at=glide(motion.travel("plate",plate),plate),on=motion.fade("plate.on",chosen>=0?1:0);
                bed.setColor(CardLook.alpha(CardLook.ACTIVE,on));bed.fill(new RoundRectangle2D.Double(at+2,KEYS+2,wide-4,HIGH-4,20,20));
                for(int i=0;i<lengths;i++){
                    var place=all.get(i);double over=motion.fade("key"+place.command(),i==chosen||hover==place.command()||pressed==place.command()?1:0);
                    word(bed,m.focus?i==0?"25/5":"50/10":""+PRESETS[i],place,CardLook.mix(MUTED,WHITE,over),pressed==place.command());
                }
                bed.dispose();
            }
            for(int i=lengths;i<all.size();i++){
                var place=all.get(i);int command=place.command();var key=(Graphics2D)g.create();
                motion.appear(key,motion.arrive(4+i-lengths,8),place.x()+place.width()/2,KEYS+HIGH/2.);
                if(pressed==command)press(key,place.x()+place.width()/2,KEYS+HIGH/2.);
                // While the time runs a lap is the next thing to do.
                double over=motion.fade("key"+command,hover==command||pressed==command?1:0),main=command==LAP?motion.fade("lap",m.running()?1:0):0;
                key.setColor(CardLook.mix(CardLook.mix(CardLook.RAISED,CardLook.ACTIVE,over),over>.5?CardStyle.raised(MINT):MINT,main));
                key.fill(new RoundRectangle2D.Double(place.x(),KEYS,place.width(),HIGH,24,24));
                if(command==MORE)dots(key,place.x()+place.width()/2,KEYS+HIGH/2.);
                else word(key,Ui.t(command==HISTORY?"Günlük":command==LAP?"Tur":command==RESET?"Sıfırla":"Turlar · ")+(command==LAPS?m.laps().size():""),place,CardLook.mix(WHITE,CardStyle.ON,main),false);
                key.dispose();
            }
        }
        private double plate=CardLook.INSET;
        private static void press(Graphics2D g,double x,double y){g.translate(x,y);g.scale(.97,.97);g.translate(-x,-y);}
        private static void word(Graphics2D g,String words,Place place,Color color,boolean pressed){
            var own=(Graphics2D)g.create();if(pressed)press(own,place.x()+place.width()/2,KEYS+HIGH/2.);
            var font=CardStyle.font(Font.BOLD,13);own.setFont(font);own.setColor(color);
            own.drawString(words,(float)(place.x()+(place.width()-own.getFontMetrics().getStringBounds(words,own).getWidth())/2),KEYS+HIGH/2f+4.7f);own.dispose();
        }
        void ink(Graphics2D g,CardMotion motion,String time,double lit,double bloom,boolean closing) {
            Color tint=tint();
            String state=alarm.unavailable()?Ui.t("Ses aygıtı yok"):m.done()?Ui.t("Süre doldu"):!m.running()&&m.active()?Ui.t("Duraklatıldı"):null;
            var words=(Graphics2D)g.create();motion.appear(words,motion.arrive(2,8),CardLook.INSET,60);
            if(m.focus)topic(words,motion,m.studying()?11:10,14,24,168,15,m.studying()?null:tint);
            else text(words,state!=null?state:m.topic().isBlank()?TimeModel.editable(m.length())+(m.length()%60000==0?Ui.t(" dk"):""):m.topic(),20,31,170,15,false,MUTED);
            String context=m.focus?(state==null?Ui.t(m.stage()):state)+" · "+(m.phase()/2+1)+"/4":Ui.t(TimeChime.NAMES[option("sound",TimeChime.NAMES.length)]);
            if(m.running()&&!m.watch)context+="  ·  "+Ui.clock(Instant.ofEpochMilli(m.deadline()).atZone(ZoneId.systemDefault()));
            text(words,context,20,98,180,13,false,MUTED);words.dispose();
            time(g,motion,time,19,77,186);
            // The picture ends at the inset, as the row below it does.
            var picture=(Graphics2D)g.create();picture.translate(258,62);
            double check=motion.fade("check",closing?1:0),scale=.86*(1+Ink.demoTime(this)/18000.);
            if(m.focus&&m.studying()&&!closing){picture.scale(scale,scale);Ink.flower(picture,0,0,bloom);}
            else if(m.focus||closing){
                picture.setStroke(new BasicStroke(4,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                picture.setColor(CardLook.TRACK);picture.draw(new Ellipse2D.Double(-40,-40,80,80));
                picture.setColor(closing?finish:tint);if(lit>0)picture.draw(new Arc2D.Double(-40,-40,80,80,90,-360*lit,Arc2D.OPEN));
                if(!closing){picture.fill(new RoundRectangle2D.Double(-10,-15,7,30,6,6));picture.fill(new RoundRectangle2D.Double(3,-15,7,30,6,6));}
            }else{picture.scale(.86,.86);Ink.dial(picture,0,0,lit);}
            picture.dispose();check(g,258,62,1.25,check,closing);
            double run=run(motion),over=motion.fade("key"+TOGGLE,hover==TOGGLE||pressed==TOGGLE?1:0);
            var main=(Graphics2D)g.create();motion.appear(main,motion.arrive(3,8),63,KEYS+18);if(pressed==TOGGLE)press(main,63,KEYS+18);
            main.setColor(CardLook.mix(tint,CardStyle.raised(tint),over));main.fill(new RoundRectangle2D.Double(20,KEYS,86,HIGH,24,24));
            // The word for the next press pushes the other one out, upwards to start and downwards to stop.
            String rest=Ui.t(m.active()?"Devam et":"Başlat");
            if(alarm.active())text(main,Ui.t("Sustur"),23,135,80,14,true,Ink.black);
            else for(boolean going:new boolean[]{false,true}){
                double seen=going?run:1-run;if(seen<=.01)continue;
                var word=(Graphics2D)main.create();if(seen<1)word.setComposite(AlphaComposite.SrcOver.derive((float)(seen*motion.arrive(3,8))));
                word.translate(0,(going?1:-1)*7*(1-seen));text(word,going?Ui.t("Duraklat"):rest,23,135,80,14,true,Ink.black);word.dispose();
            }
            main.dispose();
            var others=(Graphics2D)g.create();motion.appear(others,motion.arrive(5,8),200,KEYS+18);
            if(m.focus) {
                for(int i=0;i<2;i++)length(others,motion,i,i==0?"25":"50",112+i*32,30,m.duration(0)==(i==0?1500000:3000000),tint);
                text(others,Ui.t("Geçmiş"),182,135,76,14,true,CardLook.mix(MUTED,WHITE,motion.fade("key"+HISTORY,hover==HISTORY||pressed==HISTORY?1:0)));
            }else for(int i=0;i<5;i++)length(others,motion,i,""+PRESETS[i],111+i*29,29,m.length()==PRESETS[i]*60000L,tint);
            if(pressed==MORE)press(others,282,KEYS+18);
            others.setColor(CardLook.mix(CardLook.RAISED,CardLook.ACTIVE,motion.fade("key"+MORE,hover==MORE||pressed==MORE?1:0)));
            others.fill(new RoundRectangle2D.Double(264,KEYS,HIGH,HIGH,24,24));dots(others,282,KEYS+18);others.dispose();
        }
        private void length(Graphics2D g,CardMotion motion,int i,String words,int x,int width,boolean chosen,Color tint){
            double over=motion.fade("key"+(PRESET+i),hover==PRESET+i||pressed==PRESET+i?1:0);
            text(g,words,x,135,width,15,true,motion.tint("length"+i,chosen?tint:CardLook.mix(MUTED,WHITE,over)));
        }
        /** What the time is for, or the break that is running. The shape says that it can be pressed. */
        private void topic(Graphics2D g,CardMotion motion,int x,int y,int height,int most,int size,Color rest){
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
            // At rest it stands on the card like the other words. Under the pointer its plate shows that it can be pressed.
            double plate=motion.fade("topic",over?1:0);
            if(plate>0){g.setColor(CardLook.alpha(pressed==TOPIC?CardLook.ACTIVE:CardLook.RAISED,plate));g.fill(shape);}
            if(empty){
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
        private double run(CardMotion motion){double goal=m.running()||preview?1:0;return glide(motion.fade("run",goal),goal);}
        /** One sign in the middle of the ring. The two halves of the triangle become the two bars and back again. */
        void play(Graphics2D original,CardMotion motion,boolean closing) {
            var g=(Graphics2D)original.create();if(pressed==TOGGLE)press(g,MIDDLE,MIDDLE);
            double over=motion.fade("key"+TOGGLE,hover==TOGGLE||pressed==TOGGLE?1:0),check=motion.fade("check",closing?1:0),run=run(motion);
            if(over>0){g.setColor(CardLook.alpha(pressed==TOGGLE?CardLook.ACTIVE:CardLook.RAISED,over));g.fill(new Ellipse2D.Double(MIDDLE-30,MIDDLE-30,60,60));}
            check(g,MIDDLE,MIDDLE,1,check,closing);
            double seen=(1-check)*motion.arrive(2,8);
            if(seen>0){
                g.setColor(CardLook.alpha(WHITE,seen));
                if(alarm.active())g.fill(new RoundRectangle2D.Double(MIDDLE-9,MIDDLE-9,18,18,6,6));
                else{
                    // One shape of two parts, so no seam shows while it gets its light.
                    var both=new Path2D.Double(Path2D.WIND_NON_ZERO);
                    for(int side=0;side<2;side++){
                        double[] sign=SIGN[side],bars=SIGN[side+2];
                        for(int i=0;i<8;i+=2){
                            double x=MIDDLE+sign[i]+(bars[i]-sign[i])*run,y=MIDDLE+sign[i+1]+(bars[i+1]-sign[i+1])*run;
                            if(i==0)both.moveTo(x,y);else both.lineTo(x,y);
                        }
                        both.closePath();
                    }
                    g.fill(both);
                }
            }
            g.dispose();
        }
        private static final double[][] SIGN={{-8,-12.5,2,-6.25,2,6.25,-8,12.5},{1.5,-6.56,12,0,12,0,1.5,6.56},{-9,-11,-3,-11,-3,11,-9,11},{3,-11,9,-11,9,11,3,11}};
        /** A check that draws itself and leaves as a whole. */
        private void check(Graphics2D original,double x,double y,double size,double share,boolean comes){
            if(share<=0)return;
            var g=(Graphics2D)original.create();g.translate(x,y);g.scale(size,size);
            g.setColor(comes?finish:CardLook.alpha(finish,share));g.setStroke(new BasicStroke(4,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
            // Two lines of 9.9 and 19.1. The second begins where the first ends.
            double way=(comes?share:1)*29,first=Math.min(1,way/9.9),second=Math.max(0,(way-9.9)/19.1);
            var line=new Path2D.Double();line.moveTo(-12,1);line.lineTo(-12+7*first,1+7*first);if(second>0)line.lineTo(-5+13.5*second,8-13.5*second);g.draw(line);g.dispose();
        }
        private static void dots(Graphics2D g,double x,double y){
            g.setColor(WHITE);for(int i=-1;i<=1;i++)g.fill(new Ellipse2D.Double(x+6*i-1.9,y-1.9,3.8,3.8));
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
