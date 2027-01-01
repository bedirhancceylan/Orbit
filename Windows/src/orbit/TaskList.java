package orbit;

import java.awt.*;

import java.util.function.LongSupplier;
import javax.swing.*;
import static orbit.Tools.*;

/** A single card. Its task input survives every footer swap. No source-row
 * identity is persisted or reconstructed by matching text. */
final class TaskList {
    private final Card card;
    private final JPanel footer=panel(new BorderLayout(0,5)),head=panel(new BorderLayout(7,0));
    private final RowList list=new RowList(50,5);
    private final Items items;
    final JTextField draft=input("","Yeni görev"),subject=input("","Çalışma konusu");
    private final JLabel duration=center("",17,green),summary=text("",12,faint),message=text("",12,faint);
    private final JPanel inputRow;
    private final JButton undo=button("Geri al",this::restore);
    private final java.util.List<JButton> focusActions=new java.util.ArrayList<>();
    final TaskFocus focus;
    private boolean adding,leaving;
    private JButton toggle;

    private int minutes=25;

    static String[] sampleRows(){
        return new String[]{Ui.t("Ders programını güncelle"),Ui.t("Haftalık özeti hazırla"),Ui.t("Kitapları iade et")};
    }
    private void sample(){
        if(!card.preview)return;
        var rows=sampleRows();
        for(int i=0;i<rows.length;i++)rows[i]=(i==0?"1":"0")+rows[i];
        items.sample(rows);
    }
    TaskList(Card c,LongSupplier source){
        card=c;items=new Items(c);sample();
        focus=new TaskFocus(c,source,this::controls,this::updateClock);
        inputRow=row(draft,button("+ Ekle",this::add));
        card.top(head);card.add(list);card.foot(footer);
        draft.addActionListener(e->add());
        draft.setToolTipText(Ui.t("Görev yaz ve Enter’a bas"));
        subject.addActionListener(e->start());
        card.registerKeyboardAction(e->escape(),KeyStroke.getKeyStroke("ESCAPE"),JComponent.WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
        card.addPropertyChangeListener(Ink.flag,e->{rows();controls();});
        Ui.on(card,()->{
            sample();
            draft.setToolTipText(Ui.t("Görev yaz ve Enter’a bas"));
            rows();controls();
        });
        rows();controls();
    }
    private int count(){return items.count();}
    private String entry(int i){return items.get(i);}
    private void error(String value){
        message.setForeground(coral);message.setText(value);draft.requestFocusInWindow();
    }
    private void add(){
        if(card.preview||card.closed()||focus.hidden())return;
        String title=draft.getText().strip();
        if(title.isEmpty()){
            if(adding){adding=false;controls();return;}
            error(Ui.t("Görev yaz ve Enter’a bas."));return;
        }
        if(title.length()>2048){error(Ui.t("Metin çok uzun."));return;}
        if(items.full()){error(Ui.t("Listede en fazla 500 kayıt olabilir."));return;}
        items.add(java.util.List.of("0"+title));
        draft.setText("");adding=false;rows();controls();list.reveal(count()-1);
        if(draft.isShowing())draft.requestFocusInWindow();
    }
    private void toggle(int index){
        if(card.preview||card.closed()||focus.hidden()||index>=count())return;
        String value=entry(index);if(value.isEmpty())return;
        if(focus.selected(index)){focus.detach();subject.setText("");}
        items.set(index,(value.startsWith("1")?"0":"1")+value.substring(1));
        rows();controls();
        // The last one of all gets a check of its own beside the count.
        if(summary.getIcon()!=null)ResultMotion.of(summary).start();
        if(list.row(index) instanceof JPanel line&&line.getComponent(0) instanceof JButton target){
            target.requestFocusInWindow();
            ResultMotion.of(target).start();
        }
    }
    private void remove(int index){
        if(card.preview||card.closed()||focus.hidden()||index>=count())return;
        if(focus.selected(index))subject.setText("");
        focus.removed(index);items.remove(index);
        rows();controls();
        // Before a round and at its questions the way back is not in sight.
        if(undo.isShowing())undo.requestFocusInWindow();
        else if(list.row(index)!=null)list.focus(index);
        else{var first=control(footer);if(first!=null)first.requestFocusInWindow();}
    }
    /** The first part that the keyboard can use. */
    private static Component control(Component part){
        if(part instanceof AbstractButton||part instanceof JTextField)return part;
        if(part instanceof Container box)for(var child:box.getComponents()){var first=control(child);if(first!=null)return first;}
        return null;
    }
    private void restore(){
        if(card.preview||focus.hidden())return;
        int at=items.restore();if(at<0)return;
        focus.returned(at);rows();controls();list.focus(at);
    }
    private static void taskTitle(JButton button,String title,boolean checked){
        button.setUI(new javax.swing.plaf.basic.BasicButtonUI(){
            @Override public void paint(Graphics raw,JComponent c){
                var g=(Graphics2D)raw.create();Cards.quality(g);
                int x=9,mid=c.getHeight()/2;
                if(button.getIcon()!=null){
                    var icon=button.getIcon();icon.paintIcon(c,g,x,mid-icon.getIconHeight()/2);
                    x+=icon.getIconWidth()+2;
                }
                g.setStroke(new BasicStroke(1.5f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                // The check draws itself in its ring and the words step back. An open task comes forward again.
                double come=c.getClientProperty(ResultMotion.KEY) instanceof ResultMotion m?m.fraction():1,r=7+(1-come)*2.5;
                g.setColor(checked?CardLook.mix(faint,green,come):CardLook.mix(green,faint,come));g.draw(new java.awt.geom.Ellipse2D.Double(x+7-r,mid-r,r*2,r*2));
                if(checked)ToolWork.tick(g,x+3,mid,8,come);
                x+=21;
                int width=c.getWidth()-x-7;
                g.setColor(CardLook.mix(checked?white:faint,button.getForeground(),come));g.setFont(button.getFont());
                var metrics=g.getFontMetrics();int dy=(metrics.getAscent()-metrics.getDescent())/2;
                if(metrics.stringWidth(title)<=width)g.drawString(title,x,mid+dy);
                else{
                    String prefix=CardStyle.fit(metrics,title,width+metrics.stringWidth("…"));
                    int count=prefix.endsWith("…")?prefix.length()-1:prefix.length();
                    int space=title.lastIndexOf(' ',count);
                    if(space>count/2)count=space;
                    String first=title.substring(0,Math.max(0,count));
                    String rest=title.substring(first.length()).stripLeading();
                    g.drawString(CardStyle.fit(metrics,first,width),x,mid+dy-9);
                    g.drawString(CardStyle.fit(metrics,rest,width),x,mid+dy+9);
                }
                g.dispose();
            }
        });
    }
    private void rows(){
        int scroll=list.scrolled(),done=0;
        list.clear();focusActions.clear();
        for(int i=0;i<count();i++){
            int index=i;
            String item=entry(i);
            boolean checked=item.startsWith("1");
            if(checked)done++;
            String title=item.isEmpty()?"":item.substring(1);
            JButton open=button("",()->toggle(index));
            open.putClientProperty("html.disable",true);
            open.setText((checked?"✓   ":"○   ")+title);
            open.setHorizontalAlignment(SwingConstants.LEADING);open.setFont(CardStyle.font(Font.PLAIN,13));
            open.setToolTipText(" "+title);open.getAccessibleContext().setAccessibleName(title);
            open.setPreferredSize(new Dimension(128,50));
            if(Ink.active(card)){open.setIcon(Ink.notebook(index));open.setBackground(Ink.black);}
            taskTitle(open,title,checked);
            if(checked)open.setForeground(faint);
            JButton remove=small("Kaldır","Listeden kaldır",()->remove(index));
            JButton choose=button("Odaklan",()->choose(index));
            Ui.tip(choose,"Odaklan");choose.setFont(font(12));choose.setVisible(!checked);focusActions.add(choose);
            choose.getAccessibleContext().setAccessibleDescription(title);
            // The task has the plate. What can be done with it stands beside it without a second one.
            choose.setBackground(new Color(0,0,0,0));choose.setBorder(BorderFactory.createEmptyBorder(5,5,5,3));
            var actions=panel(new BorderLayout(3,0));actions.add(choose);actions.add(remove,BorderLayout.EAST);
            list.append(row(open,actions),index,title);
        }
        summary.setText(count()==0?"":done+" / "+count()+Ui.t(" tamamlandı"));
        boolean all=done>0&&done==count();summary.setForeground(all?green:faint);summary.setIcon(all?new ToolWork.Tick(summary):null);
        if(count()==0)list.empty("Toplu seç","İlk görevini ekle","Bitince işaretle, istersen süre tut.");
        list.show(scroll);
    }
    void choose(int index){
        if(card.closed()||card.preview||focus.hidden())return;
        if(focus.stage()!=TaskFocus.Stage.LIST){adding=false;controls();return;}
        if(!entry(index).startsWith("0"))return;
        minutes=25;subject.setText(topic(entry(index).substring(1)));subject.setCaretPosition(0);
        focus.draft(index);
    }
    /** The words of a long task that a topic has room for. */
    static String topic(String title){
        if(title.length()<=80)return title;
        int end=title.lastIndexOf(' ',80);
        if(end<40)end=Character.isLowSurrogate(title.charAt(80))?79:80;
        return title.substring(0,end).strip();
    }
    void start(){
        if(focus.stage()!=TaskFocus.Stage.DRAFT||focus.hidden())return;
        if(subject.getText().length()>80){
            message.setForeground(coral);message.setText(Ui.t("Konuyu 80 karaktere indir"));
            subject.requestFocusInWindow();return;
        }
        if(!focus.start(subject.getText(),minutes*60_000L)){controls();return;}
        // The pressed button is gone. The keyboard goes on beside it and not to the top of the list.
        toggle.requestFocusInWindow();
    }
    private void escape(){
        if(adding||leaving){adding=leaving=false;controls();return;}
        focus.cancel();
        if(focus.stage()==TaskFocus.Stage.LIST)draft.requestFocusInWindow();
    }
    private String workedTime(){return span(focus.worked());}
    private String span(long ms){
        return ms%60_000==0?ms/60_000+Ui.t(" dk"):TimeModel.clock(ms,false);
    }
    private void updateClock(){
        String remaining=TimeModel.clock(focus.remaining(),false);
        if(!remaining.equals(duration.getText()))duration.setText(remaining);
    }
    private final JComponent mask=art((g,w,h)->{
        int x=w/2,y=h/2-17;
        g.setColor(ink);g.fillRoundRect(x-36,y-37,72,74,32,32);
        g.setColor(faint);g.setStroke(new BasicStroke(3,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        g.drawArc(x-10,y-19,20,20,0,180);g.drawLine(x-10,y-9,x-10,y-4);g.drawLine(x+10,y-9,x+10,y-4);
        g.drawRoundRect(x-17,y-4,34,23,9,9);g.fillOval(x-3,y+5,6,6);
        label(g,Ui.t("Görevlerin gizlendi"),x,y+65,15,faint);
    });
    /** The task of the round stays in sight, however long the list is. */
    private void reveal(){for(int i=0;i<count();i++)if(focus.selected(i)){list.reveal(i);return;}}
    private JPanel removed(){message.setText(Ui.t("Listeden kaldırıldı."));return row(message,undo);}
    private void controls(){
        if(card.closed())return;
        head.removeAll();footer.removeAll();list.setVisible(!focus.hidden());
        head.add(text("Görevler",16,white));
        if(focus.hidden()){
            head.add(text("Kilitli",13,faint),BorderLayout.EAST);
            card.add(mask);
            card.revalidate();card.repaint();return;
        }
        if(mask.getParent()==card){card.remove(mask);card.add(list);}
        var stage=focus.stage();
        message.setForeground(faint);message.setText("");
        boolean idle=stage==TaskFocus.Stage.LIST;
        for(int i=0;i<focusActions.size();i++){
            var b=focusActions.get(i);boolean selected=focus.selected(i);
            b.setText(selected?Ui.t("● Odak"):Ui.t("Odaklan"));b.setVisible(entry(i).startsWith("0")&&(idle||selected));
            b.setForeground(selected?green:blue);
        }
        updateClock();
        if(stage==TaskFocus.Stage.FAILED||stage==TaskFocus.Stage.UNVERIFIED)adding=false;
        if(idle||adding){
            if(!idle&&stage!=TaskFocus.Stage.DONE&&stage!=TaskFocus.Stage.FAILED){
                head.add(duration,BorderLayout.EAST);
            }else head.add(summary,BorderLayout.EAST);
            footer.add(inputRow);
            if(items.removed())footer.add(removed(),idle?BorderLayout.NORTH:BorderLayout.SOUTH);
            else footer.add(message,BorderLayout.SOUTH);
            if(!idle){
                var back=button("Çalışmaya dön",this::escape);
                footer.add(back,BorderLayout.NORTH);
            }
        }else{
            head.add(summary,BorderLayout.EAST);
            if(items.removed()&&(stage==TaskFocus.Stage.RUNNING||stage==TaskFocus.Stage.PAUSED||stage==TaskFocus.Stage.DONE))footer.add(removed(),BorderLayout.NORTH);
            if(stage==TaskFocus.Stage.DRAFT){
                var cancel=small("Kaldır","Vazgeç",this::escape);
                var source=focus.blocker();
                if(source!=null){
                    footer.add(text(source.reason(),14,faint),BorderLayout.NORTH);
                    footer.add(grid(1,2,button("Karta git",source::reveal),button("Vazgeç",this::escape)));
                }
                else{
                    var choose=button(minutes+Ui.t(" dk  ▾"),()->{});choose.addActionListener(e->{
                        JPopupMenu times=new JPopupMenu();
                        for(int m:new int[]{25,50})times.add(m+Ui.t(" dk")).addActionListener(ev->{minutes=m;controls();});
                        times.show(choose,0,-times.getPreferredSize().height);
                    });
                    var action=button("Başlat",this::start);CardStyle.accent(action,green);
                    footer.add(subject,BorderLayout.NORTH);
                    footer.add(row(grid(1,2,choose,action),cancel));
                    footer.add(message,BorderLayout.SOUTH);
                }
            }else if(stage==TaskFocus.Stage.RUNNING||stage==TaskFocus.Stage.PAUSED){
                var add=button("+",()->{adding=true;controls();draft.requestFocusInWindow();});
                add.getAccessibleContext().setAccessibleName(Ui.t("Yeni görev"));
                head.add(row(summary,add),BorderLayout.EAST);
                String session=focus.identity();
                toggle=button(focus.running()?Ui.t("Duraklat"):Ui.t("Sürdür"),()->{
                    if(focus.stage()!=stage||!focus.identity().equals(session))return;
                    if(focus.running())focus.pause();
                    else if(focus.blocked())TimerGate.explain(card,null);
                    else focus.resume();
                });
                CardStyle.accent(toggle,green);
                toggle.addFocusListener(new java.awt.event.FocusAdapter(){@Override public void focusGained(java.awt.event.FocusEvent e){reveal();}});
                footer.add(row(duration,row(toggle,button("Bitir",focus::review))));
            }else if(stage==TaskFocus.Stage.CONFIRM){
                String prompt=Ui.t("%s çalıştın. Turu bitir?").formatted(workedTime());
                footer.add(text(prompt,14,faint),BorderLayout.NORTH);
                footer.add(row(button("Duraklatılmış bırak",this::escape),button("Bitir",focus::finish)));
            }else if(stage==TaskFocus.Stage.FAILED){
                boolean restored=focus.waiting()>0;
                String reason=restored?Ui.t("%s kaydedilmeyi bekliyor.").formatted(span(focus.waiting())):Ui.t("Süre kaydedilemedi.");
                String next=Ui.t(restored?"Görev adı geri alınamadı.":"Kartı açık tutup tekrar dene.");
                footer.add(grid(2,1,text(reason,14,coral),text(next,13,faint)));
                footer.add(button("Tekrar dene",focus::retry),BorderLayout.SOUTH);
            }else if(stage==TaskFocus.Stage.UNVERIFIED){
                if(leaving){
                    footer.add(text("Yarım kalan tur silinsin mi? Geçmişin korunur.",12,faint),BorderLayout.NORTH);
                    footer.add(grid(1,2,button("Vazgeç",this::escape),button("Turu sil",()->{leaving=false;focus.discard();})));
                }else{
                    var words=text(focus.again()?"Süre kaydedilemedi.":"Kayıt doğrulanamadı.",14,coral);var leave=button("Turu bırak",()->{leaving=true;controls();});
                    if(focus.again()){footer.add(words,BorderLayout.NORTH);footer.add(grid(1,2,leave,button("Tekrar dene",focus::retry)));}
                    else footer.add(row(words,leave));
                }
            }else{
                String saved=focus.recovered()==focus.worked()&&focus.recovered()>0
                    ?Ui.t("%s Odak olarak kaydedildi.").formatted(workedTime()):workedTime()+Ui.t(" kaydedildi");
                footer.add(row(text(saved,14,green),button("Bitti",this::escape)));
            }
            if(focus.recovered()>0&&stage!=TaskFocus.Stage.DONE){
                String note=Ui.t("%s Odak olarak kaydedildi.").formatted(span(focus.recovered()));
                footer.add(text(note,13,green),BorderLayout.SOUTH);
            }
        }
        card.revalidate();card.repaint();
        if(!idle&&!adding){card.validate();reveal();}
    }
}
