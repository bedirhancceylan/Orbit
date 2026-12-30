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
    record Offer(ReleaseInfo release,byte[] envelope){}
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
        badge.setBackground(new Color(0x224339));
        badge.setForeground(new Color(0xaff5d9));
        badge.setBorder(BorderFactory.createEmptyBorder(3,14,3,14));
        badge.setFont(new Font(Font.DIALOG,Font.BOLD,12));
        Ui.on(setting,this::refresh);
        refresh();
    }
    void settings(JPopupMenu menu){
        if(layout==null)return;
        menu.addSeparator();
        menu.add(setting);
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
    void start(){
        if(layout==null)return;
        UpdateInstaller.started();
        periodic=new Timer(60*60*1000,e->check(false));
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
        if(offer!=null)badge.setToolTipText("Orbit "+offer.release.version()+" · "+offer.release.build());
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
            if(!manual)return;
            if(error!=null)feedback(text("Sürüm doğrulanamadı. Daha sonra yeniden dene.",
                "Could not verify the release. Try again later."));
            else if(offer==null)feedback(text("Daha yeni bir sürüm yok.","No newer version is available."));
            else choose();
        },EventQueue::invokeLater);
    }
    private void choose(){
        if(stopped||checking||installing)return;
        if(offer==null){check(true);return;}
        if(!app.updateIdle()){busy();return;}
        app.showCatalog();
        Offer selected=offer;
        Object[] options={text("Güncelle ve yeniden aç","Update and reopen"),text("Daha sonra","Later")};
        String message="Orbit "+selected.release.version()+" · "+selected.release.build()+"\n\n"+
            text("Orbit çalışma alanını kaydedip yeniden açacak.","Orbit will save your workspace and reopen.");
        if(JOptionPane.showOptionDialog(app.frame,message,title(false,false,true),JOptionPane.YES_NO_OPTION,
                JOptionPane.INFORMATION_MESSAGE,null,options,options[1])!=0)return;
        if(stopped||checking||installing||selected!=offer)return;
        if(!app.updateIdle()){busy();return;}
        installing=true;refresh();
        CompletableFuture.supplyAsync(()->{
            try{return UpdateInstaller.prepare(layout,UpdateGuard.home(),newest(selected,layout.stamp(),ReleaseChannel::latest).envelope);}
            catch(Exception ex){throw new CompletionException(ex);}
        }).whenCompleteAsync((prepared,error)->{
            if(stopped){if(prepared!=null)prepared.cancel();return;}
            if(error==null && app.updateIdle() && app.finishForUpdate(prepared))return;
            if(prepared!=null)prepared.cancel();
            installing=false;refresh();
            if(!app.updateIdle())busy();
            else feedback(text("Güncelleme başlatılamadı. Bağlantıyı, disk alanını ve klasör izinlerini kontrol et.",
                "Update could not start. Check your connection, free space and folder permissions."));
        },EventQueue::invokeLater);
    }
    private void busy(){
        feedback(text("Güncelleme bekliyor. Çalışan veya duraklatılmış sayaçları bitir ve açık düzenlemeleri kaydet.",
            "Update paused. Finish running or paused timers and save any open edits."));
    }
}
