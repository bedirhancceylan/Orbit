package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.List;
import java.util.function.Function;
import javax.swing.*;

/** R1-07. One day with its goal, its week or its hours, the week in one sentence and the topics of the day.
 * The list of a day and the goal editor open on the card itself and never open the catalogue. */
final class RhythmCard extends JPanel {
    private static final Color FG=CardStyle.FG,SUB=CardStyle.SUB,FILL=new Color(0x2a333e),
        ACCENT=CardStyle.MINT,GOAL=CardStyle.VIOLET,LINE=new Color(0x495162),WRONG=new Color(0xffad97),CLEAR=new Color(0,0,0,0);
    private static final DateTimeFormatter TIME=DateTimeFormatter.ofPattern("HH.mm",Tools.tr);
    private static final Set<RhythmCard> views=Collections.newSetFromMap(new WeakHashMap<>());
    private final Tools.Card host;
    private final Rhythm.Goal goal;
    /** The week that holds a day. Null stands for today. */
    private final Function<LocalDate,Rhythm.Week> source;
    private Rhythm.Week week;
    private enum Mode { SUMMARY, DETAIL, EDIT }
    private Mode mode=Mode.SUMMARY;
    /** Null while the card follows the calendar. */
    private LocalDate selected;
    private int currentGoal;
    private boolean goalError,hourly;
    /** The topic that stands out, and what had the keyboard before another page opened. */
    private String bright,origin="menu";
    private Summary summary;
    private JScrollPane rows;
    private Editor draft;
    private Rhythm.Goal.Snapshot revision;

