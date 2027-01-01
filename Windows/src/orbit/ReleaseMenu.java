package orbit;

import java.awt.*;
import java.io.*;
import java.nio.file.*;
import java.util.concurrent.*;
import javax.swing.*;

/** All menu state and the last save/approval barrier live on the Swing EDT. */
final class ReleaseMenu {
    private final Orbit app;
    private final UpdateLayout layout;
    private final JMenuItem setting=new JMenuItem();
    private final JButton badge=Gallery.button("",this::choose);
    private MenuItem tray;
    private Timer periodic;
    private boolean checking,installing,stopped;
    private Offer offer;
    private ReleaseNotice notice,greeting;
    private ActiveCount count;
    private JCheckBoxMenuItem take;
    record Offer(ReleaseInfo release,byte[] envelope){}
    /** One tick a minute and one check an hour. Hours of sleep count too, a computer that
     * is opened for a few minutes at a time would otherwise never see the end of an hour. */
    static final class Hourly {
        static final int TICK=60_000;
        private long ticked=Long.MIN_VALUE,checked;
        boolean due(long now){
            boolean first=ticked==Long.MIN_VALUE,awake=first||now>=ticked&&now-ticked<TICK*5/2;
            ticked=now;
            // The first tick after sleep waits for the network. A clock that was set back starts anew.
            if(!awake||!first&&now>=checked&&now-checked<60*TICK)return false;
            checked=now;return true;
        }
    }
    interface Feed{byte[] read() throws Exception;}
    /** The offer on screen can be hours old. Install what is newest now, so
     * the next start does not begin with another update. */
    static Offer newest(Offer shown,ReleaseInfo.Stamp installed,Feed feed){
        try{
            byte[] bytes=feed.read();
            ReleaseInfo release=ReleaseInfo.verified(bytes,installed);
            if(release.newerThan(installed)&&release.build()>shown.release.build())return new Offer(release,bytes);
        }catch(Exception unavailable){/* the verified offer still installs */}
        return shown;
    }

