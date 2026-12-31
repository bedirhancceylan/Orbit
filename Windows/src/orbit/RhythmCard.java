package orbit;

import java.awt.*;
import java.awt.event.HierarchyEvent;
import java.awt.geom.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.List;
import java.util.function.Supplier;
import javax.swing.*;

/** R1-07. One native wide panel. The plot, daily rows and goal editor never open the catalogue. */
final class RhythmCard extends JPanel {
    private static final Color FG=new Color(0xf7f9fc),SUB=new Color(0xbbc2cf),FILL=new Color(0x2a333e),
        ACCENT=new Color(0x91f5d2),ON=new Color(0x0d211c),ICE=new Color(0x96daff),
        GOAL=new Color(0xc0a8ff),LINE=new Color(0x495162),ERROR=new Color(0xffad97);
    private static final DateTimeFormatter TIME=DateTimeFormatter.ofPattern("HH.mm",Tools.tr);
    private static final Set<RhythmCard> views=Collections.newSetFromMap(new WeakHashMap<>());
    private static final String FACE=GraphicsEnvironment.isHeadless()?Font.DIALOG:"Segoe UI";
    private final Tools.Card host;
    private final Rhythm.Goal goal;
    private final Supplier<Rhythm.Week> source;
    private Rhythm.Week week;
    private enum Mode { SUMMARY, DETAIL, EDIT }
    private Mode mode=Mode.SUMMARY;
    private LocalDate selected;
    private int currentGoal;
    private boolean goalError;
    private JScrollPane rows;
    private Editor draft;
    private Rhythm.Goal.Snapshot revision;

