package orbit;

import java.awt.*;
import java.awt.event.*;
import java.nio.file.*;
import java.util.List;
import java.util.concurrent.*;
import javax.swing.*;

/** A quiet card above the notification area. It never takes the keyboard. */
class ReleaseNotice extends JWindow {
    private static final long serialVersionUID=1;
    private static final int WIDTH=344,ARC=48,INSET=CardLook.INSET;
    static final long PAUSE=24L*60*60*1000;
    interface Page{List<ReleaseNews.Entry> read() throws Exception;}

    private final transient Runnable install,later;
    private final transient Page page;
    private final JPanel news=Gallery.plain(new BorderLayout());
    private final JPanel commands=Gallery.plain(new FlowLayout(FlowLayout.RIGHT,8,0));
    private final JLabel status=label("",13,true,CardStyle.FG);
    private final JButton more;

    /** "Later" lasts a day, also when the clock was set back. */
    static boolean paused(Path home,long now){
        try{
            long left=Long.parseLong(Files.readString(home.resolve("update-later")).strip())-now;
            return left>0&&left<=PAUSE;
        }catch(Exception none){return false;}
    }
    static void pause(Path home,long now){
        try{Files.writeString(home.resolve("update-later"),Long.toString(now+PAUSE));}
        catch(Exception unwritable){/* the notice returns with the next hourly check */}
    }
    private static JLabel label(String text,int size,boolean bold,Color color){
        var label=new CardStyle.Words(text);label.setFont(CardStyle.font(bold?Font.BOLD:Font.PLAIN,size));label.setForeground(color);return label;
    }
    private static JLabel wrapped(String text,int width,Color color){
        String safe=text.replace("&","&amp;").replace("<","&lt;");
        return label("<html><div style='width:"+Math.round(width*0.75f)+"px'>"+safe+"</div></html>",12,false,color);
    }

