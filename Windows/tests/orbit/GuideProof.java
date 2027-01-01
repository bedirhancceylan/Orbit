package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.time.Clock;
import java.util.*;
import java.util.List;
import javax.imageio.ImageIO;
import javax.swing.*;

/** Optional. Draws the cards of the guides with fixed examples, one file for each picture.
 * Argument: a folder. No account, device, private profile or network. */
public final class GuideProof {
    private static Path folder;
    private static void save(String name,JComponent view,int width)throws Exception{
        double scale=(double)width/view.getWidth();
        var image=new BufferedImage(width,(int)Math.round(view.getHeight()*scale),BufferedImage.TYPE_INT_ARGB);
        var g=image.createGraphics();Cards.quality(g);g.scale(scale,scale);view.printAll(g);g.dispose();
        Path file=folder.resolve(name+".png");Files.createDirectories(file.getParent());ImageIO.write(image,"png",file.toFile());
    }
    /** As in the catalogue, or as somebody has it on the desktop. */
    private static void card(String name,String key,int width,String... data)throws Exception{
        var state=new Properties();for(int i=0;i<data.length;i+=2)state.setProperty(data[i],data[i+1]);
        var surface=data.length==0?Cards.sample(key):new Cards.Surface(Cards.create(key,state,()->{},false),0);
        surface.setSize(Cards.size(key));Cards.layout(surface);Cards.layout(surface);save(name,surface,width);
        Cards.dispose(key,(JComponent)surface.getComponent(0));
    }
    private static String[] tasks(String... rows){
        var data=new ArrayList<String>();for(int i=0;i<rows.length;i++)data.addAll(List.of("item."+i,rows[i]));
        data.addAll(List.of("item.size",""+rows.length));return data.toArray(String[]::new);
    }
    private static void draw(Board board)throws Exception{
        Ui.activate(Ui.Mode.TR);
        // The names of the guides follow the catalogue. Temperature has a picture of its own.
        int number=0;
        for(String key:Ink.catalog)if(!key.equals("heat"))card("screens/kart-gorunumu-w%02d".formatted(key.equals("rhythm")?48:++number),key,704);
        for(var entry:Map.of("calisma-ritmi","rhythm","aylik-harcama","budget","hava-durumu","weather","ai-limitleri","limits","takvim","calendar").entrySet())
            card("windows-kartlari/"+entry.getKey(),entry.getValue(),640);
        card("windows-kartlari/ders-odagi","ink.pomodoro",640,"time.label","CS 301");
        card("windows-kartlari/odak-tr","pomodoro",640,"time.label","Fizik");
        card("windows-kartlari/gorevler","tasks",640,tasks("0Sunumu bitir","0Notları düzenle","1Deneyi tekrarla"));
        card("cards/windows-ders-odak","ink.pomodoro",704,"time.label","CS 301");
        card("cards/windows-timer","ink.timer",704,"time.label","");
        card("cards/windows-gorevler","ink.tasks",704,tasks("0Sunumu bitir","0Notları düzenle","1Deneyi tekrarla","0Kitapları iade et"));
        UsageCard.CODEX_SESSION.sample(List.of(new UsageProtocol.Window(68,300,0),new UsageProtocol.Window(42,10080,0)));
        card("cards/windows-ai-limitleri","ink.limits",704,"limitsProvider","CODEX");UsageCard.CODEX_SESSION.sample(List.of());
        var app=new Orbit(board);var panel=app.content();app.gallery.active="Seçki";app.gallery.refresh();
        panel.setSize(1160,794);Cards.layout(panel);Cards.layout(panel);save("next/windows",panel,1740);
        Ui.activate(Ui.Mode.EN);card("windows-kartlari/odak-en","pomodoro",640,"time.label","Physics");
    }
    public static void main(String[] args)throws Exception{
        folder=Path.of(args[0]);Tools.time=Clock.fixed(Example.NOW.toInstant(),Example.NOW.getZone());
        Path root=Files.createTempDirectory("orbit-guide-");
        try(Board board=new Board(root)){
            SwingUtilities.invokeAndWait(()->{try{draw(board);}catch(Exception failure){throw new RuntimeException(failure);}});
        }finally{try(var all=Files.walk(root)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}}
    }
}
