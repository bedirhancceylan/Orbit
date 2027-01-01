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
        Thread t=new Thread(r,Ui.t("Orbit · Yakınlar"));t.setDaemon(true);return t;
    });
    private Peers peers;
    private Peers.View snapshot;
    private JDialog dialog;
    private JScrollPane content;
    private final JTextField alias=field(Ui.t("Arkadaşının bu cihazdaki adı"));
    private final JTextField ticket=field(Ui.t("Davet kodu"));
    private JLabel countdown;
    private UUID confirm,consent;
    private boolean details,joining,closing;
    private final Guard guard=new Guard();
    static final class Guard {
        private boolean locked,sleeping,returned;
        private long lastReturn;
        boolean protectedSession(){return locked||sleeping;}
        boolean change(boolean sleepEvent,boolean hidden,long stamp){
            boolean prior=protectedSession();
            if(sleepEvent)sleeping=hidden;else locked=hidden;
            if(protectedSession()||hidden)return false;
            if(!prior&&(!sleepEvent||returned&&stamp-lastReturn<=TimeUnit.SECONDS.toNanos(5)))return false;
            returned=true;lastReturn=stamp;return true;
        }
    }
    private final javax.swing.Timer pulse;
    private final Color mint=new Color(0xa2ead5);
    private int sampled=-1;
    private long sampledUntil;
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
                if(next.end()!=0||!next.friends().isEmpty()||next.unsaved())pulse.start();else pulse.stop();
            })));
        installEvents();
        changed();
    }
    private void privacyChanged(boolean sleepEvent,boolean hidden){
        if(!EventQueue.isDispatchThread()){EventQueue.invokeLater(()->privacyChanged(sleepEvent,hidden));return;}
        long mark=System.nanoTime();
        boolean wake=guard.change(sleepEvent,hidden,mark);
        boolean protect=guard.protectedSession();
        if(!closing)loop.execute(()->peers.protection(protect,wake,mark));
        sampled=-1;
        TimeCards.privacy(protect);
        MediaCard.privacy(protect);
        MetricHub.shared.privacy(protect);
        HeatHub.shared.privacy(protect);
        changed();
    }
    private void installEvents(){
        if(!Desktop.isDesktopSupported())return;
        Desktop d=Desktop.getDesktop();
        if(d.isSupported(Desktop.Action.APP_EVENT_USER_SESSION))d.addAppEventListener(new UserSessionListener(){
            public void userSessionDeactivated(UserSessionEvent e){privacyChanged(false,true);}
            public void userSessionActivated(UserSessionEvent e){privacyChanged(false,false);}
        });
        if(d.isSupported(Desktop.Action.APP_EVENT_SYSTEM_SLEEP))d.addAppEventListener(new SystemSleepListener(){
            public void systemAboutToSleep(SystemSleepEvent e){privacyChanged(true,true);}
            public void systemAwoke(SystemSleepEvent e){privacyChanged(true,false);}
        });
    }
    // Deadlines remain local. An event queued on the relay executor must not
    // revive a timer that finished after the EDT sampled the board.
    record Activity(int state,long until){}
    static int sample(Board board,long now){return activity(board,now).state();}
    static Activity activity(Board board,long now){
        if(TimeCards.locked())return new Activity(CLEAR,0);
        long work=0,pause=0;
        for(Board.Item entry:board.items){
            String kind=Ink.base(entry.kind);
            if(kind.equals("tasks")&&TaskFocus.advertised(entry.content,now)){
                work=Math.max(work,Long.parseLong(entry.content.getProperty(TaskFocus.KEY+"until")));
            }
            if(!Cards.time.contains(kind)||!"running".equals(entry.content.getProperty("time.state")))continue;
            long start;
            try{start=Long.parseLong(entry.content.getProperty("time.start",""));}
            catch(NumberFormatException invalid){continue;}
            if(start<=0||start>now)continue;
            TimeModel clock=new TimeModel(kind,entry.content,null);
            if(clock.watch)return new Activity(WORK,Long.MAX_VALUE);
            long end=clock.deadline();
            if(end<=now)continue;
            if(!clock.focus||clock.studying())work=Math.max(work,end);
            else pause=Math.max(pause,end);
        }
        if(work>now)return new Activity(WORK,work);
        return pause>now?new Activity(BREAK,pause):new Activity(CLEAR,0);
    }
    void changed(){refresh(false);}
    private void refresh(boolean tick){
        if(closing)return;
        if(tick&&snapshot!=null&&snapshot.end()==0&&snapshot.friends().isEmpty()&&!snapshot.unsaved()&&sampled==CLEAR)return;
        long now=System.currentTimeMillis();
        var latest=guard.protectedSession()?new Activity(CLEAR,0):activity(board,now);
        if(latest.state()==sampled&&latest.until()==sampledUntil&&!tick)return;
        sampled=latest.state();sampledUntil=latest.until();
        loop.execute(()->peers.refresh(latest.state(),now,latest.until()));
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
            dialog=new JDialog((java.awt.Frame)null,Ui.t("Orbit  ·  Yakınlar"),false);
            Ui.on(dialog.getRootPane(),()->{
                if(dialog!=null&&!closing){
                    dialog.setTitle(Ui.t("Orbit  ·  Yakınlar"));
                    alias.getAccessibleContext().setAccessibleName(Ui.t("Arkadaşının bu cihazdaki adı"));
                    ticket.getAccessibleContext().setAccessibleName(Ui.t("Davet kodu"));
                    alias.setToolTipText(Ui.t("Arkadaşının bu cihazdaki adı"));ticket.setToolTipText(Ui.t("Davet kodu"));
                    draw();
                }
            });
            dialog.setIconImage(Cards.icon(48));dialog.setResizable(false);
            dialog.setDefaultCloseOperation(WindowConstants.DISPOSE_ON_CLOSE);
            dialog.addWindowListener(new WindowAdapter(){
                public void windowClosed(WindowEvent e){
                    ticket.setText("");alias.setText("");joining=false;confirm=null;consent=null;dialog=null;content=null;
                }
            });
            dialog.getRootPane().registerKeyboardAction(e->dialog.dispose(),
                KeyStroke.getKeyStroke(KeyEvent.VK_ESCAPE,0),JComponent.WHEN_IN_FOCUSED_WINDOW);
            draw();dialog.setLocationRelativeTo(null);keepVisible();
        }
        dialog.setVisible(true);dialog.toFront();
    }
    private static JTextField field(String label){
        JTextField text=new CardStyle.Field("");text.setColumns(19);
        text.getAccessibleContext().setAccessibleName(label);
        text.setToolTipText(label);text.setForeground(Color.WHITE);
        text.setCaretColor(Color.WHITE);text.setBackground(new Color(0x2c3038));
        text.setBorder(new EmptyBorder(9,11,9,11));text.setFont(CardStyle.font(Font.PLAIN,14));
        return text;
    }
    private static JLabel text(String s,int size,Color c){
        JLabel l=new CardStyle.Words();l.putClientProperty("html.disable",Boolean.TRUE);
        l.setText(s);l.setForeground(c);l.setFont(CardStyle.font(size>14?Font.BOLD:Font.PLAIN,size));return l;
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
        countdown.setText(String.format(Locale.ROOT,Ui.t("Davet  ·  %d:%02d"),seconds/60,seconds%60));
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
    static String localStatus(Peers.Person person,boolean online){
        if(person.sendFailed())return Ui.t("Gönderilemedi");
        if(!person.sharing())return "";
        if(!online)return Ui.t("Çevrimdışı");
        return person.outgoing()==CLEAR?"":NearbyCard.state(person.outgoing());
    }
    static String lastSent(long at){
        if(at<=0)return "";
        return Ui.t("Son gönderim ")+Ui.clock(java.time.Instant.ofEpochMilli(at).atZone(java.time.ZoneId.systemDefault()));
    }
    private static void append(JPanel body,JComponent child){
        child.setAlignmentX(Component.LEFT_ALIGNMENT);
        child.setMaximumSize(new Dimension(Integer.MAX_VALUE,child.getPreferredSize().height));
        if(body.getComponentCount()>0)body.add(Box.createVerticalStrut(10));
        body.add(child);
    }
    private void draw(){
        if(dialog==null)return;
        int previous=content==null?0:content.getVerticalScrollBar().getValue();
        Component focus=KeyboardFocusManager.getCurrentKeyboardFocusManager().getFocusOwner();
        Object previousAction=focus instanceof JComponent c?c.getClientProperty("peer.action"):null;
        JComponent nextFocus=null;
        JPanel body=Gallery.plain(null);body.setLayout(new BoxLayout(body,BoxLayout.Y_AXIS));
        JPanel box=new JPanel(new BorderLayout(0,14));box.setBackground(Cards.bg);
        box.setBorder(new EmptyBorder(20,20,20,20));
        countdown=null;
        var v=snapshot;
        boolean linked=v!=null&&(!v.friends().isEmpty()||v.end()>0);
        var header=Gallery.plain(new BorderLayout());
        header.add(text(Ui.t(" Yakınlar"),24,Color.WHITE));
        if(linked)header.add(text(v.online()?Ui.t("●  Bağlı"):Ui.t("Bağlanıyor…"),13,v.online()?mint:Cards.muted),BorderLayout.EAST);
        box.add(header,BorderLayout.NORTH);
        if(v!=null){
            if(!v.friends().isEmpty()){
                JPanel permissions=Gallery.plain(new BorderLayout(14,0));
                permissions.add(text(NearbyCard.permission(v.friends()),15,Color.WHITE));
                if(v.allowed()>0)permissions.add(Gallery.button("Herkesle durdur",()->{
                    consent=null;loop.execute(peers::stopSharing);
                }),BorderLayout.EAST);
                append(body,permissions);
            }
            for(var person:v.friends()){
                var strip=Gallery.plain(new BorderLayout(14,2));
                JLabel name=text(person.name(),15,Color.WHITE);
                name.setToolTipText(Ui.t("Yerel ad · ")+person.name());name.setPreferredSize(new Dimension(152,21));
                var identity=Gallery.plain(new GridLayout(0,1));identity.add(name);
                identity.add(text(NearbyCard.state(person.state()),13,person.state()==CLEAR?Cards.muted:mint));
                strip.add(identity,BorderLayout.WEST);
                Runnable remove=()->{confirm=null;loop.execute(()->peers.remove(person.id()));};
                if(person.id().equals(confirm))strip.add(row(Gallery.button("Vazgeç",()->{confirm=null;draw();}),
                    Gallery.button("Yakınlarımdan kaldır",remove)),BorderLayout.EAST);
                else{
                    var preference=Gallery.plain(new GridLayout(0,1,0,1));
                    preference.add(text(person.sharing()?Ui.t("Paylaşım açık"):Ui.t("Kapalı"),13,person.sharing()?mint:Cards.muted));
                    String status=localStatus(person,v.online());
                    if(!status.isEmpty())preference.add(text(status,13,person.sendFailed()?new Color(0xffb996):Cards.muted));
                    if(details&&person.acknowledged()>0)preference.add(text(lastSent(person.acknowledged()),12,Cards.muted));
                    strip.add(preference);
                    var share=Gallery.button(person.sharing()?Ui.t("Paylaşımı durdur"):Ui.t("Durumumu paylaş"),()->{
                        if(!person.approved()){confirm=null;consent=person.id();draw();}
                        else loop.execute(()->peers.sharing(person.id(),!person.sharing()));
                    });
                    var forget=Gallery.button("Kaldır",()->{confirm=person.id();consent=null;draw();});
                    share.putClientProperty("peer.action",person.id()+".share");
                    forget.putClientProperty("peer.action",person.id()+".remove");
                    for(var action:new JButton[]{share,forget}){
                        if(action.getClientProperty("peer.action").equals(previousAction))nextFocus=action;
                    }
                    strip.add(row(share,forget),BorderLayout.EAST);
                }
                append(body,strip);
                if(person.id().equals(consent)&&!person.approved()){
                    append(body,text(Ui.t("Çalışan herhangi bir sayaç, kronometre veya odak turu durumunu paylaşır."),13,Color.WHITE));
                    append(body,text(Ui.t("Konu ve süre gitmez."),13,Color.WHITE));
                    append(body,row(action(Ui.t("Paylaşımı aç"),()->{
                        consent=null;loop.execute(()->peers.sharing(person.id(),true));
                    }),Gallery.button("Vazgeç",()->{consent=null;draw();})));
                }
            }
            if(v.reconnected()){
                var note=Gallery.plain(new GridLayout(2,1,0,3));
                note.add(text(Ui.t("Bağlantı geri geldi."),13,mint));
                note.add(text(Ui.t("Yeni durumun görünmesi birkaç dakika sürebilir."),13,Cards.muted));
                append(body,note);
            }
            if(!v.notice().isBlank()){
                var lines=Gallery.plain(new GridLayout(0,1,0,3));
                for(String line:Ui.t(v.notice()).split("\n"))lines.add(text(line,13,new Color(0xf7d295)));
                append(body,row(lines));
            }
            if(v.remaining()<=20)append(body,row(text(Ui.t("Kalan durum güncellemesi  ·  ")+v.remaining(),13,Cards.muted)));
            if(v.end()>0){
                countdown=text("",13,Cards.muted);showTime();
                if(!v.invitation().isEmpty())append(body,row(action(Ui.t("Kodu kopyala"),()->{
                    try{
                        Toolkit.getDefaultToolkit().getSystemClipboard().setContents(new StringSelection(v.invitation()),null);
                        if(KeyboardFocusManager.getCurrentKeyboardFocusManager().getFocusOwner() instanceof JButton button)button.setText(Ui.t("Kopyalandı"));
                    }catch(RuntimeException ex){countdown.setText(Ui.t("Kopyalanamadı"));}
                }),countdown,Gallery.button("Vazgeç",()->loop.execute(peers::cancel))));
                else{
                    append(body,row(text(v.code(),24,mint),countdown));
                    append(body,row(text(Ui.t("Kodu arkadaşınla başka bir kanaldan karşılaştır."),13,Cards.muted)));
                    if(v.issuer()){
                        append(body,row(text(Ui.t("Yerel ad"),13,Cards.muted),alias));
                        append(body,row(action(Ui.t("Kabul et"),()->{String n=alias.getText();loop.execute(()->peers.accept(n));}),
                            Gallery.button("Reddet",()->loop.execute(peers::cancel))));
                    }else append(body,row(text(Ui.t("Onay bekleniyor"),14,Color.WHITE),Gallery.button("Vazgeç",()->loop.execute(peers::cancel))));
                }
            }else if(v.friends().size()<3&&!v.unavailable()){
                if(joining){
                    append(body,row(text(Ui.t("Davet kodu"),13,Color.WHITE),ticket));
                    append(body,row(text(Ui.t("Yerel ad      "),13,Color.WHITE),alias));
                    append(body,row(action(Ui.t("İstek gönder"),()->{
                        String t=ticket.getText().strip(),n=alias.getText();
                        if(t.isBlank()){ticket.requestFocusInWindow();return;}
                        loop.execute(()->peers.begin(t,n));
                    }),Gallery.button("Vazgeç",()->{joining=false;ticket.setText("");alias.setText("");draw();})));
                }else{
                    if(v.friends().isEmpty())append(body,row(text(Ui.t("Sayaç çalışırken durumunu kimlerin görebileceğini seç."),14,Color.WHITE)));
                    append(body,row(action(Ui.t("Kodumu paylaş"),()->loop.execute(()->peers.begin("",""))),
                        Gallery.button("Daveti al",()->{joining=true;draw();ticket.requestFocusInWindow();})));
                }
            }
        }
        JPanel info=Gallery.plain(new GridLayout(0,1,0,4));
        info.add(row(Gallery.button(details?Ui.t("Ayrıntıları gizle"):Ui.t("Neler paylaşılır?"),()->{details=!details;draw();}),
            text(linked?Ui.t("Adlar yalnızca bu cihazda."):Ui.t("Davetler şifreli. Paylaşım başta kapalı."),12,Cards.muted)));
        if(details){
            info.add(text(Ui.t("  Arkadaşın yalnızca çalışma veya mola durumunu görür."),13,Cards.muted));
            info.add(text(Ui.t("  Şifreli iletileri taşıyan ntfy.sh IP ve ileti zamanlarını görebilir."),13,Cards.muted));
            info.add(text(Ui.t("  Durum 5 dakika geçerlidir. Ücretsiz aktarımın kotası vardır."),13,Cards.muted));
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
        else if(nextFocus!=null&&nextFocus.isShowing())nextFocus.requestFocusInWindow();
        dialog.repaint();
    }
}
