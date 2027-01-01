package orbit;

import java.awt.*;
import java.awt.event.*;
import java.util.*;
import java.util.List;
import java.util.function.*;
import javax.swing.*;

/** A page on the card itself, instead of a window of the system in front of it. The card
 * waits below, unchanged. Escape and "Vazgeç" leave everything as it was. */
final class CardSheet extends JPanel {
    private static final String OPEN="orbit.sheet";
    private final JComponent card;
    private final List<Component> below=new ArrayList<>();
    private final Component middle,before;
    private final JLabel message=Tools.text("",12,Tools.faint);
    private final ResultMotion arrival=ResultMotion.of(this);
    /** Whether somebody still has to answer. A message or something to read does not wait. */
    private final boolean waits;

    private CardSheet(JComponent card,JComponent head,JComponent body,String detail,boolean waits){
        super(new BorderLayout(8,8));this.card=card;this.waits=waits;setOpaque(false);
        if(card.getInsets().left==0)setBorder(BorderFactory.createEmptyBorder(CardLook.INSET,CardLook.INSET,CardLook.INSET,CardLook.INSET));
        before=KeyboardFocusManager.getCurrentKeyboardFocusManager().getFocusOwner();
        var layout=(BorderLayout)card.getLayout();middle=layout.getLayoutComponent(BorderLayout.CENTER);
        for(var part:card.getComponents())if(part.isVisible()){below.add(part);part.setVisible(false);}
        add(head,BorderLayout.NORTH);add(body);say(detail,false);
        card.putClientProperty(OPEN,this);card.add(this);
        registerKeyboardAction(e->close(),KeyStroke.getKeyStroke("ESCAPE"),WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
        card.revalidate();card.repaint();arrival.start();
    }
    static boolean open(JComponent card){return card.getClientProperty(OPEN)!=null;}
    /** A form with typed words or a question without an answer, on the card or on its surface. */
    static boolean waiting(JComponent card){
        return card.getClientProperty(OPEN) instanceof CardSheet own&&own.waits||
            surface(card).getClientProperty(OPEN) instanceof CardSheet above&&above.waits;
    }
    /** Closes what is open there, as Escape does. */
    static void leave(JComponent card){if(card.getClientProperty(OPEN) instanceof CardSheet sheet)sheet.close();}
    /** The surface of a card that paints or fills itself. The page covers it and the card stays as it is. */
    static JComponent surface(JComponent card){
        return SwingUtilities.getAncestorOfClass(Cards.Surface.class,card) instanceof JComponent surface?surface:card;
    }
    private void say(String words,boolean fault){
        message.setForeground(fault?Tools.coral:Tools.faint);message.setText(Ui.t(words));message.setToolTipText(Ui.t(words));
        message.getAccessibleContext().setAccessibleName(Ui.t(words));
    }
    /** At the foot: what is wrong or worth knowing, then the two ways out. */
    private JButton foot(String confirm,Runnable action,boolean leave){
        var ways=Tools.panel(new GridLayout(1,leave?2:1,6,0));
        if(leave)ways.add(enter(Tools.button("Vazgeç",this::close)));
        var yes=Tools.button(confirm,action);CardStyle.accent(yes,Tools.green);ways.add(enter(yes));
        var foot=Tools.panel(new BorderLayout(0,6));foot.add(message,BorderLayout.NORTH);foot.add(ways);add(foot,BorderLayout.SOUTH);
        return (JButton)ways.getComponent(0);
    }
    /** Enter presses the button that has the focus, like everywhere in Windows. */
    private static JButton enter(JButton button){
        button.registerKeyboardAction(e->button.doClick(0),KeyStroke.getKeyStroke("ENTER"),WHEN_FOCUSED);return button;
    }
    /** The focus begins on the harmless way out, and whoever cannot see the page hears there what it says. */
    private void begin(JButton first,String... words){
        String said=String.join(" ",Arrays.stream(words).map(Ui::t).filter(w->!w.isBlank()).toList());
        getAccessibleContext().setAccessibleName(said);first.getAccessibleContext().setAccessibleDescription(said);
        SwingUtilities.invokeLater(()->{if(first.isShowing())first.requestFocusInWindow();});
    }
    void close(){
        if(card.getClientProperty(OPEN)!=this)return;
        card.putClientProperty(OPEN,null);card.remove(this);
        for(var part:below)part.setVisible(true);
        if(middle!=null)((BorderLayout)card.getLayout()).addLayoutComponent(middle,BorderLayout.CENTER);
        card.revalidate();card.repaint();
        if(before!=null&&before.isShowing())before.requestFocusInWindow();
    }
    @Override protected void paintChildren(Graphics original){
        double rest=arrival.rest();
        if(rest==0){super.paintChildren(original);return;}
        var g=(Graphics2D)original.create();g.translate(0,6*rest);
        g.setComposite(AlphaComposite.SrcOver.derive((float)(1-rest)));super.paintChildren(g);g.dispose();
    }
    private static boolean busy(JComponent card){return card instanceof Tools.Card tool&&(tool.preview||tool.closed())||open(card);}

    /** A small form. The answer is null when it was taken, otherwise what is wrong with it. With
     * more than one field the wrong one is marked, otherwise it is the first. */
    static void form(Tools.Card card,String title,JComponent body,String detail,String confirm,JTextField first,Supplier<String> commit){
        if(busy(card))return;
        // Fields keep their height and stand in the middle of the free room.
        var room=Tools.panel(new GridBagLayout());var whole=new GridBagConstraints();
        whole.weightx=1;whole.fill=GridBagConstraints.HORIZONTAL;room.add(body,whole);
        for(var field:fields(body))field.setPreferredSize(new Dimension(field.getPreferredSize().width,36));
        var sheet=new CardSheet(card,Tools.text(title,15,Tools.white),room,detail,true);
        Runnable calm=()->{for(var field:fields(body)){Tools.wrong(field,false);field.getAccessibleContext().setAccessibleDescription(Ui.t(detail));}};
        Runnable take=()->{
            calm.run();String wrong=commit.get();
            if(wrong==null){sheet.close();return;}
            var place=fields(body).stream().filter(Tools::wrong).findFirst().orElse(first);
            sheet.say(wrong,true);Tools.wrong(place,true);
            place.getAccessibleContext().setAccessibleDescription(Ui.t(wrong));place.requestFocusInWindow();
        };
        sheet.foot(confirm,take,true);calm.run();
        for(var field:fields(body)){
            field.addActionListener(e->take.run());
            Tools.listen(field,()->{calm.run();sheet.say(detail,false);});
        }
        SwingUtilities.invokeLater(()->{first.requestFocusInWindow();first.selectAll();});
    }
    private static List<JTextField> fields(Container box){
        var found=new ArrayList<JTextField>();if(box instanceof JTextField field)found.add(field);
        for(var part:box.getComponents())if(part instanceof Container inner)found.addAll(fields(inner));
        return found;
    }
    static void ask(JComponent card,String question,String detail,String confirm,Runnable yes){
        if(busy(card))return;
        var words=Tools.area(Ui.t(detail),"");words.setEditable(false);words.setFocusable(false);words.setBackground(new Color(0,0,0,0));
        words.setBorder(null);words.setFont(CardStyle.font(Font.PLAIN,13));words.setForeground(Tools.faint);
        var sheet=new CardSheet(card,Tools.text(question,15,Tools.white),words,"",true);
        sheet.begin(sheet.foot(confirm,()->{sheet.close();yes.run();},true),question,detail);
    }
    /** Something that did not work, in words. */
    static void tell(Tools.Card card,String words){if(!card.preview&&!card.closed())tell(card,Tools.originalName(card.kind),words);}
    static void tell(JComponent card,String title,String words){
        if(card.getClientProperty(OPEN) instanceof CardSheet sheet){sheet.say(words,true);return;}
        var text=Tools.area(Ui.t(words),"");text.setEditable(false);text.setFocusable(false);text.setBackground(new Color(0,0,0,0));
        text.setBorder(null);text.setFont(CardStyle.font(Font.PLAIN,14));
        var sheet=new CardSheet(card,Tools.text(title,15,Tools.white),text,"",false);sheet.begin(sheet.foot("Tamam",sheet::close,false),title,words);
    }

    /** Something to read, like the laps of the stopwatch. */
    static void show(JComponent card,String title,JComponent body){show(card,title,Tools.panel(null),body);}
    /** The same with a figure beside the title, which takes all the room up to the way out. */
    static void show(JComponent card,String title,JComponent figure,JComponent body){
        if(busy(card))return;
        var leave=enter(Tools.small("Kaldır","Kapat",()->leave(card)));
        var line=Tools.panel(new BorderLayout(8,0));line.add(Tools.text(title,15,Tools.white),BorderLayout.WEST);line.add(figure);
        var sheet=new CardSheet(card,Tools.row(line,leave),body,"",false);sheet.getAccessibleContext().setAccessibleName(Ui.t(title));
        // Nothing in such a list takes the focus, so its keys work from the whole page.
        if(body instanceof RowList list)list.keys(sheet);
        SwingUtilities.invokeLater(leave::requestFocusInWindow);
    }

    /** One line to choose, a second one beside it and more words that the search knows. */
    record Choice(String name,String detail,String words){Choice(String name,String detail){this(name,detail,"");}}
    /** Extras stand beside the way out, like the arrows that move a city. They close the page too. */
    static void choose(Tools.Card card,String title,List<Choice> all,int current,IntConsumer picked,JButton... extras){
        if(busy(card))return;
        var model=new DefaultListModel<Integer>();
        var list=new JList<>(model);
        // The title of a long list is the field that searches it. A wide card keeps three rows then.
        boolean many=all.size()>10;
        var search=Tools.input("",title);search.putClientProperty(Tools.HINT,true);
        var leave=Tools.panel(new GridLayout(1,extras.length+1,2,0));
        for(var extra:extras){extra.addActionListener(e->leave(card));leave.add(enter(extra));}
        leave.add(enter(Tools.small("Kaldır","Vazgeç",()->leave(card))));
        list.setOpaque(false);list.setFixedCellHeight(ROW);list.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        // Without a fixed width every change of the list measures all of its rows.
        list.setFixedCellWidth(200);list.getAccessibleContext().setAccessibleName(Ui.t(title));
        var line=new Line();list.setCellRenderer((owner,index,position,chosen,focus)->line.of(all.get(index),chosen,index==current));
        var pane=Tools.scroll(list);pane.getVerticalScrollBar().setUnitIncrement(ROW);pane.setHorizontalScrollBarPolicy(ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
        var frame=new JPanel(null){
            @Override public void doLayout(){pane.setBounds(0,0,getWidth(),Math.max(ROW,getHeight()/ROW*ROW));}
            @Override public Dimension getPreferredSize(){return new Dimension(240,3*ROW);}
            @Override protected void paintComponent(Graphics original){
                if(!model.isEmpty())return;
                var g=(Graphics2D)original.create();Cards.quality(g);
                Tools.label(g,Ui.t(NONE),getWidth()/2,getHeight()/2,14,Tools.faint);g.dispose();
            }
        };
        frame.setOpaque(false);frame.add(pane);
        var sheet=new CardSheet(card,Tools.row(many?search:Tools.text(title,15,Tools.white),leave),frame,"",true);
        // The rows never change while the page is open, so their letters are folded once and not at every key.
        var names=all.stream().map(row->Gallery.normalized(row.name)).toList();
        var known=all.stream().map(row->Gallery.normalized(row.name+" "+row.detail+" "+row.words)).toList();
        Runnable filter=()->{
            // The whole name first, so Enter after Bali never takes Balıkesir, then names that begin with
            // what was typed, then other words that do, like Napoli for Naples, then the rows that contain it.
            String needle=Gallery.normalized(search.getText());var parts=List.of(needle.split(" +"));
            var found=List.of(new ArrayList<Integer>(),new ArrayList<Integer>(),new ArrayList<Integer>(),new ArrayList<Integer>());
            for(int i=0;i<all.size();i++){
                String name=names.get(i),words=known.get(i);
                if(parts.stream().allMatch(words::contains))found.get(name.equals(needle)?0:name.startsWith(needle)?1:words.contains(" "+needle)?2:3).add(i);
            }
            model.clear();model.addAll(found.stream().flatMap(List::stream).toList());frame.repaint();
            search.getAccessibleContext().setAccessibleDescription(model.isEmpty()?Ui.t(NONE):null);
            list.setSelectedIndex(needle.isEmpty()?Math.max(0,current):0);
            if(list.getSelectedIndex()>=0)SwingUtilities.invokeLater(()->list.ensureIndexIsVisible(list.getSelectedIndex()));
        };
        Runnable take=()->{
            Integer index=list.getSelectedValue();if(index==null)return;
            sheet.close();picked.accept(index);
        };
        Tools.listen(search,filter);filter.run();
        search.addActionListener(e->take.run());
        for(var move:Map.of("DOWN",1,"UP",-1).entrySet())search.registerKeyboardAction(e->{
            int next=Math.max(0,Math.min(model.size()-1,list.getSelectedIndex()+move.getValue()));
            list.setSelectedIndex(next);list.ensureIndexIsVisible(next);
        },KeyStroke.getKeyStroke(move.getKey()),JComponent.WHEN_FOCUSED);
        list.registerKeyboardAction(e->take.run(),KeyStroke.getKeyStroke("ENTER"),JComponent.WHEN_FOCUSED);
        list.addMouseListener(new MouseAdapter(){
            @Override public void mouseClicked(MouseEvent e){
                // The other buttons open the menu of the card.
                if(!SwingUtilities.isLeftMouseButton(e))return;
                int at=list.locationToIndex(e.getPoint());
                if(at>=0&&list.getCellBounds(at,at).contains(e.getPoint())){list.setSelectedIndex(at);take.run();}
            }
        });
        list.addMouseMotionListener(new MouseAdapter(){
            @Override public void mouseMoved(MouseEvent e){
                int at=list.locationToIndex(e.getPoint());
                if(at>=0&&list.getCellBounds(at,at).contains(e.getPoint()))list.setSelectedIndex(at);
            }
        });
        SwingUtilities.invokeLater(()->(many?search:list).requestFocusInWindow());
    }
    private static final int ROW=30;
    private static final String NONE="Eşleşen öğe yok";
    /** One for all rows, a list only paints with it. */
    private static final class Line extends JLabel {
        private Choice choice;
        private boolean chosen,current;
        Line of(Choice choice,boolean chosen,boolean current){
            this.choice=choice;this.chosen=chosen;this.current=current;
            getAccessibleContext().setAccessibleName(choice.name+", "+choice.detail);return this;
        }
        @Override protected void paintComponent(Graphics original){
            var g=(Graphics2D)original.create();Cards.quality(g);int w=getWidth(),h=getHeight();
            if(chosen){g.setColor(CardLook.ACTIVE);g.fillRoundRect(0,1,w-2,h-2,18,18);}
            g.setFont(CardStyle.font(Font.PLAIN,12));g.setColor(Tools.faint);
            var small=g.getFontMetrics();String detail=CardStyle.fit(small,choice.detail,w/2-16);
            int end=w-10-small.stringWidth(detail);g.drawString(detail,end,h/2+4);
            g.setFont(CardStyle.font(current?Font.BOLD:Font.PLAIN,14));g.setColor(current?Tools.green:Tools.white);
            g.drawString(CardStyle.fit(g.getFontMetrics(),choice.name,end-20),10,h/2+5);g.dispose();
        }
        @Override public Dimension getPreferredSize(){return new Dimension(200,ROW);}
    }
}
