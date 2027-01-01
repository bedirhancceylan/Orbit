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
        save(name,data.length==0?Cards.sample(key):desk(key,state),key,width);
    }
    private static Cards.Surface desk(String key,Properties state){return new Cards.Surface(Cards.create(key,state,()->{},false),0);}
    private static void save(String name,Cards.Surface surface,String key,int width)throws Exception{
        surface.setSize(Cards.size(key));Cards.layout(surface);Cards.layout(surface);save(name,surface,width);
        Cards.dispose(key,(JComponent)surface.getComponent(0));
    }
    /** The card after somebody has written into its first field. */
    private static void typed(String name,String key,String words,String... data)throws Exception{
        var state=new Properties();for(int i=0;i<data.length;i+=2)state.setProperty(data[i],data[i+1]);
        var surface=desk(key,state);part(surface,JTextField.class,field->true).setText(words);save(name,surface,key,640);
    }
    private static <T> T part(Container root,Class<T> type,java.util.function.Predicate<T> wanted){
        for(var child:root.getComponents()){
            if(type.isInstance(child)&&wanted.test(type.cast(child)))return type.cast(child);
            if(child instanceof Container box){T found=part(box,type,wanted);if(found!=null)return found;}
        }
        return null;
    }
    /** The pages of a focus card where its times and its topic are set. */
    private static void settings()throws Exception{
        var state=new Properties();state.setProperty("time.label","CS 301");var surface=desk("ink.pomodoro",state);
        ((JMenuItem)TimeCards.more((JComponent)surface.getComponent(0)).getComponent(0)).doClick(0);
        // The hour of the example and not the one of the drawing.
        part(surface,JLabel.class,label->label.getText()!=null&&label.getText().startsWith("Biter ")).setText(TimeEditor.endHint(
            new TimeModel("pomodoro",new Properties(),new TimeHistory(null)),25*60_000,Example.NOW.toInstant().toEpochMilli(),Example.NOW.getZone()));
        surface.setSize(Cards.size("pomodoro"));Cards.layout(surface);Cards.layout(surface);save("next/windows-ayarlar",surface,704);
        part(surface,JButton.class,tab->"Konu".equals(tab.getText())).doClick(0);save("next/windows-etiket",surface,"ink.pomodoro",704);
    }
    /** A player that has one song and never asks Windows. */
    private static Cards.Surface player(boolean ink,BufferedImage cover){
        var song=new MediaCard.Snapshot("Sunlit","Mira West",61_000,180_000,true,true,true,true,true,true,ink?null:cover,1);
        var view=new MediaCard(false,()->new MediaCard.Channel(){
            public MediaCard.Snapshot query(String command,MediaCard.Snapshot previous){return song;}
            public void close(){}
        });
        Ink.apply(view,ink);var surface=new Cards.Surface(view,0);surface.setSize(Cards.size("music"));Cards.layout(surface);Cards.layout(surface);
        InteractionTest.click(view,220,112);return surface;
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
        for(var entry:Map.of("bos-alan","disks","cpu-bellek","ink.cpu","donen-kup","cube","dosya-rafi","files","fotograf","photo","metin-farki","compare",
            "nefes","breathe","okuma-listesi","reading","yakinlar","nearby","yaziyla-saat","word").entrySet())card("windows-kartlari/"+entry.getKey(),entry.getValue(),640);
        card("windows-kartlari/unix-zamani","epoch",640);card("windows-kartlari/ekran-karti-sicakligi","heat",704);
        card("windows-kartlari/renk","color",640,"rgb",""+0x7c6cfa);
        card("windows-kartlari/euro-kurlari","rates",640,"TRY","44,20","USD","1,08","GBP","0,85","date","2026-12-29");
        typed("windows-kartlari/hesap","calculator","200 + 10%");typed("windows-kartlari/sicaklik","units","0","unit","3");
        card("cards/windows-cpu-ve-bellek","ink.cpu",704);card("next/yakinlar-windows","nearby",1056);settings();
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
        app.gallery.active="Tümü";part(panel,JTextField.class,field->true).setText("saat");
        panel.setSize(1713,1080);Cards.layout(panel);Cards.layout(panel);save("windows-kartlari/galeri-arama",panel,1370);
        Ui.activate(Ui.Mode.EN);card("windows-kartlari/odak-en","pomodoro",640,"time.label","Physics");
        card("windows-kartlari/gpu-temperature","heat",704);
    }
    /** The song arrives a moment after the card has asked for it. */
    private static void playing(String name,int width,boolean ink)throws Exception{
        var cover=new BufferedImage(488,488,BufferedImage.TYPE_INT_RGB);var g=cover.createGraphics();
        Cards.quality(g);g.scale(4,4);ToolWork.landscape(g,122,122);g.dispose();
        var shown=new Cards.Surface[1];SwingUtilities.invokeAndWait(()->{Ui.activate(Ui.Mode.TR);shown[0]=player(ink,cover);});
        var there=new boolean[1];long late=System.nanoTime()+5_000_000_000L;
        while(!there[0]){
            if(System.nanoTime()>late)throw new IllegalStateException("no song");
            Thread.sleep(20);SwingUtilities.invokeAndWait(()->there[0]=((JComponent)shown[0].getComponent(0)).getAccessibleContext().getAccessibleName().startsWith("Sunlit"));
        }
        SwingUtilities.invokeAndWait(()->{try{save(name,shown[0],"music",width);}catch(Exception failure){throw new RuntimeException(failure);}});
    }
    public static void main(String[] args)throws Exception{
        folder=Path.of(args[0]);Tools.time=Clock.fixed(Example.NOW.toInstant(),Example.NOW.getZone());
        Path root=Files.createTempDirectory("orbit-guide-");
        try(Board board=new Board(root)){
            SwingUtilities.invokeAndWait(()->{try{draw(board);}catch(Exception failure){throw new RuntimeException(failure);}});
            playing("windows-kartlari/muzik",640,false);playing("cards/windows-muzik",704,true);
        }finally{try(var all=Files.walk(root)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}}
    }
}
