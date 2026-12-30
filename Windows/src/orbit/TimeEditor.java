package orbit;

import java.awt.*;
import java.awt.event.*;
import java.util.Objects;
import java.time.*;
import javax.swing.*;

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
    private final boolean narrow;
    private boolean closed;
    private final Timer estimate=new Timer(1000,e->{if(page==0&&!closed)guide();});

    TimeEditor(TimeModel model,boolean narrow,int sound,int repeat,Runnable save,Runnable cancel){
        super(new BorderLayout(6,5));
        this.clock=model;this.narrow=narrow;this.sound=sound;this.repeat=repeat;this.save=save;this.cancel=cancel;
        setOpaque(false);setBorder(BorderFactory.createEmptyBorder(13,narrow?13:17,13,narrow?13:17));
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
            field.setFont(Tools.font(narrow?13:19));field.setHorizontalAlignment(SwingConstants.CENTER);
            field.setBorder(BorderFactory.createEmptyBorder(2,3,2,3));
            int step=i;Ui.tip(field,model.focus?stageName(step):"Süre");
            field.addActionListener(e->save.run());durations[i]=field;
            Tools.listen(field,()->{if(page==0&&durations[stage]==field)guide();});
        }
        topic=Tools.input(model.data.getProperty("time.label",""),model.focus?"Çalışma konusu":"Etiket");
        topic.getAccessibleContext().setAccessibleName(Ui.t(titles[1]));topic.addActionListener(e->save.run());
        apply=control("Uygula",save);CardStyle.accent(apply,accent);
        add(Tools.grid(1,2,control("Vazgeç",cancel),apply),BorderLayout.SOUTH);
        registerKeyboardAction(e->cancel.run(),KeyStroke.getKeyStroke("ESCAPE"),WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
        showPage(0);
        Ui.on(this,()->{
            if(closed)return;
            if(page==0)guide();else if(page==2)showPage(page);
            else{
                hint.setText(Ui.t("En fazla 80 karakter"));
                for(Component child:body.getComponents())if(child instanceof JButton b)
                    b.setText(Ui.t("Otomatik geçiş   ·   ")+Ui.t(auto?"Açık":"Kapalı"));
            }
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
        b.setFont(Tools.font(narrow?11:12).deriveFont(Font.BOLD));return b;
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
        var adjust=Tools.panel(new BorderLayout(narrow?3:6,0));
        for(int dir:new int[]{-1,1}){
            var buttons=Tools.grid(1,narrow?1:2);
            for(int step:narrow?new int[]{dir}:dir<0?new int[]{-5,-1}:new int[]{1,5}){
                JButton button=control((step>0?"+":"−")+Math.abs(step),()->{
                    try{long ms=TimeModel.parse(value.getText())+step*60_000L;
                        value.setText(TimeModel.clock(Math.max(1000,Math.min(ms,86400000)),false));guide();
                    }catch(IllegalArgumentException ex){error(Ui.t("1 sn – 24 sa"));}
                });
                button.setPreferredSize(new Dimension(narrow?28:42,28));
                Runnable description=()->button.setToolTipText(Ui.en()?(step>0?"Add ":"Subtract ")+Math.abs(step)+(Math.abs(step)==1?" minute":" minutes"):
                        Math.abs(step)+" dakika "+(step>0?"ekle":"çıkar"));
                    description.run();Ui.on(button,description);buttons.add(button);
            }
            adjust.add(buttons,dir<0?BorderLayout.WEST:BorderLayout.EAST);
        }
        adjust.add(value);
        body.add(adjust);body.add(hint,BorderLayout.SOUTH);guide();focus(value);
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
        int size=12,space=narrow?148:312;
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
            }else message(Ui.t("Dakika veya dk:sn"),Cards.muted);
        }catch(IllegalArgumentException ex){error(Ui.t("1 sn – 24 sa"));}
    }
    private void error(String s){message(s,Tools.coral);}
    private void focus(JTextField field){
        SwingUtilities.invokeLater(()->{if(!closed && field.isShowing()){field.requestFocusInWindow();field.selectAll();}});
    }
    private void topicPage(){
        var edit=Tools.panel(new BorderLayout(6,0));edit.add(topic);focus(topic);
        if(clock.focus){
            var recent=clock.history.recent();
            if(!recent.isEmpty()){
                var list=control("Son konular",()->{});
                list.addActionListener(e->{var menu=new JPopupMenu();
                    for(String item:recent){
                        var option=new JMenuItem();option.putClientProperty("html.disable",true);option.setText(item);
                        option.addActionListener(event->topic.setText(item));menu.add(option);
                    }
                    menu.show(list,0,list.getHeight());
                });
                edit.add(list,BorderLayout.EAST);
            }
            var automatic=control("",()->{auto=!auto;showPage(1);});
            automatic.setText(Ui.t("Otomatik geçiş   ·   ")+(auto?Ui.t("Açık"):Ui.t("Kapalı")));automatic.setForeground(auto?accent:Cards.muted);
            body.add(automatic,BorderLayout.NORTH);
        }
        body.add(edit);hint.setText(Ui.t("En fazla 80 karakter"));hint.setForeground(Cards.muted);body.add(hint,BorderLayout.SOUTH);
    }
    private JButton options(String[] names,int index,java.util.function.IntConsumer choose,String label){
        var b=control(Ui.t(names[index])+"  ▾",()->{});b.getAccessibleContext().setAccessibleName(label+", "+Ui.t(names[index]));b.setToolTipText(label);
        b.addActionListener(e->{var menu=new JPopupMenu();
            for(int i=0;i<names.length;i++){
                int value=i;
                menu.add(Ui.t(names[i])).addActionListener(event->{sample.stop();choose.accept(value);showPage(2);});
            }
            menu.show(b,0,b.getHeight());
        });return b;
    }
    private void soundPage(){
        var voice=options(TimeChime.NAMES,sound,n->sound=n,Ui.t("Alarm sesi"));
        var duration=options(TimeChime.DURATIONS,repeat,n->repeat=n,Ui.t("Çalma süresi"));
        var listen=control("Dinle",()->sample.play(sound,0));
        listen.setEnabled(sound<TimeChime.NAMES.length-1);
        if(narrow)body.add(Tools.grid(3,1,voice,duration,listen));
        else body.add(Tools.grid(2,1,Tools.grid(1,2,voice,duration),listen));
    }
    void preset(int minutes){
        durations[0].setText(TimeModel.clock(minutes*60_000L,false));
        if(clock.focus)durations[1].setText(minutes==25?"5:00":"10:00");
        stage=0;showPage(0);
    }
    boolean commit(long now){
        if(closed)return false;
        String subject=Objects.toString(topic.getText(),"").strip();
        if(subject.length()>80){showPage(1);error(Ui.t("Etiketi kısalt"));return false;}
        long[] ms=new long[durations.length];
        for(int i=0;i<ms.length;i++){
            try{ms[i]=TimeModel.parse(durations[i].getText());}
            catch(IllegalArgumentException ex){stage=i;showPage(0);error(Ui.t("1 sn – 24 sa"));return false;}
        }
        if(!clock.updateDurations(ms,now)){
            stage=clock.stageIndex();showPage(0);error(endHint(clock,ms[stage],now,ZoneId.systemDefault()));return false;
        }
        boolean rename=clock.studying() && clock.running() && !(subject.isEmpty()?"Odak":subject).equals(clock.topic());
        if(rename)clock.toggle(now);
        clock.data.setProperty("time.label",subject);
        if(clock.focus)clock.data.setProperty("time.auto",Boolean.toString(auto));
        clock.data.setProperty("time.sound",Integer.toString(sound));clock.data.setProperty("time.repeat",Integer.toString(repeat));
        if(rename)clock.toggle(now);
        return true;
    }
    void close(){closed=true;estimate.stop();sample.stop();}
}
