package orbit;

import java.awt.*;
import java.awt.event.*;
import java.time.*;
import java.util.*;
import java.util.function.LongSupplier;
import javax.swing.*;
import javax.swing.Timer;

/** One day of study by topic, with the pieces and colours of the weekly chart. */
final class StudyDay extends JPanel {
    static final int WIDTH=400,HEIGHT=452;
    private static final int EDGE=24,INNER=WIDTH-2*EDGE,ROWS=204;
    /** Room at the right edge for the wider letters of a scaled screen. */
    private static final int SPARE=4;
    private static final Color FACE=new Color(0x14181f),LINE=new Color(0x303744),WARNING=new Color(0xffc872);
    private final TimeHistory history;
    private final Collection<TimeModel> live;
    private final ZoneId zone;
    private final LongSupplier clock;
    private final JLabel date=text("",22,true,CardStyle.FG),weekday=text("",13,false,CardStyle.SUB);
    private final JLabel total=text("",25,true,CardStyle.FG),count=text("",13,false,CardStyle.SUB);
    private final JLabel begin=text("",12,false,CardStyle.SUB),finish=text("",12,false,CardStyle.SUB);
    private final JLabel empty=text("",16,true,CardStyle.FG),invite=text("",13,false,CardStyle.SUB);
    private final JButton today,after;
    private final Strip strip=new Strip();
    private final JPanel list=Tools.panel(null),notes=Tools.panel(new GridLayout(0,1));
    private final JScrollPane pane;
    private LocalDate day;
    private Rhythm.Day data;
    private StudyTopics.Palette colors;