    static void changed(){
        for(var view:List.copyOf(views))if(!view.host.closed()&&view.isShowing())view.refresh();
    }
    RhythmCard(Tools.Card host){
        this(host,host.preview?new Rhythm.Goal(null):TimeCards.goal(),host.preview?RhythmCard::example:TimeCards::week);
    }
    RhythmCard(Tools.Card host,Rhythm.Goal goal,Supplier<Rhythm.Week> source){
        super(null);this.host=host;this.goal=goal;this.source=source;
        setOpaque(false);host.setBorder(null);host.add(this);
        if(!host.preview){
            host.addHierarchyListener(e->{
                if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)==0)return;
                if(isShowing()&&!host.closed()){views.add(this);refresh();}
                else views.remove(this);
            });
            host.tick(1000,this::refresh);
        }
        refresh();
        Ui.on(host,()->{
            if(mode!=Mode.EDIT)rebuild();
            else{
                for(Component child:getComponents()){
                    if("heading".equals(child.getName()))((JLabel)child).setText(Ui.t("Hedef belirle"));
                    if("back".equals(child.getName()))((JButton)child).setText(Ui.t("‹ Geri"));
                }
                draft.input.getAccessibleContext().setAccessibleName(Ui.t("Hedef, dakika"));
                draft.clear.setText(Ui.t("Sil"));draft.clear.getAccessibleContext().setAccessibleName(Ui.t("Hedefi sil"));
                draft.validateInput();
            }
        });
    }
    // Design's illustrative week exists only in the inert preview. No history, accounts or files are opened.
    private static Rhythm.Week example(){
        // Minutes and topics in the order of each day. Null is a day before the first record.
        Object[][] plan={null,{45,""},{40,"CS 301",35,"CS 310"},{},{70,"CS 310",30,""},{65,"CS 301"},{55,"CS 301",35,"CS 310",40,"CS 301"}};
        var zone=ZoneId.of("Europe/Istanbul");
        LocalDate date=LocalDate.of(2026,12,23);
        var days=new ArrayList<Rhythm.Day>();
        for(var parts:plan){
            var spans=new ArrayList<Rhythm.Span>();
            long at=date.atTime(9,0).atZone(zone).toInstant().toEpochMilli(),net=0;
            for(int i=0;parts!=null&&i<parts.length;i+=2){
                long length=(int)parts[i]*60000L;
                spans.add(new Rhythm.Span(at,at+length,(String)parts[i+1]));at+=length;net+=length;
            }
            days.add(new Rhythm.Day(date,parts!=null,net,List.copyOf(spans)));
            date=date.plusDays(1);
        }
        return new Rhythm.Week(Rhythm.Status.READY,zone,List.copyOf(days));
    }
    private Rhythm.Day chosen(){
        if(selected!=null)for(var day:week.days())if(day.date().equals(selected))return day;
        selected=null;
        return week.today();
    }
    void refresh(){
        Rhythm.Week next=source.get();
        var preference=goal.snapshot();
        if(next.equals(week)&&preference==revision)return;
        revision=preference;
        int previousGoal=currentGoal;
        boolean failed=goalError;
        Mode previousMode=mode;
        currentGoal=preference.minutes();goalError=preference.unreadable();
        if(next.status()==Rhythm.Status.LOCKED){mode=Mode.SUMMARY;selected=null;}
        if(mode==Mode.DETAIL&&next.status()!=Rhythm.Status.READY)mode=Mode.SUMMARY;
        if(mode==Mode.DETAIL&&next.days().stream().noneMatch(day->day.date().equals(selected)))mode=Mode.SUMMARY;
        if(week!=null && mode!=Mode.EDIT && week.status()==Rhythm.Status.READY &&
                next.status()==Rhythm.Status.READY && next.today().date().equals(week.today().date()) &&
                previousGoal==currentGoal && !goalError && !failed && previousMode==mode && week.zone().equals(next.zone())){
            if(mode==Mode.SUMMARY){
                week=next;updateHeadline(week.today());
                long top=top();
                for(var component:getComponents())if(component instanceof Column column)column.update(top);
                repaint();
                return;
            }
            if(mode==Mode.DETAIL && week.colors().equals(next.colors()) &&
                    chosen().equals(next.days().get(week.days().indexOf(chosen())))){
                week=next;return;
            }
        }
        week=next;
        if(mode==Mode.EDIT){if(draft!=null&&draft.before!=preference)draft.validateInput();return;}
        rebuild();
    }
    private void rebuild(){
        Component focus=KeyboardFocusManager.getCurrentKeyboardFocusManager().getFocusOwner();
        String restore=focus!=null&&SwingUtilities.isDescendingFrom(focus,this)?focus.getName():null;
        int scroll=rows==null?0:rows.getVerticalScrollBar().getValue();
        rows=null;draft=null;removeAll();
        switch(mode){
            case SUMMARY->summary();
            case DETAIL->detail();
            case EDIT->draft=new Editor();
        }
        revalidate();repaint();
        if(rows!=null&&scroll>0)rows.getVerticalScrollBar().setValue(scroll);
        if(restore!=null)focus(restore);
    }
    private void focus(String name){
        for(Component c:getComponents())if(name.equals(c.getName())){c.requestFocusInWindow();break;}
    }
    private static Font face(int size,boolean bold){return new Font(FACE,bold?Font.BOLD:Font.PLAIN,size);}
    private <T extends JComponent>T put(T child,String name,int x,int y,int w,int h){
        child.setBounds(x,y,w,h);child.setName(name);add(child);return child;
    }
    private static JLabel text(String value,int size,boolean bold,Color color){
        JLabel l=Tools.text(value,size,color);l.setFont(face(size,bold));return l;
    }
    /** Ends at the right edge of its place, with room for the wider letters of a scaled screen. */
    private static final int SPARE=4;
    private static JLabel right(JLabel label){
        label.setHorizontalAlignment(SwingConstants.RIGHT);label.setBorder(BorderFactory.createEmptyBorder(0,0,0,SPARE));return label;
    }
    private static String amount(long ms){
        return ms>0&&ms<60000?Ui.t("<1 dk"):ms/60000+Ui.t(" dk");
    }
    private static String duration(Rhythm.Day day){return day.known()?amount(day.net()):Ui.t("Kayıt yok");}
    private static String full(Rhythm.Day day){return Ui.date(day.date());}
    static String hour(long at,ZoneId zone){
        var local=Instant.ofEpochMilli(at).atZone(zone);
        return (Ui.amPm()?Ui.clock(local):TIME.format(local))+shift(local);
    }
    /** Tells the two passes of a repeated hour apart, so an end never looks earlier than its start. */
    static String shift(ZonedDateTime local){
        if(local.getZone().getRules().getValidOffsets(local.toLocalDateTime()).size()<2)return "";
        return " "+local.getOffset().getId().replaceFirst(":00$","");
    }
    static long scale(Rhythm.Week week,int goalMinutes){
        long highest=week.days().stream().filter(Rhythm.Day::known).mapToLong(Rhythm.Day::net).max().orElse(0);
        return Math.max(1,Math.max(goalMinutes*60000L,highest));
    }
    private long top(){return scale(week,currentGoal);}
    private String scaleCaption(){
        return Ui.t("7 gün · En çok ")+amount(top());
    }
    private void updateHeadline(Rhythm.Day today){
        int width=0;
        for(var component:getComponents())if(component instanceof JLabel label){
            if("net".equals(component.getName())){
                label.setText(duration(today));width=label.getPreferredSize().width+2;
                label.setBounds(17,39,width,39);
            }else if("caption".equals(component.getName()))label.setBounds(27+width,53,RIGHT-27-width,22);
            else if("scale".equals(component.getName()))label.setText(scaleCaption());
        }
    }
    private void headline(Rhythm.Day day,String caption){
        JLabel value=text(duration(day),31,true,FG);int width=value.getPreferredSize().width+2;
        int y=mode==Mode.DETAIL?42:39;
        put(value,"net",17,y,width,39);
        if(day.known())put(text(caption,13,false,SUB),"caption",27+width,y+14,RIGHT-27-width,22);
    }
    private JButton action(String label,String key,int x,int y,int w,Runnable perform){
        JButton b=new JButton(label){
            @Override protected void paintComponent(Graphics original){
                Graphics2D g=(Graphics2D)original.create();
                Cards.quality(g);
                String label=getText();
                boolean apply="save".equals(key),flat="back".equals(key)||"delete".equals(key);
                int width=getWidth(),height=getHeight();
                if(!isEnabled()&&!apply)g.setComposite(AlphaComposite.SrcOver.derive(.56f));
                boolean hover=getModel().isRollover()||getModel().isPressed();
                if(!flat||hover){
                    g.setColor(apply?(isEnabled()?ACCENT:new Color(0x303744)):hover?LINE:FILL);
                    g.fillRoundRect(0,0,width,height,18,18);
                }
                boolean dash="edit".equals(key)&&currentGoal>0;
                g.setFont(getFont());
                int tx=(width-g.getFontMetrics().stringWidth(label)-(dash?23:0))/2;
                if(dash){
                    dashes(g,tx,tx+17,height/2);tx+=23;
                }
                g.setColor(apply?(isEnabled()?ON:new Color(0xd3d9e4)):flat?SUB:FG);
                g.drawString(label,tx,(height+g.getFontMetrics().getAscent()-g.getFontMetrics().getDescent())/2);
                if(isFocusOwner()){g.setColor(apply?ON:ACCENT);g.setStroke(new BasicStroke(2));g.drawRoundRect(1,1,width-2,height-2,17,17);}
                g.dispose();
            }
        };
        style(b);b.setFont(face(12,true));b.addActionListener(e->{if(!host.preview&&!host.closed())perform.run();});
        return put(b,key,x,y,w,28);
    }
    private static void style(JButton b){
        b.setBorder(null);b.setOpaque(false);b.setContentAreaFilled(false);b.setFocusPainted(false);
        b.setRolloverEnabled(true);b.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
    }
    private static void dashes(Graphics2D g,int from,int to,double y){
        g.setStroke(new BasicStroke(1.5f,BasicStroke.CAP_BUTT,BasicStroke.JOIN_MITER,10,new float[]{4,3},0));
        g.setColor(new Color(0x10141b));g.draw(new Line2D.Double(from,y+1,to,y+1));
        g.setColor(GOAL);g.draw(new Line2D.Double(from,y,to,y));
    }
    /** The right edge of the content and the width of one day. */
    private static final int RIGHT=304,COLUMN=41;
    private void summary(){
        put(text("Çalışma ritmi",15,true,FG),"title",17,11,150,28);
        boolean locked=week.status()==Rhythm.Status.LOCKED;
        if(!locked&&!host.preview){
            String label=goalError?Ui.t("Hedefi düzelt"):currentGoal==0?Ui.t("Hedef belirle"):currentGoal+Ui.t(" dk");
            int w=getFontMetrics(face(12,true)).stringWidth(label)+(currentGoal==0?22:46);
            JButton change=action(label,"edit",RIGHT-w,12,w,()->{mode=Mode.EDIT;rebuild();focus("minutes");});
            change.getAccessibleContext().setAccessibleName(currentGoal==0?label:Ui.t("Hedef belirle · ")+label);
        }
        if(week.status()!=Rhythm.Status.READY){
            boolean warning=week.status()==Rhythm.Status.UNREADABLE;
            JLabel state=text(locked?"":warning?Ui.t("Okunamadı"):Ui.t("Kayıt yok"),16,false,!locked&&warning?ERROR:SUB);
            state.setHorizontalAlignment(SwingConstants.CENTER);
            state.setIcon(new Mark(locked?"lock":warning?"warning":"calendar"));state.setIconTextGap(12);
            if(locked)state.getAccessibleContext().setAccessibleName(Ui.t("Kilitli"));
            put(state,"status",17,43,RIGHT-17,96);return;
        }
        headline(week.today(),Ui.t("Bugün"));
        if(currentGoal==0&&!host.preview){
            put(right(text(scaleCaption(),12,false,SUB)),"scale",134,53,RIGHT+SPARE-134,22);
        }
        long top=top();
        Rhythm.Day picked=chosen();
        for(int i=0;i<7;i++){
            Rhythm.Day day=week.days().get(i);
            JButton column=new Column(i,day==picked,top);
            column.addActionListener(e->{
                if(!host.preview&&!host.closed()){selected=day.date();mode=Mode.DETAIL;rebuild();focus("back");}
            });
            put(column,"day"+i,17+COLUMN*i,77,COLUMN,87);
        }
    }
    private final class Column extends JButton implements CardGestures.DragRegion {
        private final int index;
        private final boolean today,picked;
        private long max;
        private final ResultMotion level=ResultMotion.of(this);
        private double previous;
        private Rhythm.Day day;
        Column(int index,boolean picked,long max){
            this.index=index;this.today=index==6;this.picked=picked;style(this);update(max);
        }
        void update(long max){
            var next=week.days().get(index);
            if(day!=null&&day.net()>0&&next.net()>0&&this.max>0&&max>0){
                double from=(double)day.net()/this.max,to=(double)next.net()/max;
                if(Math.abs(from-to)>.000001){
                    previous=ResultMotion.between(previous,from,level.fraction());level.start();
                }
            }else level.stop();
            this.max=max;this.day=next;
            var title=new StringBuilder(full(day)+" · "+duration(day));
            for(var share:topics())title.append(", ").append(StudyTopics.title(share.topic())).append(' ').append(amount(share.net()));
            setToolTipText(title.toString());getAccessibleContext().setAccessibleName(title.toString());
        }
        /** Empty while there is nothing to tell apart. */
        private List<StudyTopics.Share> topics(){
            var shares=StudyTopics.rounded(StudyTopics.shares(day.pieces()));
            return shares.stream().allMatch(share->share.topic()==null)?List.of():shares;
        }
        @Override public JToolTip createToolTip(){
            var lines=Tools.grid(0,1,Tools.row(text(full(day),12,true,FG),text(duration(day),12,true,FG)));
            for(var share:topics()){
                var name=text("",12,false,share.topic()==null?SUB:FG);
                name.setIcon(new TopicInk.Dot(week.colors().slot(share.topic())));name.setIconTextGap(7);
                name.setText(CardStyle.fit(name.getFontMetrics(name.getFont()),StudyTopics.title(share.topic()),190));
                lines.add(Tools.row(name,text(amount(share.net()),12,true,FG)));
            }
            return new Brief(this,lines);
        }
        @Override public boolean tracksDrag(Point where){return true;}
        @Override protected void paintComponent(Graphics original){
            Graphics2D g=(Graphics2D)original.create();Cards.quality(g);
            if(getModel().isRollover()&&!host.preview){g.setColor(new Color(255,255,255,15));g.fillRoundRect(1,0,COLUMN-2,87,12,12);}
            g.setColor(LINE);g.fillRect(0,63,COLUMN,1);
            if(day.net()>0){
                double h=63.*ResultMotion.between(previous,(double)day.net()/max,level.fraction());
                TopicInk.bar(g,day.pieces(),week.colors(),COLUMN/2.-9.5,63-h,19,h);
            }else{
                String value=day.known()?"0":"—";g.setColor(SUB);g.setFont(face(13,false));
                g.drawString(value,COLUMN/2-g.getFontMetrics().stringWidth(value)/2,55);
            }
            String label=Ui.weekdays()[Math.floorMod(day.date().getDayOfWeek().getValue()-Ui.first().getValue(),7)];
            if(picked){g.setColor(FG);g.fillRoundRect(COLUMN/2-15,68,30,19,12,12);}
            g.setColor(picked?ON:today?ICE:SUB);g.setFont(face(12,true));
            g.drawString(label,COLUMN/2-g.getFontMetrics().stringWidth(label)/2,82);
            if(isFocusOwner()){g.setColor(ACCENT);g.setStroke(new BasicStroke(2));g.drawRoundRect(1,1,COLUMN-2,85,12,12);}
            g.dispose();
        }
    }
    /** The day in words, on the surface of the card. A name is painted as text and never read as markup. */
    private static final class Brief extends JToolTip {
        Brief(JComponent owner,JComponent lines){
            setComponent(owner);setLayout(new BorderLayout());add(lines);
            setBorder(BorderFactory.createCompoundBorder(BorderFactory.createLineBorder(LINE),BorderFactory.createEmptyBorder(8,11,9,11)));
        }
        @Override public Dimension getPreferredSize(){
            var size=getLayout().preferredLayoutSize(this);size.width+=3*SPARE;return size;
        }
        @Override protected void paintComponent(Graphics g){g.setColor(new Color(0x1b212b));g.fillRect(0,0,getWidth(),getHeight());}
    }
    @Override protected void paintChildren(Graphics original){
        super.paintChildren(original);
        if(mode!=Mode.SUMMARY||currentGoal<=0||goalError||week.status()!=Rhythm.Status.READY)return;
        long top=top();
        Graphics2D g=(Graphics2D)original.create();Cards.quality(g);
        dashes(g,20,RIGHT-3,140-63.*currentGoal*60000/top);g.dispose();
    }
    private void header(String label){
        boolean editing=mode==Mode.EDIT;
        action(Ui.t("‹ Geri"),"back",10,12,61,()->{
            int index=week.status()==Rhythm.Status.READY?week.days().indexOf(chosen()):6;
            mode=Mode.SUMMARY;rebuild();focus(editing?"edit":"day"+index);
        });
        put(right(text(label,15,true,FG)),"heading",76,12,RIGHT+SPARE-76,28);
    }
    private void detail(){
        var day=chosen();header(full(day));headline(day,Ui.t("Net süre"));
        long length=day.lengthMinutes(week.zone());
        var notes=new ArrayList<String>();
        if(day.overlap()>0)notes.add(amount(day.overlap())+(day.triple()?Ui.t(" düşüldü"):Ui.t(" ortak")));
        if(length!=1440){
            notes.add(Ui.en()&&length%60==0?length/60+"-hour day":
                (day.date().equals(week.today().date())?Ui.t("Bugün "):"")+
                (length%60==0?length/60+Ui.t(" saat"):length+Ui.t(" dk")));
            if(currentGoal>length)notes.add(Ui.t("Hedef bu günü aşıyor"));
        }
        int y=85,height=35;
        if(!notes.isEmpty()){
            JLabel note=right(text(String.join(" · ",notes),12,false,ICE));
            int width=note.getPreferredSize().width,left=17,taken=0;
            Component caption=null;
            for(var child:getComponents()){
                if("net".equals(child.getName()))left=27+child.getWidth();
                if("caption".equals(child.getName())){caption=child;taken=child.getPreferredSize().width+12;}
            }
            int free=RIGHT+SPARE-left;
            if(width<=free-taken)put(note,"adjustment",RIGHT+SPARE-width,56,width,22);
            else if(caption!=null&&width<=free){
                // Two short lines beside the number leave the list its two whole rows.
                caption.setBounds(left,44,RIGHT-left,18);put(note,"adjustment",left,62,width,18);
            }else{
                // The shorter list shows one row and the name of the next, never half a line.
                height=40;
                note.setHorizontalAlignment(SwingConstants.LEFT);note.setBorder(null);
                put(note,"adjustment",17,78,RIGHT+SPARE-17,18);y=96;
                if(note.getPreferredSize().width>RIGHT-17)note.setFont(face(11,false));
            }
            if(day.overlap()>0)note.getAccessibleContext().setAccessibleDescription(Ui.t("Aynı anda geçen süre bir kez sayıldı."));
        }
        if(day.spans().isEmpty())return;
        JPanel list=Tools.panel(null);list.setLayout(new BoxLayout(list,BoxLayout.Y_AXIS));
        for(var span:day.spans()){
            String topic=StudyTopics.named(span.topic()),name=StudyTopics.title(topic);
            JLabel subject=text("",13,true,topic==null?SUB:FG);subject.setText(name);subject.setToolTipText(name.replace('<','‹'));
            subject.setIcon(new TopicInk.Dot(week.colors().slot(topic)));subject.setIconTextGap(8);
            JLabel times=text(hour(span.from(),week.zone())+" – "+hour(span.to(),week.zone()),12,false,SUB);
            times.setBorder(BorderFactory.createEmptyBorder(0,16,1,0));
            JPanel words=Tools.panel(new BorderLayout());words.add(subject,BorderLayout.NORTH);words.add(times,BorderLayout.SOUTH);
            JLabel minutes=right(text(amount(span.duration()),13,true,FG));
            if(height>35)minutes.setVerticalAlignment(SwingConstants.TOP);
            JPanel row=Tools.row(words,minutes);
            row.setMaximumSize(new Dimension(Integer.MAX_VALUE,height));row.setPreferredSize(new Dimension(240,height));
            row.setBorder(BorderFactory.createMatteBorder(1,0,0,0,LINE));list.add(row);
        }
        list.add(Box.createVerticalGlue());
        rows=Tools.scroll(list);rows.setHorizontalScrollBarPolicy(ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
        rows.getVerticalScrollBar().setUnitIncrement(height);
        put(rows,"rows",17,y,RIGHT-17,155-y);
    }
    private final class Editor {
        final Rhythm.Goal.Snapshot before=goal.snapshot();
        final JTextField input;
        final JLabel hint;
        final JButton apply,clear;
        boolean touched,failed,removing,reload;
        Editor(){
            header(Ui.t("Hedef belirle"));
            input=Tools.input(before.minutes()==0?"":""+before.minutes(),"");
            input.getAccessibleContext().setAccessibleName(Ui.t("Hedef, dakika"));
            input.setHorizontalAlignment(SwingConstants.CENTER);input.setFont(face(29,true));input.setBackground(FILL);
            put(input,"minutes",82,48,126,51);
            put(text("dk",21,false,SUB),"unit",216,48,59,51);
            hint=put(text("",12,false,SUB),"hint",17,113,136,31);hint.setLabelFor(input);
            clear=action(Ui.t("Sil"),"delete",153,114,46,()->persist(0));
            clear.getAccessibleContext().setAccessibleName(Ui.t("Hedefi sil"));
            apply=action(Ui.t("Kaydet"),"save",200,114,RIGHT-200,this::submit);
            Tools.listen(input,()->{touched=true;failed=false;removing=false;validateInput();});
            input.addActionListener(e->{
                if(conflict()){validateInput();input.requestFocusInWindow();return;}
                submit();
            });
            input.registerKeyboardAction(e->{
                if(this==draft&&!host.busy()){mode=Mode.SUMMARY;rebuild();focus("edit");}
            },KeyStroke.getKeyStroke("ESCAPE"),WHEN_FOCUSED);
            input.selectAll();validateInput();
        }
        boolean conflict(){return goal.snapshot()!=before;}
        void validateInput(){
            if(host.busy())return;
            boolean changed=conflict();reload=changed;
            var problem=Rhythm.Goal.problem(input.getText());
            boolean valid=problem==Rhythm.Goal.Problem.NONE;
            boolean canSave=valid&&Rhythm.Goal.parse(input.getText())!=before.minutes();
            String message=changed?Ui.t("Hedef değişti"):failed?Ui.t("Kaydedilemedi"):switch(problem){
                case EMPTY->touched?Ui.t("Dakika gir"):Ui.t("1–1440 dakika");
                case WHOLE->Ui.t("Tam sayı gir");
                case MIN->Ui.t("En az 1 dk");
                case MAX->Ui.t("En çok 1440 dk");
                case NONE->Ui.t("1–1440 dakika");
            };
            boolean error=changed||failed||!valid&&touched;
            hint.setText(message);hint.setForeground(error?ERROR:SUB);hint.setIcon(error?new Mark("warning",14):null);
            input.putClientProperty("orbit.error",error);input.repaint();
            input.getAccessibleContext().setAccessibleDescription(message);
            input.setEnabled(!changed);
            clear.setVisible(before.minutes()>0&&!changed);
            clear.setEnabled(!changed&&before.minutes()>0);
            apply.setText(changed?Ui.t("Yeniden yükle"):failed?Ui.t("Tekrar dene"):Ui.t("Kaydet"));
            apply.setEnabled(changed||canSave||failed&&removing);
        }
        void submit(){
            if(host.closed()||host.busy()||this!=draft)return;
            if(conflict()){
                if(reload){rebuild();focus("minutes");}
                else validateInput();
                return;
            }
            if(failed&&removing){persist(0);return;}
            touched=true;validateInput();
            if(!apply.isEnabled()){
                input.requestFocusInWindow();
                input.getAccessibleContext().firePropertyChange(
                    javax.accessibility.AccessibleContext.ACCESSIBLE_DESCRIPTION_PROPERTY,null,hint.getText());
                return;
            }
            persist(Rhythm.Goal.parse(input.getText()));
        }
        void persist(int minutes){
            if(host.closed()||host.preview||host.busy()||this!=draft)return;
            if(conflict()){validateInput();return;}
            if(minutes==before.minutes())return;
            int start=input.getSelectionStart(),end=input.getSelectionEnd();
            removing=minutes==0;
            for(Component child:getComponents())child.setEnabled(false);
            host.async(()->goal.save(minutes,before),value->{
                if(this==draft){
                    revision=goal.snapshot();mode=Mode.SUMMARY;currentGoal=revision.minutes();goalError=revision.unreadable();
                    week=source.get();rebuild();focus("edit");
                }
                changed();
            },()->{
                if(this!=draft)return;
                for(Component child:getComponents())if("back".equals(child.getName())||child instanceof JLabel)child.setEnabled(true);
                failed=true;validateInput();input.select(start,end);focus("minutes");
            });
        }
    }
    private record Mark(String name,int size) implements Icon {
        Mark(String name){this(name,24);}
        public int getIconWidth(){return size;}
        public int getIconHeight(){return size;}
        public void paintIcon(Component c,Graphics graphics,int x,int y){
            var g=(Graphics2D)graphics.create();Cards.quality(g);g.translate(x,y);g.scale(size/24.,size/24.);
            g.setColor(c.getForeground());g.setStroke(new BasicStroke(1.8f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
            switch(name){
                case "lock"->{g.drawRoundRect(4,10,16,12,5,5);g.drawArc(7,2,10,14,0,180);g.drawLine(12,15,12,17);}
                case "warning"->{g.drawOval(2,2,20,20);g.drawLine(12,7,12,13);g.drawLine(12,17,12,17);}
                default->{g.drawRoundRect(3,5,18,16,4,4);g.drawLine(3,10,21,10);g.drawLine(8,3,8,7);g.drawLine(16,3,16,7);}
            }
            g.dispose();
        }
    }
}
