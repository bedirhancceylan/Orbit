package orbit;

import java.awt.*;
import java.awt.event.*;
import java.util.*;
import java.util.List;
import java.time.*;
import javax.swing.*;
import javax.swing.Timer;
import javax.swing.border.EmptyBorder;

/** A draft lives on the widget. Neither a tab switch nor Escape mutates a running clock. */
final class TimeEditor extends JPanel {
    private final TimeModel clock;
    private final Runnable save,cancel;
    private final TimeChime sample=new TimeChime();
    private final JTextField[] durations;
    final JTextField topic;
    final JButton apply;
    private final JLabel hint=Tools.center("",11,Cards.muted);
    private final JPanel body=Tools.panel(new BorderLayout(6,4));
    private final JButton[] tabs=new JButton[3];
    private final Color accent;
    private int stage,page,sound,repeat;
    private boolean auto;
    // The words that fit between the edges of the card, and the longest name on a chip.
    private static final int SPACE=286,LONGEST=90;
    private final JPanel chips=Tools.panel(new FlowLayout(FlowLayout.LEFT,0,0)),names=Tools.panel(new FlowLayout(FlowLayout.LEFT,0,0));
    // Stays in its place while the names change, so it keeps the keyboard.
    private final JButton clear,more;
    private final List<String> recent;
    private int turned,following;
    private boolean closed;
    private final Timer estimate=new Timer(1000,e->{if(page==0&&!closed)guide();});