    static void changed(){
        for(var view:List.copyOf(views))if(!view.host.closed()&&view.isShowing())view.refresh();
    }
    RhythmCard(Tools.Card host){
        this(host,host.preview?Rhythm.Goal.sample(90):TimeCards.goal(),host.preview?day->example():TimeCards::week);
    }
    RhythmCard(Tools.Card host,Rhythm.Goal goal,Function<LocalDate,Rhythm.Week> source){
        super(null);this.host=host;this.goal=goal;this.source=source;
        setOpaque(false);host.setBorder(null);host.add(this);
        if(!host.preview){
            host.addHierarchyListener(e->{
                if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)==0)return;
                if(isShowing()&&!host.closed()){views.add(this);refresh();}
                else views.remove(this);
            });
            host.tick(1000,this::refresh);
            for(var key:Map.of("LEFT",-1,"RIGHT",1).entrySet())
                registerKeyboardAction(e->step(key.getValue(),true),KeyStroke.getKeyStroke(key.getKey()),WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
            for(var key:Map.of("HOME",0,"END",6).entrySet())registerKeyboardAction(e->{
                if(mode==Mode.SUMMARY&&!week.days().isEmpty())choose(week.days().get(key.getValue()).date(),true);
            },KeyStroke.getKeyStroke(key.getKey()),WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
            registerKeyboardAction(e->{if(mode==Mode.DETAIL||mode==Mode.EDIT&&!host.busy())leave();},KeyStroke.getKeyStroke("ESCAPE"),WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
        }
        refresh();
        Ui.on(host,()->{
            if(mode!=Mode.EDIT){week=null;refresh();}
            else{
                for(Component child:getComponents()){
                    if("heading".equals(child.getName()))((JLabel)child).setText(Ui.t("Günlük hedef"));
                    if("back".equals(child.getName()))((JButton)child).setText(Ui.t("‹ Geri"));
                    if("unit".equals(child.getName()))((JLabel)child).setText(Ui.t("dk"));
                }
                draft.input.getAccessibleContext().setAccessibleName(Ui.t("Hedef, dakika"));
                draft.clear.setText(Ui.t("Sil"));draft.clear.getAccessibleContext().setAccessibleName(Ui.t("Hedefi sil"));
                draft.validateInput();
            }
        });
    }
    // Design's illustrative week exists only in the inert preview. No history, accounts or files are opened.
    private static Rhythm.Week example(){
        // Minutes and topics in the order of each day. The week is full, so the picture is the same in every region.
        Object[][] plan={{48,""},{63,"CS 301",42,"CS 310"},{47,"CS 310",32,""},{34,"CS 301",50,"CS 310",56,"CS 301"},{58,""},{35,"CS 310"},{57,"CS 301",38,"CS 310"}};
        var zone=ZoneId.of("Europe/Istanbul");
        LocalDate date=Rhythm.opening(LocalDate.of(2026,12,21),Ui.first());
        var days=new ArrayList<Rhythm.Day>();
        for(var parts:plan){
            var spans=new ArrayList<Rhythm.Span>();
            long at=date.atTime(9,0).atZone(zone).toInstant().toEpochMilli(),net=0;
            for(int i=0;i<parts.length;i+=2){
                long length=(int)parts[i]*60000L;
                spans.add(new Rhythm.Span(at,at+length,(String)parts[i+1]));at+=length;net+=length;
            }
            days.add(new Rhythm.Day(date,true,net,List.copyOf(spans)));
            date=date.plusDays(1);
        }
        return new Rhythm.Week(Rhythm.Status.READY,zone,date.minusDays(1),date.minusDays(60),List.copyOf(days));
    }
    private Rhythm.Day chosen(){return week.day(selected==null?week.now():selected);}
    void refresh(){
        Rhythm.Week next=source.apply(selected);
        // Another first weekday or a clock that was set back can put the chosen day into a week that is still closed.
        if(selected!=null&&!next.days().isEmpty()&&next.day(selected)==null){selected=null;next=source.apply(null);}
        // A day that became today is followed from then on.
        if(next.now().equals(selected))selected=null;
        var preference=goal.snapshot();
        if(summary!=null&&summary.plot!=null)summary.plot.pulse();
        if(next.equals(week)&&preference==revision)return;
        revision=preference;
        currentGoal=preference.minutes();goalError=preference.unreadable();
        var previous=week;week=next;
        if(next.status()==Rhythm.Status.LOCKED){mode=Mode.SUMMARY;selected=null;bright=null;}
        boolean readable=!next.days().isEmpty();
        if(mode==Mode.DETAIL&&(!readable||chosen()==null||chosen().spans().isEmpty()))mode=Mode.SUMMARY;
        if(mode==Mode.EDIT){if(draft!=null&&draft.before!=preference)draft.validateInput();return;}
        if(previous!=null&&mode==Mode.SUMMARY&&summary!=null&&readable&&summary.plot!=null){summary.show();return;}
        if(previous!=null&&mode==Mode.DETAIL&&rows!=null&&previous.zone().equals(next.zone())&&previous.colors().equals(next.colors())
            &&chosen().equals(previous.day(chosen().date())))return;
        rebuild();
    }
    /** Another day of the same week, or the week that holds it. Later weeks stay closed, and so do those before the first record. */
    private void choose(LocalDate day,boolean keys){
        if(host.preview||host.closed()||mode!=Mode.SUMMARY||week.days().isEmpty())return;
        if(Rhythm.opening(day,Ui.first()).isAfter(week.now())||day.isBefore(week.days().get(0).date())&&!week.earlier())return;
        boolean chart=summary.plot.focused();
        selected=day.equals(week.now())?null:day;
        if(week.day(day)==null){
            var next=source.apply(selected);
            if(next.days().isEmpty()){refresh();return;}
            week=next;
        }
        summary.show();
        if(chart)summary.plot.focus(keys);
    }
    private void step(int days,boolean keys){
        if(mode!=Mode.SUMMARY||week.days().isEmpty())return;
        var day=chosen().date().plusDays(days);
        // A whole week ends at the present day and not at one to come.
        choose(Math.abs(days)==7&&day.isAfter(week.now())&&Rhythm.opening(day,Ui.first()).equals(Rhythm.opening(week.now(),Ui.first()))?week.now():day,keys);
    }
    private void open(Mode next,String from){
        if(host.preview||host.closed()||mode!=Mode.SUMMARY)return;
        origin=from;mode=next;rebuild();focus(next==Mode.EDIT?"minutes":"back");
    }
    /** The intervals of the chosen day, as the menu opens them. */
    void intervals(){
        var day=chosen();
        if(day!=null&&!day.spans().isEmpty())open(Mode.DETAIL,"menu");
    }
    private void leave(){mode=Mode.SUMMARY;rebuild();focus(origin);}
    private void rebuild(){
        Component focus=KeyboardFocusManager.getCurrentKeyboardFocusManager().getFocusOwner();
        String restore=focus!=null&&SwingUtilities.isDescendingFrom(focus,this)?focus.getName():null;
        int scroll=rows==null?0:rows.getVerticalScrollBar().getValue();
        rows=null;draft=null;summary=null;removeAll();
        switch(mode){
            case SUMMARY->summary=new Summary();
            case DETAIL->detail();
            case EDIT->draft=new Editor();
        }
        revalidate();repaint();
        if(rows!=null&&scroll>0)rows.getVerticalScrollBar().setValue(scroll);
        if(restore!=null)focus(restore);
    }
    private void focus(String name){
        if(name.startsWith("day")){if(summary!=null&&summary.plot!=null)summary.plot.focus(true);return;}
        for(Component c:getComponents())if(name.equals(c.getName())){c.requestFocusInWindow();break;}
    }
    private static Font face(int size,boolean bold){return CardStyle.font(bold?Font.BOLD:Font.PLAIN,size);}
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
    private static String duration(Rhythm.Day day){return day.known()?StudyDay.amount(day.net()):"—";}
    private static String full(Rhythm.Day day){return Ui.date(day.date());}
    /** A month that both days share stands once, on its outer side: 21 – 27 Dec or Dec 21 – 27. */
    static String span(LocalDate first,LocalDate last){
        if(first.getMonth()!=last.getMonth())return Ui.monthDay(first)+" – "+Ui.monthDay(last);
        return Ui.monthFirst()?Ui.monthDay(first)+" – "+last.getDayOfMonth():first.getDayOfMonth()+" – "+Ui.monthDay(last);
    }
    static String hour(long at,ZoneId zone){
        var local=Instant.ofEpochMilli(at).atZone(zone);
        return (Ui.amPm()?Ui.clock(local):TIME.format(local))+shift(local);
    }
    /** Tells the two passes of a repeated hour apart, so an end never looks earlier than its start. */
    static String shift(ZonedDateTime local){
        if(local.getZone().getRules().getValidOffsets(local.toLocalDateTime()).size()<2)return "";
        return " "+local.getOffset().getId().replaceFirst(":00$","");
    }
    private CardStyle.Button button(String label,Runnable perform){
        var b=new CardStyle.Button(label);b.addActionListener(e->{if(!host.preview&&!host.closed())perform.run();});return b;
    }
    /** The left and the right edge of the content, and the height of everything that can be pressed. */
    private static final int LEFT=22,RIGHT=298,HIGH=28;

    /** Stays while days, weeks and values change, so no control moves and the keyboard keeps its place. */
    private final class Summary {
        RhythmPlot plot;
        private final Row chips=new Row();
        private JLabel date,detail,span,hint;
        private Runs net,total;
        private CardStyle.Button today,link,menu;
        private JButton before,after;
        private Ring ring;
        private Views views;
        /** The topics of the day, the first one in sight, the page that is there and the page after it. */
        private List<Chip> all=List.of();
        private int turned,placed=-1,following;
        private String said,listed,lit;

        Summary(){
            boolean locked=week.status()==Rhythm.Status.LOCKED;
            if(!locked)ring=put(new Ring(),"edit",RIGHT-Ring.SIZE,18,Ring.SIZE,Ring.SIZE);
            if(week.days().isEmpty()){
                put(text("Çalışma ritmi",15,true,FG),"title",LEFT,17,200,28);
                var state=text(locked?"":Ui.t("Okunamadı"),16,false,locked?SUB:WRONG);
                state.setHorizontalAlignment(SwingConstants.CENTER);
                state.setIcon(new Mark(locked?"lock":"warning"));state.setIconTextGap(12);
                if(locked)state.getAccessibleContext().setAccessibleName(Ui.t("Kilitli"));
                put(state,"status",LEFT,112,RIGHT-LEFT,96);
                if(!locked)ring.show(null);
                return;
            }
            date=put(text("",13,true,SUB),"date",LEFT,13,0,HIGH);
            today=put(Tools.today(()->{
                boolean keys=EventQueue.getCurrentEvent() instanceof KeyEvent;
                choose(week.now(),keys);if(hourly)focus("hours");else plot.focus(keys);
            }),"today",0,13,0,HIGH);
            net=put(new Runs(true),"net",LEFT,35,ring.getX()-LEFT-6,38);
            detail=put(text("",12,false,SUB),"detail",LEFT,71,ring.getX()-LEFT-4,18);
            // The ring does the same for the keyboard.
            link=put(button("",()->open(Mode.EDIT,"edit")),"link",LEFT,66,0,HIGH);
            link.setFocusable(false);link.setBorder(null);link.setBackground(CLEAR);link.inset=3;
            link.setHorizontalAlignment(SwingConstants.LEFT);link.setFont(face(12,true));
            // The arrows keep their place while the dates change their width.
            before=arrow("Önceki","Önceki hafta",-7,"before",LEFT-8);after=arrow("Sonraki","Sonraki hafta",7,"after",LEFT-8+HIGH);
            views=put(new Views(),"views",RIGHT-Views.WIDTH,94,Views.WIDTH,HIGH);
            span=put(text("",13,true,FG),"span",LEFT+52,94,views.getX()-LEFT-56,HIGH);
            plot=put(new RhythmPlot(day->{
                // The chosen day opens its list with the keyboard or a double click, as everywhere in Windows.
                var event=EventQueue.getCurrentEvent();
                boolean keys=event instanceof KeyEvent,twice=event instanceof MouseEvent mouse&&mouse.getClickCount()==2;
                if((keys||twice)&&day.equals(chosen().date())&&!chosen().spans().isEmpty())open(Mode.DETAIL,"day");
                else{choose(day,keys);if(!host.preview)plot.focus(keys);}
            }),"plot",LEFT,126,RhythmPlot.WIDTH,RhythmPlot.HEIGHT);
            total=put(new Runs(false),"total",LEFT,255,RIGHT-LEFT,18);
            menu=put(Tools.more("Gün seçenekleri",this::options),"menu",RIGHT-HIGH,279,HIGH,HIGH);
            put(chips,"topics",LEFT,279,menu.getX()-Row.GAP-LEFT,HIGH);
            hint=put(text("",12,false,SUB),"hint",LEFT,279,menu.getX()-Row.GAP-LEFT,HIGH);
            show();
        }
        private JButton arrow(String glyph,String tip,int days,String name,int x){
            var arrow=put(Tools.small(glyph,tip,()->step(days,false)),name,x,94,HIGH,HIGH);
            arrow.setForeground(FG);return arrow;
        }
        /** An arrow without a way to go hands the keyboard to the other one, which has to be awake by then. */
        private static void rest(JButton arrow,JButton other,boolean rest){
            if(rest&&arrow.isFocusOwner())other.requestFocusInWindow();
            arrow.setEnabled(!rest);arrow.setForeground(rest?LINE:FG);
        }
        void show(){
            var day=chosen();boolean present=day.date().equals(week.now()),coming=week.coming(day);
            date.setText((present?Ui.t("Bugün")+" · ":"")+Ui.shortDate(day.date()));
            // In one week the way back stands still, whatever the length of a date.
            int wide=week.days().stream().mapToInt(each->date.getFontMetrics(date.getFont()).stringWidth(Ui.shortDate(each.date()))).max().orElse(0);
            date.setSize(present?ring.getX()-LEFT-4:wide+6,HIGH);
            today.setVisible(!present);today.setBounds(LEFT+wide+10,13,today.getPreferredSize().width,HIGH);
            var figures=new ArrayList<Run>();
            // Its units step back, so the figures read at a glance.
            Color strong=day.net()>0?FG:SUB;
            for(String part:(coming?"—":duration(day)).split(" "))
                figures.add(part.matches("[<\\d—]+")?new Run(part,part.equals("—")?24:34,true,strong):new Run(" "+part+" ",18,true,SUB));
            net.set(figures);net.getAccessibleContext().setAccessibleName(Ui.t("Net süre")+" "+(coming?Ui.t("Henüz başlamadı"):day.known()?StudyDay.amount(day.net()):Ui.t("Kayıt yok")));
            detail(day,coming);ring.show(coming||!day.known()?null:day);

            var first=week.days().get(0).date();
            span.setText(RhythmCard.span(first,first.plusDays(6)));
            boolean latest=first.plusDays(7).isAfter(week.now());
            if(latest){rest(before,after,!week.earlier());rest(after,before,true);}
            else{rest(after,before,false);rest(before,after,!week.earlier());}
            for(var arrow:List.of(before,after))arrow.getAccessibleContext().setAccessibleDescription(span.getText());
            views.update();

            var labels=StudyTopics.labels(day.pieces());
            // A chosen topic stands out as long as its name is in sight, so nothing stays dim without a way back.
            String only=labels.stream().map(share->StudyTopics.id(share.topic())).filter(id->id.equals(bright)).findFirst().orElse(null);
            plot.show(week,day.date(),currentGoal,only,hourly,note(day,coming));
            // An empty week has said so in its chart.
            total.setVisible(week.days().stream().anyMatch(each->each.net()>0));sentence(only);
            String list=day.date()+" "+only;boolean other=!list.equals(listed);
            if(listed!=null&&!listed.startsWith(day.date().toString()))turned=0;
            listed=list;topics(labels,only,other);
            hint.setVisible(labels.isEmpty());
            hint.setText(Ui.t(day.net()>0?"Bu günde konu adı yok":present?"Ders odağı ile başla":""));
        }
        /** One line under the number: how far the goal of this day is, or how to get one. */
        private void detail(Rhythm.Day day,boolean coming){
            String action=coming||!day.known()?null:goalError?"Hedefi düzelt":currentGoal==0?"Günlük hedef koy":null;
            long left=currentGoal*60000L-day.net();
            String whole=StudyDay.amount(currentGoal*60000L),rest=StudyDay.amount(Math.max(60000,(left+59999)/60000*60000));
            var words=coming?Ui.t("Henüz başlamadı"):!day.known()?Ui.t("Bu günden kayıt yok"):action!=null?"":
                left<=0?Ui.t("Hedef %s · tamam").formatted(whole):Ui.t("Hedef %s").formatted(whole)+" · "+left(day,rest);
            if(detail.getFontMetrics(detail.getFont()).stringWidth(words)>detail.getWidth())words=left(day,rest);
            detail.setText(words);detail.setVisible(action==null);link.setVisible(action!=null);
            if(action==null)return;
            link.setText(Ui.t(action));link.setForeground(goalError?WRONG:ACCENT);
            link.setSize(link.getFontMetrics(link.getFont()).stringWidth(link.getText())+4,HIGH);
        }
        /** Nothing is left of a day that is over. What was missing stays missing. */
        private String left(Rhythm.Day day,String rest){return Ui.t(day.date().isBefore(week.now())?"%s eksik":"%s kaldı").formatted(rest);}
        /** An empty week says so once, in the place of its bars. */
        private String note(Rhythm.Day day,boolean coming){
            if(hourly)return day.net()>0?"":Ui.t(coming?"Henüz başlamadı":"Bu gün için kayıt yok");
            if(week.days().stream().anyMatch(each->each.net()>0))return "";
            return Ui.t(week.status()==Rhythm.Status.EMPTY?"İlk oturumun burada görünecek":"Bu haftadan kayıt yok");
        }
        /** The week in one sentence. A chosen topic takes its place, so its figures never pass for the whole week. */
        private void sentence(String only){
            var sum=week.total(only);var line=new ArrayList<Run>();String name=Ui.t("Hafta");Icon dot=null;
            if(only!=null){
                // Time without a topic can be chosen as well, and its name is null.
                String topic=week.days().stream().flatMap(day->day.pieces().stream()).filter(piece->StudyTopics.id(piece.topic()).equals(only)).findFirst().map(StudyTopics.Piece::topic).orElse(null);
                name=CardStyle.fit(total.getFontMetrics(face(12,false)),StudyTopics.title(topic),104);dot=new TopicInk.Dot(week.colors().slot(topic));
            }
            total.setIcon(dot);
            line.add(new Run(name+"  ",12,false,SUB));line.add(new Run(StudyDay.amount(sum.net()),12,true,FG));
            if(sum.average()>=0&&sum.net()>0)line.add(new Run("  ·  "+Ui.t("günde %s").formatted(StudyDay.amount(sum.average())),12,false,SUB));
            total.set(line);
        }
        /** The topics of the day. One press keeps one of them bright in the whole week. */
        private void topics(List<StudyTopics.Share> labels,String only,boolean other){
            // While a clock runs this comes every second. Chips that say the same stay under the pointer.
            String words=labels.stream().map(share->StudyTopics.title(share.topic())+" "+StudyDay.amount(share.net())+" "+week.colors().slot(share.topic())).toList().toString();
            if(!words.equals(said)){
                said=words;placed=-1;
                // With all of the times, or else with more of the names. The pointer and the list of the day tell the times too.
                all=labels.stream().map(share->new Chip(share,true)).toList();
                if(wide()>chips.getWidth())all=labels.stream().map(share->new Chip(share,false)).toList();
            }
            lit=only;
            boolean several=wide()>chips.getWidth();int at=-1;
            for(int i=0;i<all.size();i++){all.get(i).light();if(all.get(i).topic.equals(only))at=i;}
            if(!several||turned>=all.size())turned=0;
            int shown=fitting(several);
            // A topic that was just chosen, or that another day has too, is in sight.
            if(other&&at>=0&&(at<turned||at>=turned+shown)){turned=at;shown=fitting(several);}
            following=turned+shown<all.size()?turned+shown:0;
            if(placed==turned)return;
            placed=turned;
            String keep=Arrays.stream(chips.getComponents()).filter(Component::isFocusOwner).map(Component::getName).findFirst().orElse(null);
            chips.removeAll();
            for(int i=0;i<shown;i++)chips.add(all.get(turned+i));
            if(several){
                var more=button("+"+(all.size()-shown),()->{turned=following;topics(labels,lit,false);});
                more.setName("more");more.setBorder(null);more.setFont(face(12,true));more.inset=1;more.setForeground(SUB);
                more.setPreferredSize(new Dimension(Row.MORE,HIGH));Ui.tip(more,"Diğer konular");
                chips.add(more);
            }
            chips.validate();chips.repaint();
            if(keep==null)return;
            for(var chip:chips.getComponents())if(chip.getName().equals(keep)){chip.requestFocusInWindow();return;}
            (chips.getComponentCount()>0?chips.getComponent(0):menu).requestFocusInWindow();
        }
        private int wide(){return all.stream().mapToInt(chip->chip.getPreferredSize().width+Row.GAP).sum()-Row.GAP;}
        private int fitting(boolean several){
            int free=chips.getWidth()-(several?Row.MORE+Row.GAP:0),shown=0;
            for(int i=turned;i<all.size()&&all.get(i).getPreferredSize().width<=free;i++,shown++)free-=all.get(i).getPreferredSize().width+Row.GAP;
            return shown;
        }
        private final class Chip extends CardStyle.Button {
            final String topic;
            private final String title,time;
            Chip(StudyTopics.Share share,boolean timed){
                super("");topic=StudyTopics.id(share.topic());title=StudyTopics.title(share.topic());time=StudyDay.amount(share.net());
                setName("topic "+topic);inset=1;setBorder(BorderFactory.createEmptyBorder(0,7,0,7));
                setIcon(Tag.of(week.colors().slot(share.topic()),title,timed?StudyDay.brief(share.net()):"",this));
                addActionListener(e->{if(!host.preview&&!host.closed()){bright=topic.equals(lit)?null:topic;Summary.this.show();}});
            }
            void light(){
                boolean on=topic.equals(lit);String what=Ui.t(on?"Tüm konuları göster":"Haftada öne çıkar");
                setBackground(on?LINE:CardStyle.FIELD);
                // The word in front keeps a name with a tag from being read as markup.
                setToolTipText(Ui.t("Konu: ")+title+" · "+time+" · "+what);
                getAccessibleContext().setAccessibleName(title+", "+time+(on?Ui.t(", seçili"):""));getAccessibleContext().setAccessibleDescription(what);
            }
        }
        /** The same menu in the same place on every day, for what is needed rarely. */
        private JPopupMenu options(){
            var popup=new JPopupMenu();if(host.preview||host.closed())return popup;
            var day=chosen();
            var list=popup.add(Ui.t("Saat aralıkları"));list.addActionListener(e->intervals());list.setEnabled(!day.spans().isEmpty());
            popup.add(Ui.t(currentGoal==0&&!goalError?"Günlük hedef koy…":"Günlük hedefi değiştir…")).addActionListener(e->open(Mode.EDIT,"menu"));return popup;
        }
    }
    /** Chips side by side. */
    private static final class Row extends JPanel {
        static final int MORE=32,GAP=5;
        Row(){super(new FlowLayout(FlowLayout.LEFT,0,0){
            @Override public void layoutContainer(Container row){
                int x=0;
                for(var child:row.getComponents()){int w=child.getPreferredSize().width;child.setBounds(x,0,w,HIGH);x+=w+GAP;}
            }
        });setOpaque(false);}
    }
    /** Mark, name and time of one topic. A long name gives way, its time is never cut. */
    record Tag(int slot,String name,String time,int size) implements Icon {
        static Tag of(int slot,String name,String time,JComponent owner){
            var bold=owner.getFontMetrics(face(12,true));String fitted=CardStyle.fit(bold,name,92);
            return new Tag(slot,fitted,time,12+bold.stringWidth(fitted)+(time.isEmpty()?0:5+owner.getFontMetrics(face(11,false)).stringWidth(time)));
        }
        public int getIconWidth(){return size;}
        public int getIconHeight(){return 16;}
        public void paintIcon(Component c,Graphics original,int x,int y){
            var g=(Graphics2D)original.create();Cards.quality(g);
            TopicInk.dot(g,slot,x,y+4,8,FG);
            g.setFont(face(12,true));g.setColor(FG);int line=y+8+(g.getFontMetrics().getAscent()-g.getFontMetrics().getDescent())/2;
            g.drawString(name,x+12,line);int at=x+12+g.getFontMetrics().stringWidth(name)+5;
            g.setFont(face(11,false));g.setColor(SUB);g.drawString(time,at,line);g.dispose();
        }
    }
    /** Words of different weight on one line. As a text they stay one. */
    private record Run(String text,int size,boolean bold,Color color){}
    private static final class Runs extends CardStyle.Words {
        private List<Run> runs=List.of();
        private final boolean moves;
        /** The large number settles when it changes, the sentence stays still. */
        Runs(boolean moves){this.moves=moves;putClientProperty("html.disable",true);setIconTextGap(5);}
        void set(List<Run> next){
            runs=List.copyOf(next);String all=String.join("",runs.stream().map(Run::text).toList()).strip().replaceAll(" +"," ");
            boolean other=!all.equals(getText())&&getText()!=null&&!getText().isEmpty();
            setText(all);repaint();
            if(other&&moves)ResultMotion.of(this).start();
        }
        @Override protected void paintComponent(Graphics original){
            var g=(Graphics2D)original.create();Cards.quality(g);
            double rest=moves?ResultMotion.of(this).rest():0,x=0;
            if(rest>0){g.translate(0,2*rest);g.setComposite(AlphaComposite.SrcOver.derive((float)(1-.3*rest)));}
            var large=g.getFontMetrics(face(runs.stream().mapToInt(Run::size).max().orElse(12),true));
            int base=(getHeight()+large.getAscent()-large.getDescent())/2;
            if(getIcon()!=null){getIcon().paintIcon(this,g,0,(getHeight()-getIcon().getIconHeight())/2+1);x=getIcon().getIconWidth()+getIconTextGap();}
            // A very long value gets smaller as a whole instead of losing its end.
            double wide=x;for(var run:runs)wide+=width(g,run);
            if(wide>getWidth()){double part=getWidth()/wide;g.translate(0,base*(1-part));g.scale(part,part);}
            for(var run:runs){g.setFont(face(run.size(),run.bold()));g.setColor(run.color());g.drawString(run.text(),(float)x,base);x+=width(g,run);}
            g.dispose();
        }
        private static double width(Graphics2D g,Run run){return face(run.size(),run.bold()).getStringBounds(run.text(),g.getFontRenderContext()).getWidth();}
    }
    /** How much of the daily goal is done. It is also the way to change the goal. */
    private final class Ring extends CardStyle.Button {
        static final int SIZE=52;
        private double share,previous;
        private boolean known,reached;
        Ring(){super("");addActionListener(e->open(Mode.EDIT,"edit"));}
        void show(Rhythm.Day day){
            boolean before=known;double seen=ResultMotion.between(previous,share,ResultMotion.of(this).fraction());
            known=currentGoal>0&&!goalError&&day!=null;
            share=known?Math.min(1,day.net()/(currentGoal*60000d)):0;reached=known&&share>=1;
            if(before&&known&&Math.abs(seen-share)>.002){previous=seen;ResultMotion.of(this).start();}else if(!ResultMotion.of(this).running())previous=share;
            String said=goalError?Ui.t("Hedefi düzelt"):currentGoal==0?Ui.t("Günlük hedef koy"):Ui.t("Günlük hedef")+" · "+StudyDay.amount(currentGoal*60000L)
                +(reached?" · "+Ui.t("tamam"):known?" · "+percent():"");
            getAccessibleContext().setAccessibleName(said);setToolTipText(said);setForeground(goalError?WRONG:FG);repaint();
        }
        // Never a full hundred before it is reached.
        private String percent(){return Ui.percent((long)Math.floor(share*100));}
        @Override protected void paintComponent(Graphics original){
            var g=(Graphics2D)original.create();Cards.quality(g);
            g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL,RenderingHints.VALUE_STROKE_PURE);
            boolean over=getModel().isRollover()&&!host.preview;double edge=4;
            var circle=new Ellipse2D.Double(edge,edge,SIZE-2*edge,SIZE-2*edge);
            if(!known||over){g.setColor(over?FILL:CardStyle.FIELD);g.fill(new Ellipse2D.Double(1.5,1.5,SIZE-3,SIZE-3));}
            if(known){
                g.setStroke(new BasicStroke(5));g.setColor(CardStyle.TRACK);g.draw(circle);
                double part=ResultMotion.between(previous,share,ResultMotion.of(this).fraction());
                g.setStroke(new BasicStroke(5,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));g.setColor(GOAL);
                if(part>0)g.draw(new Arc2D.Double(circle.getBounds2D(),90,-360*part,Arc2D.OPEN));
                if(reached){
                    g.setStroke(new BasicStroke(3,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                    var check=new Path2D.Double();check.moveTo(18.5,26.5);check.lineTo(23.8,31.8);check.lineTo(33.5,20.8);g.draw(check);
                }else{
                    g.setFont(face(13,true));g.setColor(FG);var m=g.getFontMetrics();String words=percent();
                    g.drawString(words,(SIZE-m.stringWidth(words))/2f,(SIZE+m.getAscent()-m.getDescent())/2f);
                }
            }else{
                // A target, with or without a goal behind it.
                g.setColor(goalError?WRONG:currentGoal>0?GOAL:ACCENT);
                if(goalError)new Mark("warning",22).paintIcon(this,g,SIZE/2-11,SIZE/2-11);
                else{
                    g.setStroke(new BasicStroke(1.9f));
                    for(double r:new double[]{10.5,5.5})g.draw(new Ellipse2D.Double(SIZE/2.-r,SIZE/2.-r,2*r,2*r));
                    g.fill(new Ellipse2D.Double(SIZE/2.-1.8,SIZE/2.-1.8,3.6,3.6));
                }
            }
            if(isFocusOwner()){g.setColor(CardStyle.CYAN);g.setStroke(new BasicStroke(2));g.draw(new Ellipse2D.Double(1,1,SIZE-2,SIZE-2));}
            g.dispose();
        }
    }
    /** Week or hours. The light slides to the chosen side. */
    private final class Views extends JPanel {
        static final int WIDTH=122;
        private final CardStyle.Button[] sides=new CardStyle.Button[2];
        private final ResultMotion slide=ResultMotion.of(this);
        Views(){
            super(null);setOpaque(false);
            for(int i=0;i<2;i++){
                boolean byHour=i==1;
                var side=sides[i]=button(byHour?"Saatler":"Hafta",()->{
                    if(hourly==byHour)return;
                    hourly=byHour;slide.start();summary.show();
                });
                side.setName(byHour?"hours":"week");side.setBorder(null);side.setBackground(CLEAR);side.inset=3;side.setFont(face(12,true));
                side.setBounds(1+i*(WIDTH/2-1),0,WIDTH/2-1,HIGH);add(side);
            }
        }
        void update(){
            for(int i=0;i<2;i++){
                boolean on=hourly==(i==1);sides[i].setForeground(on?FG:SUB);
                sides[i].getAccessibleContext().setAccessibleName(sides[i].getText()+(on?Ui.t(", seçili"):""));
            }
        }
        @Override protected void paintComponent(Graphics original){
            var g=(Graphics2D)original.create();Cards.quality(g);
            g.setColor(CardStyle.FIELD);g.fill(new RoundRectangle2D.Double(0,2,WIDTH,HIGH-4,20,20));
            double at=hourly?1-slide.rest():slide.rest();
            g.setColor(LINE);g.fill(new RoundRectangle2D.Double(2+at*(WIDTH/2-1),4,WIDTH/2-3,HIGH-8,16,16));g.dispose();
        }
    }

    private void header(String label){
        var back=put(button("‹ Geri",this::leave),"back",LEFT-8,14,66,HIGH);
        back.setBackground(CLEAR);back.setForeground(SUB);back.setFont(face(13,true));back.setBorder(BorderFactory.createEmptyBorder(0,8,0,0));back.setHorizontalAlignment(SwingConstants.LEFT);
        put(right(text(label,15,true,FG)),"heading",LEFT+60,14,RIGHT+SPARE-LEFT-60,HIGH);
    }
    private static final int ENTRY=38;
    /** When the work of one day happened, one row for every interval. */
    private void detail(){
        var day=chosen();header(full(day));
        var value=text(duration(day),28,true,FG);int width=value.getPreferredSize().width+2;
        put(value,"net",LEFT,46,width,36);put(text("Net süre",13,false,SUB),"caption",LEFT+width+9,57,RIGHT-LEFT-width-9,22);
        long length=day.lengthMinutes(week.zone());
        var notes=new ArrayList<String>();
        if(day.overlap()>0)notes.add(StudyDay.brief(day.overlap())+(day.triple()?Ui.t(" düşüldü"):Ui.t(" ortak")));
        if(length!=1440){
            notes.add(Ui.en()&&length%60==0?length/60+"-hour day":
                (day.date().equals(week.now())?Ui.t("Bugün "):"")+
                (length%60==0?length/60+Ui.t(" saat"):length+Ui.t(" dk")));
            if(currentGoal>length)notes.add(Ui.t("Hedef bu günü aşıyor"));
        }
        // Whole rows only, a line is never cut in half. A note stands between the number and the list.
        int top=notes.isEmpty()?92:108;
        if(!notes.isEmpty()){
            var note=put(new Runs(false),"adjustment",LEFT,84,RIGHT-LEFT,18);
            note.set(List.of(new Run(String.join(" · ",notes),12,false,new Color(0x96daff))));
            if(day.overlap()>0)note.getAccessibleContext().setAccessibleDescription(Ui.t("Aynı anda geçen süre bir kez sayıldı."));
        }
        JPanel list=Tools.panel(null);list.setLayout(new BoxLayout(list,BoxLayout.Y_AXIS));
        for(var span:day.spans()){
            String topic=StudyTopics.named(span.topic()),name=StudyTopics.title(topic);
            JLabel subject=text("",13,true,topic==null?SUB:FG);subject.setText(name);subject.setToolTipText(name.replace('<','‹'));
            subject.setIcon(new TopicInk.Dot(week.colors().slot(topic)));subject.setIconTextGap(8);
            JLabel times=text(hour(span.from(),week.zone())+" – "+hour(span.to(),week.zone()),12,false,SUB);
            times.setBorder(BorderFactory.createEmptyBorder(0,16,2,0));
            JPanel words=Tools.panel(new BorderLayout());words.add(subject,BorderLayout.NORTH);words.add(times,BorderLayout.SOUTH);
            JPanel row=Tools.row(words,right(text(StudyDay.amount(span.duration()),13,true,FG)));
            row.setMaximumSize(new Dimension(Integer.MAX_VALUE,ENTRY));row.setPreferredSize(new Dimension(240,ENTRY));
            row.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createMatteBorder(1,0,0,0,CardStyle.TRACK),BorderFactory.createEmptyBorder(1,0,0,0)));list.add(row);
        }
        list.add(Box.createVerticalGlue());
        rows=Tools.scroll(list);rows.setHorizontalScrollBarPolicy(ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
        rows.getVerticalScrollBar().setUnitIncrement(ENTRY);
        put(rows,"rows",LEFT,top,RIGHT+SPARE-LEFT,5*ENTRY);
    }
    private final class Editor {
        final Rhythm.Goal.Snapshot before=goal.snapshot();
        final JTextField input;
        final JLabel hint;
        final JButton apply,clear;
        boolean touched,failed,removing,reload;
        Editor(){
            header(Ui.t("Günlük hedef"));
            input=Tools.input(before.minutes()==0?"":""+before.minutes(),"");
            input.getAccessibleContext().setAccessibleName(Ui.t("Hedef, dakika"));
            input.setHorizontalAlignment(SwingConstants.CENTER);input.setFont(face(29,true));input.setBackground(FILL);
            put(input,"minutes",95,104,130,56);
            put(text("dk",21,false,SUB),"unit",234,104,60,56);
            hint=put(text("",13,false,SUB),"hint",LEFT,172,RIGHT-LEFT,24);hint.setLabelFor(input);hint.setHorizontalAlignment(SwingConstants.CENTER);
            clear=put(button("Sil",()->persist(0)),"delete",LEFT,268,70,32);
            clear.getAccessibleContext().setAccessibleName(Ui.t("Hedefi sil"));
            apply=put(button("Kaydet",this::submit),"save",RIGHT-116,268,116,32);
            Tools.listen(input,()->{touched=true;failed=false;removing=false;validateInput();});
            input.addActionListener(e->{
                if(conflict()){validateInput();input.requestFocusInWindow();return;}
                submit();
            });
            input.registerKeyboardAction(e->{
                if(this==draft&&!host.busy())leave();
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
            hint.setText(message);hint.setForeground(error?WRONG:SUB);hint.setIcon(error?new Mark("warning",14):null);
            Tools.wrong(input,error);
            input.getAccessibleContext().setAccessibleDescription(message);
            input.setEnabled(!changed);
            clear.setVisible(before.minutes()>0&&!changed);
            clear.setEnabled(!changed&&before.minutes()>0);
            apply.setText(changed?Ui.t("Yeniden yükle"):failed?Ui.t("Tekrar dene"):Ui.t("Kaydet"));
            apply.setEnabled(changed||canSave||failed&&removing);
            CardStyle.accent(apply,apply.isEnabled()?ACCENT:CardStyle.FIELD);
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
                    revision=goal.snapshot();currentGoal=revision.minutes();goalError=revision.unreadable();
                    week=source.apply(selected);leave();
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