    StudyDay(TimeHistory history,Collection<TimeModel> live,ZoneId zone,LongSupplier clock,Runnable close){
        super(null);this.history=history;this.live=live;this.zone=zone;this.clock=clock;
        setOpaque(false);setPreferredSize(new Dimension(WIDTH,HEIGHT));setFocusable(true);
        day=current();
        put(text("Günlük çalışma",13,true,CardStyle.SUB),"title",EDGE,17,250,28);
        var end=Tools.sign(button("",close,WIDTH-EDGE-28,17,28),"Kaldır",14);Ui.tip(end,"Kapat");end.setName("close");
        put(date,"date",EDGE,54,215,30);put(weekday,"weekday",EDGE,82,215,20);
        int width=Math.max(62,new CardStyle.Button("Bugün").getPreferredSize().width+4),x=WIDTH-EDGE-width-72;
        var before=Tools.sign(button("",()->step(-1),x,58,32),"Önceki",14);Ui.tip(before,"Önceki gün");before.setName("before");
        today=button("Bugün",()->{day=current();refresh(true);},x+36,58,width);today.setName("today");
        after=Tools.sign(button("",()->step(1),x+40+width,58,32),"Sonraki",14);Ui.tip(after,"Sonraki gün");after.setName("after");
        put(total,"total",EDGE,116,230,32);put(right(count),"count",WIDTH-EDGE-110,123,110+SPARE,22);
        put(strip,"strip",EDGE,156,INNER,16);
        put(begin,"begin",EDGE,176,120,18);put(right(finish),"finish",WIDTH-EDGE-120,176,120+SPARE,18);
        put(empty,"empty",EDGE,206,INNER,26);empty.setHorizontalAlignment(SwingConstants.CENTER);
        put(invite,"invite",EDGE,234,INNER,22);invite.setHorizontalAlignment(SwingConstants.CENTER);
        list.setLayout(new BoxLayout(list,BoxLayout.Y_AXIS));
        pane=Tools.scroll(list);pane.setHorizontalScrollBarPolicy(ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
        // The bar of the list lies beside the rows, so they keep the edge of the day.
        put(pane,"rows",EDGE,ROWS,INNER+14,HEIGHT-ROWS-20);put(notes,"notes",EDGE,HEIGHT-20,INNER,0);
        bind("ESCAPE",close);bind("LEFT",()->step(-1));bind("RIGHT",()->step(1));
        bind("UP",()->scroll(-Row.HIGH));bind("DOWN",()->scroll(Row.HIGH));
        refresh(true);
    }
    private static JLabel text(String value,int size,boolean bold,Color color){
        var label=Tools.text(value,size,color);label.setFont(CardStyle.font(bold?Font.BOLD:Font.PLAIN,size));return label;
    }
    private static JLabel right(JLabel label){
        label.setHorizontalAlignment(SwingConstants.RIGHT);label.setBorder(BorderFactory.createEmptyBorder(0,0,0,SPARE));return label;
    }
    private void put(JComponent child,String name,int x,int y,int w,int h){child.setName(name);child.setBounds(x,y,w,h);add(child);}
    private JButton button(String title,Runnable action,int x,int y,int w){
        var b=Tools.button(title,action);b.setBorder(BorderFactory.createEmptyBorder(3,4,3,4));
        if(title.length()==1)b.setFont(CardStyle.font(Font.BOLD,17));
        put(b,title,x,y,w,30);return b;
    }
    private void bind(String key,Runnable action){
        registerKeyboardAction(e->action.run(),KeyStroke.getKeyStroke(key),WHEN_IN_FOCUSED_WINDOW);
    }
    private void scroll(int by){var bar=pane.getVerticalScrollBar();bar.setValue(bar.getValue()+by);}
    private LocalDate current(){return Instant.ofEpochMilli(clock.getAsLong()).atZone(zone).toLocalDate();}
    LocalDate day(){return day;}
    void step(int days){
        var next=day.plusDays(days);
        if(next.isAfter(current()))return;
        day=next;refresh(true);
    }
    static String amount(long ms){
        long minutes=ms/60000;
        if(minutes==0)return ms>0?Ui.t("<1 dk"):minutes+Ui.t(" dk");
        return (minutes<60?"":minutes/60+Ui.t(" sa")+(minutes%60==0?"":" "))+(minutes%60==0?"":minutes%60+Ui.t(" dk"));
    }
    /** For small labels. The Turkish units are short already. */
    static String brief(long ms){
        long minutes=ms/60000;
        if(!Ui.en()||minutes==0)return amount(ms);
        return (minutes<60?"":minutes/60+"h"+(minutes%60==0?"":" "))+(minutes%60==0?"":minutes%60+"m");
    }
    private String hour(long moment){
        var local=Instant.ofEpochMilli(moment).atZone(zone);
        return Ui.clock(local)+RhythmCard.shift(local);
    }
    /** Runs once a second as well, so a running clock is counted while the list is open. */
    void refresh(boolean moved){
        long now=clock.getAsLong();
        var next=Rhythm.day(history,live,zone,day,now);var palette=history.palette(live,now);
        boolean same=!moved&&next.equals(data)&&palette.equals(colors);
        data=next;colors=palette;
        boolean latest=!day.isBefore(current());
        after.setEnabled(!latest);today.setEnabled(!latest);
        if(same)return;
        date.setText(Ui.pattern(Ui.monthFirst()?"MMMM d":"d MMMM").format(day));
        weekday.setText(Ui.pattern("EEEE · uuuu").format(day));
        var shares=StudyTopics.shares(data.pieces()).stream().sorted(Comparator.comparingLong(StudyTopics.Share::net).reversed()).toList();
        long topics=shares.stream().filter(share->share.topic()!=null).count();
        boolean none=shares.isEmpty();
        total.setText(amount(data.net()));
        count.setText(topics==0?"":topics==1?Ui.t("1 konu"):Ui.t("%d konu").formatted(topics));
        for(var part:new JComponent[]{total,count,strip,begin,finish,pane})part.setVisible(!none);
        empty.setVisible(none);empty.setText(Ui.t("Bu gün için kayıt yok"));
        invite.setVisible(none&&latest);invite.setText(Ui.t("Ders odağını başlatınca burada görünür."));
        if(!none){begin.setText(hour(data.pieces().get(0).from()));finish.setText(hour(data.pieces().get(data.pieces().size()-1).to()));}
        strip.describe();
        int offset=moved?0:pane.getVerticalScrollBar().getValue();
        list.removeAll();
        for(var share:shares)list.add(new Row(share,colors.slot(share.topic()),data.net()));
        list.add(Box.createVerticalGlue());
        warnings();
        pane.validate();pane.getVerticalScrollBar().setValue(offset);
        revalidate();repaint();
    }
    private void warnings(){
        notes.removeAll();
        if(history.unreadable()||history.lost())notes.add(text("Bazı kayıtlar okunamadı.",12,false,WARNING));
        if(history.pending())notes.add(text("Kaydedilemeyen süre var. Günlüğü yeniden açarak dene.",12,false,WARNING));
        int high=notes.getComponentCount()*20;
        notes.setBounds(EDGE,HEIGHT-18-high,INNER,high);
        pane.setSize(pane.getWidth(),HEIGHT-ROWS-20-(high==0?0:high+6));
    }
    @Override protected void paintComponent(Graphics original){
        var g=(Graphics2D)original.create();Cards.quality(g);
        g.setColor(FACE);g.fillRoundRect(0,0,getWidth()-1,getHeight()-1,48,48);
        g.setColor(new Color(255,255,255,33));g.drawRoundRect(0,0,getWidth()-1,getHeight()-1,48,48);
        g.dispose();
    }
    /** The day from left to right. Breaks take no room, as in the weekly chart. */
    private final class Strip extends JPanel {
        Strip(){setOpaque(false);setToolTipText("");}
        private String words(StudyTopics.Piece piece){
            return hour(piece.from())+" – "+hour(piece.to())+" · "+StudyTopics.title(piece.topic())+" · "+amount(piece.net());
        }
        void describe(){getAccessibleContext().setAccessibleName(String.join(", ",data.pieces().stream().map(this::words).toList()));}
        // Starts with an hour, so a name is never read as markup.
        @Override public String getToolTipText(MouseEvent e){
            double at=(double)e.getX()/getWidth()*data.net();
            for(var piece:data.pieces())if((at-=piece.net())<0)return words(piece);
            return null;
        }
        @Override protected void paintComponent(Graphics original){
            var g=(Graphics2D)original.create();Cards.quality(g);
            TopicInk.strip(g,data.pieces(),colors,0,0,getWidth(),getHeight());g.dispose();
        }
    }
    private static final class Row extends JPanel {
        static final int HIGH=44;
        private final int slot;
        private final double part;
        Row(StudyTopics.Share share,int slot,long whole){
            this.slot=slot;part=(double)share.net()/whole;
            setOpaque(false);setLayout(new BorderLayout(12,0));setBorder(BorderFactory.createEmptyBorder(0,0,12,0));
            var size=new Dimension(INNER+SPARE,HIGH);setPreferredSize(size);setMaximumSize(size);setAlignmentX(LEFT_ALIGNMENT);
            var amount=right(text("",14,true,CardStyle.FG));amount.setText(amount(share.net()));
            var name=text("",14,true,share.topic()==null?CardStyle.SUB:CardStyle.FG);
            String title=StudyTopics.title(share.topic());
            name.setIcon(new TopicInk.Dot(slot,10));name.setIconTextGap(9);
            name.setText(CardStyle.fit(name.getFontMetrics(name.getFont()),title,INNER-amount.getPreferredSize().width-12-19-4));
            if(!name.getText().equals(title))setToolTipText(Ui.t("Konu: ")+title);
            getAccessibleContext().setAccessibleName(title+", "+amount.getText());
            add(name);add(amount,BorderLayout.EAST);
        }
        @Override protected void paintComponent(Graphics original){
            var g=(Graphics2D)original.create();Cards.quality(g);int y=getHeight()-13;
            g.setColor(LINE);g.fillRoundRect(0,y,INNER,4,4,4);
            g.setColor(TopicInk.color(slot));
            g.fill(new java.awt.geom.RoundRectangle2D.Double(0,y,Math.max(4,INNER*part),4,4,4));
            g.dispose();
        }
    }

    /** Opens above the card and stays there until it is closed. */
    static void open(JComponent card,TimeHistory history,Collection<TimeModel> live){
        var dialog=new JDialog(SwingUtilities.getWindowAncestor(card),Ui.t("Günlük çalışma"),Dialog.ModalityType.APPLICATION_MODAL);
        var view=new StudyDay(history,live,ZoneId.systemDefault(),System::currentTimeMillis,dialog::dispose);
        dialog.setUndecorated(true);dialog.setContentPane(view);WindowsDesktop.transparent(dialog);
        dialog.setIconImage(Cards.icon(48));dialog.pack();dialog.setLocationRelativeTo(card);
        var config=card.getGraphicsConfiguration();
        if(config!=null){
            var area=config.getBounds();var edge=Toolkit.getDefaultToolkit().getScreenInsets(config);
            dialog.setLocation(Math.max(area.x+edge.left,Math.min(area.x+area.width-edge.right-WIDTH,dialog.getX())),
                Math.max(area.y+edge.top,Math.min(area.y+area.height-edge.bottom-HEIGHT,dialog.getY())));
        }
        var grip=new MouseAdapter(){
            private Point from;
            @Override public void mousePressed(MouseEvent e){from=e.getPoint();}
            @Override public void mouseDragged(MouseEvent e){
                if(from!=null)dialog.setLocation(e.getXOnScreen()-from.x,e.getYOnScreen()-from.y);
            }
        };
        view.addMouseListener(grip);view.addMouseMotionListener(grip);
        var pulse=new Timer(1000,e->{if(TimeCards.locked())dialog.dispose();else view.refresh(false);});
        dialog.addWindowListener(new WindowAdapter(){@Override public void windowOpened(WindowEvent e){view.requestFocusInWindow();}});
        pulse.start();
        try{dialog.setVisible(true);}finally{pulse.stop();dialog.dispose();}
    }
}