    TimeEditor(TimeModel model,int sound,int repeat,Runnable save,Runnable cancel){
        super(new BorderLayout(6,5));
        this.clock=model;this.sound=sound;this.repeat=repeat;this.save=save;this.cancel=cancel;
        setOpaque(false);setBorder(BorderFactory.createEmptyBorder(13,17,13,17));
        this.accent=model.focus?Ink.lime:Ink.orange;auto=Boolean.parseBoolean(model.data.getProperty("time.auto","true"));
        JPanel menu=Tools.grid(1,3);
        String[] titles={"Süre",model.focus?"Konu":"Etiket","Ses"};
        for(int i=0;i<3;i++){
            int index=i;
            tabs[i]=control(titles[i],()->showPage(index));menu.add(tabs[i]);
        }
        add(menu,BorderLayout.NORTH);add(body);
        durations=new JTextField[model.focus?3:1];stage=model.stageIndex();
        for(int i=0;i<durations.length;i++){
            JTextField field=Tools.input(TimeModel.clock(model.duration(i),false),"Süre");
            field.setName("duration"+i);
            field.setFont(Tools.font(19));field.setHorizontalAlignment(SwingConstants.CENTER);
            field.setBorder(BorderFactory.createEmptyBorder(2,3,2,3));
            int step=i;Ui.tip(field,model.focus?stageName(step):"Süre");
            field.addActionListener(e->save.run());durations[i]=field;
            Tools.listen(field,()->{if(page==0&&durations[stage]==field)guide();});
        }
        topic=Tools.input(model.focus?Objects.requireNonNullElse(own(),""):model.data.getProperty("time.label",""),model.focus?"Çalışma konusu":"Etiket");
        topic.getAccessibleContext().setAccessibleName(Ui.t(titles[1]));topic.addActionListener(e->save.run());
        recent=model.focus?model.history.recent():List.of();
        clear=control("Konusuz",()->pick(""));clear.setBorder(BorderFactory.createEmptyBorder(5,12,5,12));Ui.tip(clear,"Bundan sonrasını konusuz say");
        more=Tools.sign(control("",()->{turned=following;suggest();}),"Sonraki",13);Ui.tip(more,"Diğer konular");
        more.setFont(Tools.font(16));more.setPreferredSize(new Dimension(28,28));more.setVisible(false);
        chips.add(names);chips.add(more);
        if(model.focus){
            topic.setBorder(new Mark());
            Tools.listen(topic,()->{turned=0;suggest();});
        }
        apply=control("Uygula",save);CardStyle.accent(apply,accent);
        add(Tools.grid(1,2,control("Vazgeç",cancel),apply),BorderLayout.SOUTH);
        registerKeyboardAction(e->cancel.run(),KeyStroke.getKeyStroke("ESCAPE"),WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
        showPage(0);
        Ui.on(this,()->{
            if(closed)return;
            if(page==0)guide();else if(page==2)showPage(page);
            else if(clock.focus)suggest();else message(Ui.t("En fazla 80 karakter"),Cards.muted);
            topic.getAccessibleContext().setAccessibleName(Ui.t(titles[1]));
        });
        addHierarchyListener(e->{
            if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)==0)return;
            if(isShowing()&&!closed)estimate.start();else estimate.stop();
        });
    }
    private JButton control(String title,Runnable action){
        JButton b=Tools.button(title,()->{if(!closed)action.run();});
        b.setBorder(BorderFactory.createEmptyBorder(5,2,5,2));
        b.setFont(Tools.font(12).deriveFont(Font.BOLD));return b;
    }
    private static String stageName(int stage){return switch(stage){case 0->"Odak";case 1->"Mola";default->"Uzun mola";};}
    private void showPage(int next){
        if(closed)return;
        page=next;body.removeAll();
        for(int i=0;i<3;i++)tabs[i].setForeground(i==page?accent:Cards.muted);
        switch(page){
            case 0 -> timePage();
            case 1 -> topicPage();
            default -> soundPage();
        }
        body.revalidate();body.repaint();
    }
    private void timePage(){
        if(clock.focus){
            JPanel stages=Tools.grid(1,3);
            for(int i=0;i<3;i++){
                int step=i;
                var b=control(stageName(i),()->{stage=step;showPage(0);});b.setForeground(stage==i?accent:Cards.muted);stages.add(b);
            }
            body.add(stages,BorderLayout.NORTH);
        }
        var value=durations[stage];
        var adjust=Tools.panel(new BorderLayout(6,0));
        for(int dir:new int[]{-1,1}){
            var buttons=Tools.grid(1,2);
            for(int step:dir<0?new int[]{-5,-1}:new int[]{1,5}){
                JButton button=control((step>0?"+":"−")+Math.abs(step),()->{
                    try{long ms=TimeModel.parse(value.getText())+step*60_000L;
                        value.setText(TimeModel.clock(Math.max(1000,Math.min(ms,86400000)),false));guide();
                    }catch(IllegalArgumentException ex){error(Ui.t("1 sn – 24 sa"));}
                });
                button.setPreferredSize(new Dimension(42,28));
                Runnable description=()->button.setToolTipText(Ui.en()?(step>0?"Add ":"Subtract ")+Math.abs(step)+(Math.abs(step)==1?" minute":" minutes"):
                        Math.abs(step)+" dakika "+(step>0?"ekle":"çıkar"));
                    description.run();Ui.on(button,description);buttons.add(button);
            }
            adjust.add(buttons,dir<0?BorderLayout.WEST:BorderLayout.EAST);
        }
        adjust.add(value);
        body.add(adjust);hint.setBorder(null);body.add(hint,BorderLayout.SOUTH);guide();focus(value);
    }
    static String endHint(TimeModel model,long total,long now,ZoneId zone){
        long elapsed=model.active()?model.elapsed(now):0;
        if(total<=elapsed)return Ui.t("En az ")+TimeModel.clock((elapsed/1000+1)*1000,false);
        Instant instant=Instant.ofEpochMilli(now);
        ZonedDateTime end=instant.plusMillis(total-elapsed).atZone(zone);
        long days=end.toLocalDate().toEpochDay()-instant.atZone(zone).toLocalDate().toEpochDay();
        String day=days<=0?"":days==1?Ui.t("yarın "):Ui.monthDay(end)+" ";
        return (model.active()&&!model.running()?Ui.t("Şimdi başlarsa "):Ui.t("Biter "))+day+Ui.clock(end);
    }
    private void message(String value,Color tint){
        hint.setForeground(tint);
        int size=12,space=280;
        while(size>10&&hint.getFontMetrics(Tools.font(size)).stringWidth(value)>space)size--;
        hint.setFont(Tools.font(size));hint.setText(value);
        hint.getAccessibleContext().setAccessibleName(value);
    }
    private void guide(){
        if(closed||page!=0)return;
        try{
            long duration=TimeModel.parse(durations[stage].getText()),now=System.currentTimeMillis();
            if(stage==clock.stageIndex()){
                boolean invalid=clock.active()&&duration<=clock.elapsed(now);
                message(endHint(clock,duration,now,ZoneId.systemDefault()),invalid?Tools.coral:Cards.muted);
            // A running round keeps its length. The others take theirs when they begin.
            }else message(Ui.t(clock.active()?"Bu bölüm başlayınca geçerli olur":"Dakika veya dk:sn"),Cards.muted);
        }catch(IllegalArgumentException ex){error(Ui.t("1 sn – 24 sa"));}
    }
    private void error(String s){message(s,Tools.coral);}
    private void focus(JTextField field){
        SwingUtilities.invokeLater(()->{if(!closed && field.isShowing()){field.requestFocusInWindow();field.selectAll();}});
    }
    private void topicPage(){
        var line=Tools.panel(new BorderLayout(6,0));line.add(topic);line.setPreferredSize(new Dimension(SPACE,34));
        var stack=Tools.panel(new BorderLayout(0,8));stack.setBorder(BorderFactory.createEmptyBorder(3,0,0,0));
        stack.add(line,BorderLayout.NORTH);
        if(clock.focus){
            if(own()!=null)line.add(clear,BorderLayout.EAST);
            stack.add(chips);suggest();
        }else{stack.add(chips);names.removeAll();advise("En fazla 80 karakter",Cards.muted);}
        body.add(stack,BorderLayout.NORTH);focus(topic);
    }
    /** Opens on the name, ready to be replaced. */
    void subject(){showPage(1);topic.selectAll();}
    private String own(){return StudyTopics.named(clock.topic());}
    private void pick(String name){topic.setText(name);save.run();}
    private StudyTopics.Palette colors(){return clock.history.palette(TimerGate.live(),System.currentTimeMillis());}
    /** The colour that the name in the field has or would get. */
    private final class Mark extends EmptyBorder {
        Mark(){super(6,29,6,8);}
        @Override public void paintBorder(Component c,Graphics g,int x,int y,int width,int height){
            String name=StudyTopics.named(topic.getText());
            TopicInk.dot((Graphics2D)g,colors().preview(name,System.currentTimeMillis()),x+11,y+height/2.-4.5,9,CardStyle.FG);
        }
    }
    /** Recent topics that fit the words in the field, each one click away. */
    private void suggest(){
        if(closed||page!=1||!clock.focus)return;
        String name=StudyTopics.named(topic.getText()),own=own();
        names.removeAll();
        boolean several=false;
        var fitting=StudyTopics.suggestions(recent,topic.getText(),own);
        if(StudyTopics.clean(topic.getText()).length()>80)advise("Konuyu 80 karaktere indir",Tools.coral);
        else if(!fitting.isEmpty()){
            var row=new ArrayList<JButton>();
            for(String item:fitting)row.add(chip(item));
            int all=row.stream().mapToInt(chip->chip.getPreferredSize().width+6).sum()-6;
            several=all>SPACE;
            if(!several)turned=0;
            int free=SPACE-(several?34:0),last=turned;
            for(;last<row.size();last++){
                var chip=row.get(last);int width=chip.getPreferredSize().width;
                if(width>free)break;
                free-=width+6;names.add(chip);names.add(Box.createHorizontalStrut(6));
            }
            following=last<row.size()?last:0;
        }else if(name!=null&&!StudyTopics.id(name).equals(StudyTopics.id(own)))advise("Yeni konu, kendi rengini alır.",Cards.muted);
        else if(name==null&&!topic.getText().isBlank())advise("Bu ad konusuz sayılır.",Cards.muted);
        else advise("Ne için çalıştığını yaz",Cards.muted);
        more.setVisible(several);
        chips.revalidate();chips.repaint();topic.repaint();
    }
    private void advise(String words,Color tint){
        message(Ui.t(words),tint);hint.setBorder(BorderFactory.createEmptyBorder(6,11,0,8));names.add(hint);
    }
    /** The name is painted as it was written and never read as markup. */
    private JButton chip(String name){
        var b=control("",()->pick(name));b.putClientProperty("html.disable",true);
        b.setIcon(new TopicInk.Dot(colors().preview(name,System.currentTimeMillis())));b.setIconTextGap(6);
        b.setBorder(BorderFactory.createEmptyBorder(5,10,5,8));
        b.setText(CardStyle.fit(b.getFontMetrics(b.getFont()),name,LONGEST));
        b.setToolTipText(Ui.t("Konu: ")+name);b.getAccessibleContext().setAccessibleName(Ui.t("Konu: ")+name);
        return b;
    }
    // The controls of this page change in place, so the keyboard stays on them.
    private JButton options(String[] names,int index,java.util.function.IntConsumer choose,String label){
        var b=control("",()->{});b.setToolTipText(label);
        java.util.function.IntConsumer show=n->{b.setText(Ui.t(names[n])+"  ▾");b.getAccessibleContext().setAccessibleName(label+", "+Ui.t(names[n]));};
        show.accept(index);
        b.addActionListener(e->{var menu=new JPopupMenu();
            for(int i=0;i<names.length;i++){
                int value=i;
                menu.add(Ui.t(names[i])).addActionListener(event->{sample.stop();choose.accept(value);show.accept(value);});
            }
            menu.show(b,0,b.getHeight());
        });return b;
    }
    private void soundPage(){
        var listen=control("Dinle",()->sample.play(sound,0));
        java.util.function.IntConsumer choose=n->{sound=n;listen.setEnabled(n<TimeChime.NAMES.length-1);};choose.accept(sound);
        var voice=options(TimeChime.NAMES,sound,choose,Ui.t("Alarm sesi"));
        var duration=options(TimeChime.DURATIONS,repeat,n->repeat=n,Ui.t("Çalma süresi"));
        if(!clock.focus){body.add(Tools.grid(2,1,Tools.grid(1,2,voice,duration),listen));return;}
        // Everything that happens at the end of a stage is on one page.
        var automatic=control("",()->{});
        Runnable show=()->{automatic.setText(Ui.t("Otomatik geçiş · ")+Ui.t(auto?"Açık":"Kapalı"));automatic.setForeground(auto?accent:Cards.muted);};
        show.run();automatic.addActionListener(e->{auto=!auto;show.run();});
        var end=Tools.panel(new BorderLayout(6,0));listen.setPreferredSize(new Dimension(84,28));
        end.add(listen,BorderLayout.WEST);end.add(automatic);
        body.add(Tools.grid(2,1,Tools.grid(1,2,voice,duration),end));
    }
    void preset(int minutes){
        durations[0].setText(TimeModel.clock(minutes*60_000L,false));
        if(clock.focus)durations[1].setText(minutes==25?"5:00":"10:00");
        stage=0;showPage(0);
    }
    boolean commit(long now){
        if(closed)return false;
        String subject=clock.focus?StudyTopics.clean(topic.getText()):topic.getText().strip();
        if(subject.length()>80){showPage(1);if(!clock.focus)error(Ui.t("Etiketi kısalt"));return false;}
        if(clock.focus&&StudyTopics.named(subject)==null)subject="";
        long[] ms=new long[durations.length];
        for(int i=0;i<ms.length;i++){
            try{ms[i]=TimeModel.parse(durations[i].getText());}
            catch(IllegalArgumentException ex){stage=i;showPage(0);error(Ui.t("1 sn – 24 sa"));return false;}
        }
        if(!clock.updateDurations(ms,now)){
            stage=clock.stageIndex();showPage(0);error(endHint(clock,ms[stage],now,ZoneId.systemDefault()));return false;
        }
        clock.rename(subject,now);
        if(clock.focus)clock.data.setProperty("time.auto",Boolean.toString(auto));
        clock.data.setProperty("time.sound",Integer.toString(sound));clock.data.setProperty("time.repeat",Integer.toString(repeat));
        return true;
    }
    void close(){closed=true;estimate.stop();sample.stop();}
}