    static UpdateLayout configuration(){
        if(!UpdateLayout.windows())return null;
        try{return UpdateLayout.identify(UpdateLayout.runningJar());}
        catch(Exception invalid){return null;}
    }
    ReleaseMenu(Orbit app,UpdateLayout layout){
        this.app=app;
        this.layout=layout;
        if(layout==null)return;
        setting.addActionListener(e->choose());
        // The same mark of an action as everywhere, on a plate that stays calm beside the title.
        badge.setBackground(CardLook.ACTIVE);
        badge.setForeground(CardLook.ACCENT);
        badge.setBorder(BorderFactory.createEmptyBorder(3,14,3,14));
        badge.setFont(CardStyle.font(Font.BOLD,12));
        Ui.on(setting,this::refresh);
        refresh();
    }
    void settings(JPopupMenu menu){
        if(layout==null)return;
        menu.addSeparator();
        menu.add(setting);
    }
    /** Absent where nothing is ever counted, like the update entry. */
    void privacy(JPopupMenu menu){
        if(layout==null)return;
        var group=new JMenu("Gizlilik");
        take=countChoice(on->{
            if(count==null)return;
            boolean kept=count.choose(on);
            app.status(!kept?text("Seçimin kaydedilemedi. Orbit’i yeniden açınca tekrar seç.","Your choice could not be saved. Choose again after the next start."):
                on?text("Bu kurulum sayıma katılacak.","This installation will take part in the count."):
                text("Bu kurulum artık sayılmayacak.","This installation will no longer be counted."));
        });
        group.add(take);group.add(countNote());
        menu.add(group);
    }
    static JCheckBoxMenuItem countChoice(java.util.function.Consumer<Boolean> change){
        var part=new JCheckBoxMenuItem("",true);
        Runnable words=()->{
            part.setText(text("Etkin kurulum sayımına katıl","Take part in the count of active installations"));
            part.getAccessibleContext().setAccessibleDescription(countHelp());
        };
        words.run();Ui.on(part,words);
        part.addActionListener(e->change.accept(part.isSelected()));
        return part;
    }
    static String countHelp(){
        return text("Orbit günde, haftada ve ayda bir kez GitHub’dan küçük bir dosyayı ister, GitHub isteği sayar. Ad, hesap, cihaz kimliği veya ayar gönderilmez. GitHub, her indirmede olduğu gibi isteğin IP adresini görür.",
            "Once a day, a week and a month Orbit asks GitHub for a small file, and GitHub counts the request. No name, account, device number or setting is sent. GitHub sees the IP address of the request, as with every download.");
    }
    /** Always in sight below the choice, also for a person who uses only the keyboard. */
    static JLabel countNote(){
        var note=new CardStyle.Words();
        note.setBorder(BorderFactory.createEmptyBorder(4,20,10,14));
        note.setAlignmentX(.5f);
        Runnable words=()->note.setText("<html><div style='width:230px'>"+countHelp()+"</div></html>");
        words.run();Ui.on(note,words);
        return note;
    }
    void title(JPanel title,JPanel buttons){
        if(layout==null){title.add(buttons,BorderLayout.EAST);return;}
        JPanel group=Gallery.plain(new BorderLayout(8,0));
        group.setBorder(BorderFactory.createEmptyBorder(3,0,3,0));
        group.add(badge,BorderLayout.WEST);group.add(buttons,BorderLayout.EAST);
        title.add(group,BorderLayout.EAST);
    }
    void tray(PopupMenu menu){
        if(layout==null)return;
        tray=new MenuItem();
        tray.addActionListener(e->choose());
        menu.add(tray);
        refresh();
    }
    /** Whether this is the first start of a newer build. Up to 125 nothing remembered which one
     * ran last. Then a desk that was there before says that Orbit is not new here. */
    static boolean arrived(Path home,int build,boolean newcomer){
        Path file=home.resolve("last-build");int last=0;
        try{last=Integer.parseInt(Files.readString(file).strip());}catch(IOException|NumberFormatException none){/* the first time */}
        try{if(last!=build)Files.writeString(file,Integer.toString(build));}
        catch(IOException unwritable){return false;}
        return last==0?!newcomer:last<build;
    }
    void start(Path home){
        if(layout==null)return;
        UpdateInstaller.started();
        if(arrived(home,layout.stamp().build(),app.board.items.isEmpty())){
            var hello=new Timer(1500,e->{
                if(stopped||installing||notice!=null)return;
                greeting=ReleaseNotice.updated(ReleaseInfo.name(layout.stamp().version(),layout.stamp().build()),ReleaseNews::included);
                greeting.setVisible(true);
            });
            hello.setRepeats(false);hello.start();
        }
        count=new ActiveCount(home,ActiveCount::send);
        if(take!=null)take.setSelected(count.wanted());
        var hourly=new Hourly();
        periodic=new Timer(Hourly.TICK,e->{
            if(!hourly.due(System.currentTimeMillis()))return;
            check(false);
            if(!stopped&&!installing)count.start();
        });
        periodic.setInitialDelay(4000);
        periodic.start();
    }
    boolean installing(){return installing;}
    void stop(){stopped=true;if(periodic!=null)periodic.stop();}
    static String text(String tr,String en){return Ui.en()?en:tr;}
    static String title(boolean installing,boolean checking,boolean available){
        if(installing)return text("Güncelleme hazırlanıyor…","Preparing update…");
        if(checking)return text("Denetleniyor…","Checking…");
        return available?text("Yeni sürüm mevcut","Update available"):
            text("Güncellemeleri denetle","Check for updates");
    }
    private void refresh(){
        String label=title(installing,checking,offer!=null);
        boolean enabled=!checking&&!installing;
        setting.setText(label);setting.setEnabled(enabled);
        if(tray!=null){tray.setLabel(label);tray.setEnabled(enabled);}
        badge.setText(label);badge.getAccessibleContext().setAccessibleName(label);badge.setEnabled(enabled);badge.setVisible(offer!=null);
        if(offer!=null)badge.setToolTipText("Orbit "+offer.release.name());
    }
    private void feedback(String message){
        app.showCatalog();
        app.status(message);
        JOptionPane.showMessageDialog(app.frame,message,"Orbit",JOptionPane.INFORMATION_MESSAGE);
    }
    private void check(boolean manual){
        if(checking||installing||stopped)return;
        checking=true;refresh();
        CompletableFuture.supplyAsync(()->{
            try {
                byte[] bytes=ReleaseChannel.latest();
                ReleaseInfo release=ReleaseInfo.verified(bytes,layout.stamp());
                return release.newerThan(layout.stamp())?new Offer(release,bytes):null;
            }catch(FileNotFoundException absent){return null;}
            catch(Exception ex){throw new CompletionException(ex);}
        }).whenCompleteAsync((result,error)->{
            if(stopped)return;
            checking=false;
            if(error==null)offer=result;
            refresh();
            if(!manual){if(offer!=null)announce(false);return;}
            if(error!=null)feedback(text("Sürüm doğrulanamadı. Daha sonra yeniden dene.",
                "Could not verify the release. Try again later."));
            else if(offer==null)feedback(text("Daha yeni bir sürüm yok.","No newer version is available."));
            else announce(true);
        },EventQueue::invokeLater);
    }
    /** An hourly check stays quiet for a day after "Later" and during a focus round. */
    private void announce(boolean asked){
        if(stopped||installing||notice!=null&&notice.isShowing())return;
        // Both stand in the same corner.
        if(greeting!=null&&greeting.isShowing()){if(!asked)return;greeting.close();}
        Offer shown=offer;
        try{if(!asked&&(TimeCards.focusing()||!app.updateIdle()||ReleaseNotice.paused(UpdateGuard.home(),System.currentTimeMillis())))return;}
        catch(IOException noHome){return;}
        notice=new ReleaseNotice(shown.release.name(),this::choose,()->{
            try{ReleaseNotice.pause(UpdateGuard.home(),System.currentTimeMillis());}catch(IOException noHome){/* ask again in an hour */}
        },()->ReleaseNews.fetch(shown.release.build()));
        notice.setVisible(true);
    }
    private void choose(){
        if(stopped||checking||installing)return;
        if(offer==null){check(true);return;}
        if(!app.updateIdle()){busy();return;}
        Offer selected=offer;
        // The badge and the menu open the notice first. Its button starts the update.
        if(notice==null||!notice.isShowing()){announce(true);return;}
        installing=true;refresh();
        notice.progress(title(true,false,true));
        CompletableFuture.supplyAsync(()->{
            try{return UpdateInstaller.prepare(layout,UpdateGuard.home(),newest(selected,layout.stamp(),ReleaseChannel::latest).envelope);}
            catch(Exception ex){throw new CompletionException(ex);}
        }).whenCompleteAsync((prepared,error)->{
            if(stopped){if(prepared!=null)prepared.cancel();return;}
            if(error==null && app.updateIdle() && app.finishForUpdate(prepared))return;
            if(prepared!=null)prepared.cancel();
            installing=false;refresh();
            if(notice!=null)notice.close();
            if(!app.updateIdle())busy();
            else feedback(text("Güncelleme başlatılamadı. Bağlantıyı, disk alanını ve klasör izinlerini kontrol et.",
                "Update could not start. Check your connection, free space and folder permissions."));
        },EventQueue::invokeLater);
    }
    private void busy(){
        feedback(text("Güncelleme bekliyor. Görev oturumunu bitir ve açık düzenlemeleri kaydet.",
            "The update is waiting. End the task session and save any open edits."));
    }
}
