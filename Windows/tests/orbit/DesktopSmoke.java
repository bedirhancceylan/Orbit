package orbit;

import java.awt.*;
import java.nio.file.*;
import java.util.Arrays;
import javax.swing.*;

/** Opt-in smoke test. New temporary profile, no Explorer scan or account. */
public final class DesktopSmoke {
    public static void main(String[] args) throws Exception {
        if (GraphicsEnvironment.isHeadless()) throw new IllegalStateException("Interactive desktop required");
        Path root=Files.createTempDirectory("orbit-desktop-");
        Board board=new Board(root);
        board.protectIcons=false;
        TimeCards.initialize(root);
        Thread watchdog=new Thread(()->{
            try{Thread.sleep(30_000);}catch(InterruptedException e){return;}
            System.err.println("Windows desktop smoke test timed out");
            System.exit(2);
        });
        watchdog.setDaemon(true);
        watchdog.start();
        EventQueue.invokeAndWait(()->{
            try {
                Orbit app=new Orbit(board);
                app.start(root);
                if(!app.frame.isShowing())throw new AssertionError("Catalog hidden");
                Rectangle screen=WindowsDesktop.screens().get(0);
                Point target=WindowsDesktop.center(screen);
                var image=new java.awt.image.BufferedImage(252,118,java.awt.image.BufferedImage.TYPE_INT_ARGB);
                app.ghost("timer",target,image);
                app.cancel();
                app.addCard("timer",target);
                if(!board.items.isEmpty())throw new AssertionError("Canceled drop created a timer");
                for(int i=0;i<2;i++){
                    app.ghost("timer",target,image);
                    app.addCard("timer",target);
                    app.showCatalog();
                }
                if(board.items.size()!=2)throw new AssertionError("Missing cards");
                var cards=Arrays.stream(Window.getWindows()).filter(w->w instanceof JDialog && w.isShowing()).toList();
                if(cards.size()!=2)throw new AssertionError("Expected two visible widgets");
                Rectangle zone=cards.get(0).getBounds();
                zone.grow(6,6);
                if(zone.intersects(cards.get(1).getBounds()))throw new AssertionError("Overlap");
                for(var item:board.items)if(cards.stream().noneMatch(w->w.getBounds().equals(item.frame())))
                    throw new AssertionError("Model and window disagree");
                if(!app.updateIdle())throw new AssertionError("Resting cards on the desktop hold back an update");
                TimerGate.live().iterator().next().toggle(System.currentTimeMillis());
                if(!app.updateIdle())throw new AssertionError("A running counter holds back an update");
                var dialog=new JDialog(app.frame,"Editor",false);
                dialog.setSize(200,100);dialog.setVisible(true);
                if(app.updateIdle())throw new AssertionError("An open editor lost its protection");
                dialog.dispose();
                var notice=new ReleaseNotice("4.4.0 (120)",()->{},()->{},ReleaseNews::included);
                notice.setVisible(true);notice.list(ReleaseNews.included());
                if(!app.updateIdle()||!screen.contains(notice.getBounds()))throw new AssertionError("Update notice "+notice.getBounds());
                notice.close();
                app.silence();
                System.out.println("Desktop smoke: catalog, two live timer windows, collisions and model positions passed.");
                app.exit();
            }catch(Throwable failure){
                failure.printStackTrace();
                System.exit(1);
            }
        });
    }
}