    ReleaseNotice(String number,Runnable install,Runnable later,Page page){
        this(number,ReleaseMenu.title(false,false,true),ReleaseMenu.text("Orbit’in yeni sürümü indirilmeye hazır. Yeni özellikleri ve iyileştirmeleri keşfet.",
            "A new version of Orbit is ready to download. See what is new and improved."),install,later,page);
    }
    /** The first start of a newer version says so, and leaves by itself. */
    static ReleaseNotice updated(String number,Page page){
        var notice=new ReleaseNotice(number,ReleaseMenu.text("Orbit güncellendi","Orbit is updated"),
            ReleaseMenu.text("Kartların ve sayaçların kaldığı yerden devam ediyor.","Your cards and counters continue where they were."),null,()->{},page);
        var leave=new Timer(14_000,null);
        leave.addActionListener(e->{
            if(!notice.isDisplayable()){leave.stop();return;}
            // Somebody is reading.
            if(notice.getMousePosition(true)!=null||notice.news.isVisible())return;
            leave.stop();notice.close();
        });
        leave.start();return notice;
    }
    private ReleaseNotice(String number,String heading,String detail,Runnable install,Runnable later,Page page){
        this.install=install;this.later=later;this.page=page;
        WindowsDesktop.transparent(this);
        setAlwaysOnTop(true);setFocusableWindowState(false);
        var card=new JPanel(new BorderLayout(0,12)){
            private static final long serialVersionUID=1;
            /** It grows out of its corner once. A press finds every button at its place from the first picture on. */
            @Override public void paint(Graphics g0){
                double share=CardMotion.of(this).frame(true).arrive(0,1);
                if(share>=1){super.paint(g0);return;}
                var g=(Graphics2D)g0.create();CardMotion.of(this).appear(g,share,getWidth(),getHeight());super.paint(g);g.dispose();
            }
            @Override protected void paintComponent(Graphics g0){
                Graphics2D g=(Graphics2D)g0.create();Cards.quality(g);
                g.setColor(CardLook.GROUND);g.fillRoundRect(0,0,getWidth()-1,getHeight()-1,ARC,ARC);
                g.setColor(CardStyle.EDGE);g.drawRoundRect(0,0,getWidth()-1,getHeight()-1,ARC,ARC);
                g.dispose();
            }
        };
        card.setOpaque(false);card.setBorder(BorderFactory.createEmptyBorder(INSET,INSET,INSET,INSET));
        var head=Gallery.plain(new BorderLayout(12,0));
        var mark=new JLabel(new ImageIcon(OrbitMark.icon(42)));mark.setVerticalAlignment(SwingConstants.TOP);
        head.add(mark,BorderLayout.WEST);
        var words=Gallery.plain(new BorderLayout(0,3));
        var title=Gallery.plain(new FlowLayout(FlowLayout.LEFT,0,0));
        title.add(label(heading,15,true,CardStyle.FG));
        var build=label(number,12,false,CardStyle.SUB);build.setBorder(BorderFactory.createEmptyBorder(2,7,0,0));title.add(build);
        words.add(title,BorderLayout.NORTH);
        words.add(wrapped(detail,236,CardStyle.SUB),BorderLayout.CENTER);
        head.add(words,BorderLayout.CENTER);
        card.add(head,BorderLayout.NORTH);
        news.setVisible(false);card.add(news,BorderLayout.CENTER);
        more=Gallery.button(ReleaseMenu.text("Yenilikler","What’s new"),this::showNews);
        // The layout leaves its gap also at the edge, where the inset already is.
        commands.setBorder(BorderFactory.createEmptyBorder(0,0,0,-8));
        commands.add(Gallery.button(install==null?ReleaseMenu.text("Kapat","Close"):ReleaseMenu.text("Daha sonra","Later"),()->{close();later.run();}));
        commands.add(more);
        if(install!=null){
            var now=Gallery.button(ReleaseMenu.text("Şimdi Güncelle","Update now"),install);
            CardStyle.accent(now,CardStyle.MINT);commands.add(now);
        }
        card.add(commands,BorderLayout.SOUTH);
        setContentPane(card);
        pack();settle();
    }
    /** The screen without the taskbar. */
    Rectangle area(){return GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();}
    /** Grows upwards from the corner next to the clock. Size and place change in one step, or the window would
     * stand below the edge of the screen until the second one arrives. */
    private void settle(){
        Rectangle area=area();int height=getPreferredSize().height;
        setBounds(area.x+area.width-WIDTH-16,area.y+area.height-height-16,WIDTH,height);
        validate();repaint();
    }
    void progress(String text){
        more.setVisible(false);
        commands.removeAll();status.setText(text);
        commands.setBorder(null);commands.setLayout(new FlowLayout(FlowLayout.LEFT,0,6));commands.add(status);
        settle();
    }
    void close(){setVisible(false);dispose();}
    private void showNews(){
        more.setEnabled(false);
        CompletableFuture.supplyAsync(()->{
            try{return page.read();}catch(Exception ex){throw new CompletionException(ex);}
        }).whenCompleteAsync((entries,error)->{
            if(!isDisplayable())return;
            more.setEnabled(error!=null);more.setVisible(error!=null);
            list(error==null?entries:null);
        },EventQueue::invokeLater);
    }
    void list(List<ReleaseNews.Entry> entries){
        news.removeAll();
        var rows=new JPanel(null){
            private static final long serialVersionUID=1;
            /** One line after the other, as a wave. */
            @Override protected void paintChildren(Graphics g0){
                var motion=CardMotion.of(this).frame(true);int n=getComponentCount();
                if(motion.arrive(n-1,n)>=1){super.paintChildren(g0);return;}
                for(int i=0;i<n;i++){
                    var row=getComponent(i);var g=(Graphics2D)g0.create();motion.appear(g,motion.arrive(i,n),row.getX(),row.getY());
                    g.translate(row.getX(),row.getY());row.print(g);g.dispose();
                }
            }
        };
        rows.setOpaque(false);rows.setLayout(new BoxLayout(rows,BoxLayout.Y_AXIS));
        if(entries==null)rows.add(wrapped(ReleaseMenu.text("Yenilikler şu an alınamadı","What is new could not be loaded"),300,CardLook.CAUTION));
        else if(entries.isEmpty())rows.add(wrapped(ReleaseMenu.text("Bu sürüm hataları gideriyor ve Orbit’i hızlandırıyor.",
            "This version fixes problems and makes Orbit faster."),300,CardStyle.FG));
        else for(var entry:entries.subList(0,Math.min(8,entries.size()))){
            var row=Gallery.plain(new BorderLayout(9,0));row.setBorder(BorderFactory.createEmptyBorder(3,0,3,0));
            var dot=new JComponent(){
                private static final long serialVersionUID=1;
                @Override protected void paintComponent(Graphics g0){
                    Graphics2D g=(Graphics2D)g0.create();Cards.quality(g);g.setColor(CardLook.TRACE);g.fillOval(0,6,5,5);g.dispose();
                }
            };
            dot.setPreferredSize(new Dimension(5,12));
            row.add(dot,BorderLayout.WEST);row.add(wrapped(entry.text(),284,CardStyle.FG),BorderLayout.CENTER);
            row.setAlignmentX(LEFT_ALIGNMENT);rows.add(row);
        }
        news.add(rows);news.setVisible(true);
        // Fewer of them fit on a low or strongly enlarged screen. The heading stays in sight.
        while(rows.getComponentCount()>1&&getPreferredSize().height>area().height-32)rows.remove(rows.getComponentCount()-1);
        settle();
    }
}
