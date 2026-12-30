package orbit;

import java.awt.*;
import java.awt.datatransfer.StringSelection;
import java.awt.desktop.*;
import java.awt.event.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import javax.swing.*;
import javax.swing.border.EmptyBorder;
import static orbit.PeerWire.*;

/** The tray and the gallery open the same independent, non-modal view. */
final class Nearby {
    private final Board board;
    private final ScheduledExecutorService loop=Executors.newSingleThreadScheduledExecutor(r->{
        Thread t=new Thread(r,"Orbit · Yakınlar");t.setDaemon(true);return t;
    });
    private Peers peers;
    private Peers.View snapshot;
    private JDialog dialog;
    private JScrollPane content;
    private final JTextField alias=field("Arkadaşının bu cihazdaki adı");
    private final JTextField ticket=field("Davet kodu");
    private JLabel countdown;
    private UUID confirm;
    private boolean details,joining,blocked,asleep,closing;
    private final javax.swing.Timer pulse;
    private final Color mint=new Color(0xa2ead5);
    private int sampled=-1;
    Peers.View view(){return snapshot;}
    Nearby(Board board,Path home){
        this.board=board;NearbyCard.bind(this);
        pulse=new javax.swing.Timer(1000,e->{refresh(true);showTime();});
        loop.execute(()->peers=new Peers(new PeerStore(home),new PeerRelay(loop),System::currentTimeMillis,
            next->EventQueue.invokeLater(()->{
                if(snapshot!=null && next.end()==0 && snapshot.end()!=0){
                    alias.setText("");ticket.setText("");joining=false;
                }
                if(closing)return;
                snapshot=next;NearbyCard.bind(this);draw();
                if(next.end()!=0||!next.friends().isEmpty())pulse.start();else pulse.stop();
            })));
        installEvents();
        changed();
    }
    private void privacyChanged(){
        boolean protect=blocked||asleep;
        sampled=-1;
        TimeCards.privacy(protect);
        MediaCard.privacy(protect);
        MetricHub.shared.privacy(blocked||asleep);
        changed();
    }
    private void installEvents(){
        if(!Desktop.isDesktopSupported())return;
        Desktop d=Desktop.getDesktop();
        if(d.isSupported(Desktop.Action.APP_EVENT_USER_SESSION))d.addAppEventListener(new UserSessionListener(){
            public void userSessionDeactivated(UserSessionEvent e){blocked=true;privacyChanged();}
            public void userSessionActivated(UserSessionEvent e){blocked=false;privacyChanged();}
        });
        if(d.isSupported(Desktop.Action.APP_EVENT_SYSTEM_SLEEP))d.addAppEventListener(new SystemSleepListener(){
            public void systemAboutToSleep(SystemSleepEvent e){asleep=true;privacyChanged();}
            public void systemAwoke(SystemSleepEvent e){asleep=false;privacyChanged();}
        });
    }
    static int sample(Board board,long now){
        int result=CLEAR;
        for(Board.Item entry:board.items){
            String kind=Ink.base(entry.kind);
            if(kind.equals("tasks")&&TaskFocus.advertised(entry.content,now))return WORK;
            if(!Cards.time.contains(kind)||!"running".equals(entry.content.getProperty("time.state")))continue;
            TimeModel clock=new TimeModel(kind,entry.content,null);
            if(!clock.watch&&clock.deadline()<=now)continue;
            if(!clock.focus||clock.studying())return WORK;
            result=BREAK;
        }
        return result;
    }
    void changed(){refresh(false);}
    private void refresh(boolean tick){
        if(closing)return;
        if(tick&&snapshot!=null&&snapshot.end()==0&&snapshot.friends().isEmpty()&&sampled==CLEAR)return;
        int state=blocked||asleep?CLEAR:sample(board,System.currentTimeMillis());
        if(state==sampled&&!tick)return;
        sampled=state;
        loop.execute(()->peers.refresh(state));
    }
    void stop(){
        closing=true;pulse.stop();NearbyCard.bind(null);
        if(dialog!=null)dialog.dispose();
        try{
            loop.submit(()->peers.stop()).get(900,TimeUnit.MILLISECONDS).get(1200,TimeUnit.MILLISECONDS);
        }catch(Exception ignored){/* Offline states expire from their original timestamps. */}
        loop.shutdownNow();
    }
    void open(){
        if(closing)return;
        if(dialog==null){
            dialog=new JDialog((java.awt.Frame)null,"Orbit  ·  Yakınlar",false);
            dialog.setIconImage(Cards.icon(48));dialog.setResizable(false);
            dialog.setDefaultCloseOperation(WindowConstants.DISPOSE_ON_CLOSE);
            dialog.addWindowListener(new WindowAdapter(){
                public void windowClosed(WindowEvent e){
                    ticket.setText("");alias.setText("");joining=false;confirm=null;dialog=null;content=null;
                }
            });
            dialog.getRootPane().registerKeyboardAction(e->dialog.dispose(),
                KeyStroke.getKeyStroke(KeyEvent.VK_ESCAPE,0),JComponent.WHEN_IN_FOCUSED_WINDOW);
            draw();dialog.setLocationRelativeTo(null);keepVisible();
        }
        dialog.setVisible(true);dialog.toFront();
    }
    private static JTextField field(String label){
        JTextField text=new JTextField(19);
        text.getAccessibleContext().setAccessibleName(label);
        text.setToolTipText(label);text.setForeground(Color.WHITE);
        text.setCaretColor(Color.WHITE);text.setBackground(new Color(0x2c3038));
        text.setBorder(new EmptyBorder(9,11,9,11));text.setFont(new Font("Dialog",Font.PLAIN,14));
        return text;
    }
    private static JLabel text(String s,int size,Color c){
        JLabel l=new JLabel();l.putClientProperty("html.disable",Boolean.TRUE);
        l.setText(s);l.setForeground(c);l.setFont(new Font("Dialog",size>14?Font.BOLD:Font.PLAIN,size));return l;
    }
    private static JPanel row(Component... components){
        var r=Gallery.plain(new FlowLayout(FlowLayout.LEADING,5,1));
        for(Component c:components)r.add(c);
        return r;
    }
    private JButton action(String label,Runnable r){
        JButton b=Gallery.button(label,r);b.setBackground(mint);b.setForeground(new Color(0x11161a));return b;
    }
    private void showTime(){
        if(countdown==null || snapshot==null)return;
        long seconds=Math.max(0,(snapshot.end()-System.currentTimeMillis()+999)/1000);
        countdown.setText(String.format(Locale.ROOT,"Davet  ·  %d:%02d",seconds/60,seconds%60));
    }
    private void browse(String page){
        loop.execute(()->{
            try{Desktop.getDesktop().browse(java.net.URI.create("https://docs.ntfy.sh/"+page+"/"));}
            catch(Exception e){EventQueue.invokeLater(()->{
                if(dialog!=null)JOptionPane.showMessageDialog(dialog,"https://docs.ntfy.sh/"+page+"/");
            });}
        });
    }
    static Dimension fit(Dimension preferred,Rectangle area,int scrollWidth){
        int height=Math.min(preferred.height,area.height);
        int width=Math.max(474,preferred.width+(height<preferred.height?scrollWidth:0));
        return new Dimension(Math.min(area.width,width),height);
    }
    private Rectangle area(){
        return WindowsDesktop.screen(WindowsDesktop.center(dialog.getGraphicsConfiguration().getBounds()));
    }
    private void keepVisible(){
        Rectangle r=area();
        int x=Math.max(r.x,Math.min(r.x+r.width-dialog.getWidth(),dialog.getX()));
        int y=Math.max(r.y,Math.min(r.y+r.height-dialog.getHeight(),dialog.getY()));
        dialog.setLocation(x,y);
    }
    static JScrollPane scroll(JPanel body,JPanel info){
        JPanel stack=Gallery.plain(new BorderLayout(0,14));
        stack.add(body);stack.add(info,BorderLayout.SOUTH);
        var pane=new JScrollPane(stack,ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED,ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
        pane.setOpaque(false);pane.setBorder(null);pane.getViewport().setOpaque(false);
        pane.getVerticalScrollBar().setUnitIncrement(24);
        return pane;
    }
    private void draw(){
        if(dialog==null)return;
        int previous=content==null?0:content.getVerticalScrollBar().getValue();
        Component focus=KeyboardFocusManager.getCurrentKeyboardFocusManager().getFocusOwner();
        JPanel body=Gallery.plain(new GridLayout(0,1,0,8));
        JPanel box=new JPanel(new BorderLayout(0,14));box.setBackground(Cards.bg);
        box.setBorder(new EmptyBorder(20,20,20,20));
        countdown=null;
        var v=snapshot;
        boolean linked=v!=null&&(!v.friends().isEmpty()||v.end()>0);
        var header=Gallery.plain(new BorderLayout());
        header.add(text(" Yakınlar",24,Color.WHITE));
        if(linked)header.add(text(v.online()?"●  Bağlı":"Bağlanıyor…",13,v.online()?mint:Cards.muted),BorderLayout.EAST);
        box.add(header,BorderLayout.NORTH);
        if(v!=null){
            for(var person:v.friends()){
                var strip=Gallery.plain(new BorderLayout(0,2));
                String status=switch(person.state()){case WORK->"Çalışıyor";case BREAK->"Molada";default->"Durum bilinmiyor";};
                JLabel name=text(person.name(),15,Color.WHITE);
                name.setToolTipText("Yerel ad · "+person.name());name.setPreferredSize(new Dimension(148,21));
                var identity=Gallery.plain(new GridLayout(2,1));identity.add(name);
                identity.add(text(status,12,person.state()==CLEAR?Cards.muted:mint));strip.add(identity);
                Runnable remove=()->{confirm=null;loop.execute(()->peers.remove(person.id()));};
                if(person.id().equals(confirm))strip.add(row(Gallery.button("Vazgeç",()->{confirm=null;draw();}),
                    Gallery.button("Yakınlarımdan kaldır",remove)),BorderLayout.EAST);
                else{
                    var share=Gallery.button(person.sharing()?"Paylaşımı kapat":"Durumumu paylaş",
                        ()->loop.execute(()->peers.sharing(person.id(),!person.sharing())));
                    if(person.sharing())share.setForeground(mint);
                    strip.add(row(share,Gallery.button("Kaldır",()->{confirm=person.id();draw();})),BorderLayout.EAST);
                }
                body.add(strip);
            }
            if(!v.notice().isBlank())body.add(row(text(v.notice(),13,new Color(0xf7d295))));
            if(v.remaining()<=20)body.add(row(text("Kalan durum güncellemesi  ·  "+v.remaining(),13,Cards.muted)));
            if(v.end()>0){
                countdown=text("",13,Cards.muted);showTime();
                if(!v.invitation().isEmpty())body.add(row(action("Kodu kopyala",()->{
                    try{
                        Toolkit.getDefaultToolkit().getSystemClipboard().setContents(new StringSelection(v.invitation()),null);
                        if(KeyboardFocusManager.getCurrentKeyboardFocusManager().getFocusOwner() instanceof JButton button)button.setText("Kopyalandı");
                    }catch(RuntimeException ex){countdown.setText("Kopyalanamadı");}
                }),countdown,Gallery.button("İptal",()->loop.execute(peers::cancel))));
                else{
                    body.add(row(text(v.code(),24,mint),countdown));
                    body.add(row(text("Kodu arkadaşınla başka bir kanaldan karşılaştır.",13,Cards.muted)));
                    if(v.issuer()){
                        body.add(row(text("Yerel ad",13,Cards.muted),alias));
                        body.add(row(action("Kabul et",()->{String n=alias.getText();loop.execute(()->peers.accept(n));}),
                            Gallery.button("Reddet",()->loop.execute(peers::cancel))));
                    }else body.add(row(text("Onay bekleniyor",14,Color.WHITE),Gallery.button("Vazgeç",()->loop.execute(peers::cancel))));
                }
            }else if(v.friends().size()<3&&!v.unavailable()){
                if(joining){
                    body.add(row(text("Davet kodu",13,Color.WHITE),ticket));
                    body.add(row(text("Yerel ad      ",13,Color.WHITE),alias));
                    body.add(row(action("İstek gönder",()->{
                        String t=ticket.getText().strip(),n=alias.getText();
                        if(t.isBlank()){ticket.requestFocusInWindow();return;}
                        loop.execute(()->peers.begin(t,n));
                    }),Gallery.button("Vazgeç",()->{joining=false;ticket.setText("");alias.setText("");draw();})));
                }else{
                    if(v.friends().isEmpty())body.add(row(text("Sayaç çalışırken durumunu kimlerin görebileceğini seç.",14,Color.WHITE)));
                    body.add(row(action("Kodumu paylaş",()->loop.execute(()->peers.begin("",""))),
                        Gallery.button("Daveti al",()->{joining=true;draw();ticket.requestFocusInWindow();})));
                }
            }
        }
        JPanel info=Gallery.plain(new GridLayout(0,1,0,4));
        info.add(row(Gallery.button(details?"Ayrıntıları gizle":"Neler paylaşılır?",()->{details=!details;draw();}),
            text(linked?"Adlar yalnızca bu cihazda.":"Davetler şifreli. Paylaşım başta kapalı.",12,Cards.muted)));
        if(details){
            info.add(text("  Arkadaşın yalnızca çalışma veya mola durumunu görür.",13,Cards.muted));
            info.add(text("  Şifreli iletileri taşıyan ntfy.sh IP ve ileti zamanlarını görebilir.",13,Cards.muted));
            info.add(text("  Durum 5 dakika geçerlidir. Ücretsiz aktarımın kotası vardır.",13,Cards.muted));
            info.add(row(Gallery.button("Koşullar",()->browse("terms")),Gallery.button("Gizlilik",()->browse("privacy"))));
        }
        content=scroll(body,info);box.add(content,BorderLayout.CENTER);
        Rectangle bounds=area();
        dialog.setContentPane(box);
        if(!dialog.isDisplayable())dialog.pack();
        dialog.setSize(fit(dialog.getPreferredSize(),bounds,content.getVerticalScrollBar().getPreferredSize().width));
        if(dialog.isShowing())keepVisible();
        dialog.validate();
        content.getVerticalScrollBar().setValue(previous);
        if((focus==alias||focus==ticket)&&focus.isShowing())focus.requestFocusInWindow();
        dialog.repaint();
    }
}
