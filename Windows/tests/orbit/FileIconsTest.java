package orbit;

import java.awt.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.BooleanSupplier;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** The shelf shows what is there, says what is gone, finds it again, and stays quick when it is full. */
public final class FileIconsTest {
    private static Properties shelf(List<String> paths){
        var data=new Properties();for(int i=0;i<paths.size();i++)data.setProperty("item."+i,paths.get(i));
        data.setProperty("item.size",""+paths.size());return data;
    }
    private static List<JButton> buttons(Container part){
        var found=new ArrayList<JButton>();
        for(var child:part.getComponents()){if(child instanceof JButton b)found.add(b);if(child instanceof Container c)found.addAll(buttons(c));}
        return found;
    }
    private static JButton row(JComponent card,String name){
        return buttons(card).stream().filter(b->b.getAccessibleContext().getAccessibleName().startsWith(name)).findFirst().orElseThrow(()->new AssertionError("no row "+name));
    }
    private static void until(BooleanSupplier ready,String what)throws Exception{
        long end=System.nanoTime()+15_000_000_000L;boolean[] done={false};
        while(!done[0]){
            EventQueue.invokeAndWait(()->done[0]=ready.getAsBoolean());
            if(!done[0]){check(System.nanoTime()<end,what);Thread.sleep(20);}
        }
    }
    private static boolean says(Container part,String words){
        for(var child:part.getComponents())if(child instanceof JLabel l&&l.getText()!=null&&l.getText().contains(words)||child instanceof Container c&&says(c,words))return true;
        return false;
    }
    private static boolean missing(JComponent card,String name){return row(card,name).getText().contains("bulunamadı");}
    /** The drive was away at the start. Whatever shows that it is back takes the mark away. */
    private static void returned(Path home)throws Exception{
        var file=home.resolve("Bellek.pdf");var card=new Tools.Card[1];var shelf=new FileShelf[1];
        for(String way:List.of("open","drop","new")){
            Files.deleteIfExists(file);
            EventQueue.invokeAndWait(()->{card[0]=new Tools.Card("files",shelf(List.of(file.toString())),()->{},false);shelf[0]=new FileShelf(card[0]);});
            until(()->missing(card[0],"Bellek.pdf"),"missing before "+way);Files.writeString(file,"x");
            EventQueue.invokeAndWait(()->{
                if(way.equals("open"))row(card[0],"Bellek.pdf").doClick(0);
                else{if(way.equals("new"))shelf[0].remove(0);shelf[0].append(List.of(file.toFile()));}
            });
            until(()->!missing(card[0],"Bellek.pdf"),"found again after "+way);EventQueue.invokeAndWait(card[0]::dispose);
        }
        // Pictures and marks arrive later and leave the message and the rows alone.
        var before=new JButton[1];var gone=home.resolve("Yok.pdf").toFile();
        EventQueue.invokeAndWait(()->{
            card[0]=new Tools.Card("files",new Properties(),()->{},false);shelf[0]=new FileShelf(card[0]);
            shelf[0].append(List.of(file.toFile(),gone));before[0]=row(card[0],"Yok.pdf");
        });
        until(()->missing(card[0],"Yok.pdf"),"marked");
        EventQueue.invokeAndWait(()->{check(says(card[0],"2 öğe eklendi.")&&row(card[0],"Yok.pdf")==before[0],"the message stays");card[0].dispose();});
    }
    /** A drive that answers nobody holds up its own rows only. */
    private static void silent()throws Exception{
        var paths=new ArrayList<String>();for(int i=0;i<Items.MAX;i++)paths.add("/kopuk/"+i);
        var hold=new CountDownLatch(1);FileIcons.there=file->{try{hold.await();}catch(InterruptedException over){/* the end */}return false;};
        var card=new JComponent[1];EventQueue.invokeAndWait(()->card[0]=Cards.create("files",shelf(paths),()->{},false));
        Thread.sleep(200);var other=new CountDownLatch(1);
        new SwingWorker<Void,Void>(){protected Void doInBackground(){other.countDown();return null;}}.execute();
        check(other.await(5,TimeUnit.SECONDS),"other cards wait for the drive");
        // Two more cards on that drive, and the next one still learns what is gone.
        var more=new JComponent[3];
        EventQueue.invokeAndWait(()->{for(int i=0;i<2;i++)more[i]=Cards.create("files",shelf(paths),()->{},false);});
        FileIcons.there=file->{if(file.getPath().contains("kopuk"))try{hold.await();}catch(InterruptedException over){/* the end */}return false;};
        EventQueue.invokeAndWait(()->more[2]=Cards.create("files",shelf(List.of("/yakın/Yok.pdf")),()->{},false));
        try{until(()->missing(more[2],"Yok.pdf"),"other shelves wait for the drive");}finally{hold.countDown();FileIcons.there=java.io.File::exists;}
        EventQueue.invokeAndWait(()->{Tools.dispose(card[0]);for(var one:more)Tools.dispose(one);});
    }
    /** While one lost app is looked up the others start, and nobody asks for it twice. */
    private static void waiting(Path home)throws Exception{
        var lost=Files.writeString(home.resolve("Kopuk.exe"),"x");var near=Files.writeString(home.resolve("Yakın.exe"),"x");
        var hold=new CountDownLatch(1);var asked=new AtomicInteger();var started=new CopyOnWriteArrayList<String>();var real=Tools.start;
        FileIcons.there=file->{
            if(!file.getName().equals("Kopuk.exe"))return file.exists();
            if(asked.incrementAndGet()==1)return false;
            try{hold.await();}catch(InterruptedException over){/* the end */}return true;
        };
        Tools.start=(what,reveal)->started.add(((java.io.File)what).getName());
        var card=new Tools.Card[1];
        EventQueue.invokeAndWait(()->{card[0]=new Tools.Card("apps",shelf(List.of(lost.toString(),near.toString())),()->{},false);new LinkList(card[0]);});
        until(()->missing(card[0],"Kopuk"),"the lost app is marked");
        EventQueue.invokeAndWait(()->{row(card[0],"Kopuk").doClick(0);row(card[0],"Yakın").doClick(0);});
        until(()->started.size()==1&&!card[0].busy(),"the other app waits for the drive");
        EventQueue.invokeAndWait(()->row(card[0],"Kopuk").doClick(0));Thread.sleep(100);
        check(asked.get()==2&&started.equals(List.of("Yakın.exe")),"one question to the drive, not "+(asked.get()-1)+" "+started);
        hold.countDown();until(()->started.size()==2&&!card[0].busy(),"the lost app is back and starts");
        check(started.get(1).equals("Kopuk.exe"),"started "+started);
        FileIcons.there=java.io.File::exists;Tools.start=real;EventQueue.invokeAndWait(card[0]::dispose);
    }
    /** An app that moved is chosen again in its own row, wherever that is by now. */
    private static void moved(Path home)throws Exception{
        var data=shelf(List.of("/x/Alfa.exe","/x/Visual Studio Code Insiders.exe","/x/Gama.exe","/x/Delta.exe","/x/Epsilon.exe","/x/Zeta.exe","/x/Eta.exe"));
        var card=new Tools.Card[1];var list=new LinkList[1];
        EventQueue.invokeAndWait(()->{card[0]=new Tools.Card("apps",data,()->{},false);list[0]=new LinkList(card[0]);});
        until(()->missing(card[0],"Eta"),"apps are looked up");
        EventQueue.invokeAndWait(()->{
            var surface=new Cards.Surface(card[0],0);surface.setSize(Cards.size("apps"));Cards.layout(surface);Cards.layout(surface);
            var button=row(card[0],"Visual");var room=button.getInsets();
            check(button.getText().startsWith("Visual St")&&button.getText().endsWith("bulunamadı"),"name and state "+button.getText());
            check(button.getToolTipText().endsWith("yeniden seç")&&button.getAccessibleContext().getAccessibleDescription().endsWith("yeniden seç"),"and what to do");
            for(var one:buttons(card[0]))if(one.getText().contains("bulunamadı"))check(one.getFontMetrics(one.getFont()).stringWidth(one.getText())+one.getIcon().getIconWidth()+one.getIconTextGap()<=one.getWidth()-room.left-room.right,"cut "+one.getText());
            buttons(card[0]).stream().filter(b->"Listeden kaldır".equals(b.getAccessibleContext().getAccessibleName())).findFirst().orElseThrow().doClick(0);
            list[0].take("/x/Visual Studio Code Insiders.exe",home.resolve("Code.exe").toFile());
            check(data.getProperty("item.0").endsWith("Code.exe")&&data.getProperty("item.1").equals("/x/Gama.exe")&&data.getProperty("item.size").equals("6"),"its own row "+data);
            var copy=(Properties)data.clone();
            list[0].take(null,home.resolve("Bir.exe").toFile(),home.resolve("Not.txt").toFile());check(copy.equals(data)&&says(card[0],"Bir Windows uygulaması"),"all or none "+data);
            list[0].take("/x/Alfa.exe",home.resolve("Alfa.exe").toFile());check(data.getProperty("item.6").endsWith("Alfa.exe")&&data.getProperty("item.1").equals("/x/Gama.exe"),"a row that is gone is added "+data);
            card[0].dispose();
        });
    }
    private static void programs(){
        for(String name:List.of("a.exe","a.HTA","a.wsf","a.vbe","a.jse","a.pif","a.msc","a.cpl","a.py","a.url","a.lnk","a.chm","a.msix","a.exe.","a.bat ","rapor.pdf.scr"))check(FileShelf.program(name),"asks before "+name);
        for(String name:List.of("a.pdf","a.docx","exe","a.py.txt","klasör","a.png","a.html","a.zip"))check(!FileShelf.program(name),"opens "+name);
    }
    public static void main(String[] args)throws Exception{
        programs();
        Path home=Files.createTempDirectory("orbit-icons-");
        var letter=Files.writeString(home.resolve("Mektup.pdf"),"x");var folder=Files.createDirectory(home.resolve("Ders notları"));var lost=home.resolve("Kayıp.docx");
        var card=new JComponent[1];
        EventQueue.invokeAndWait(()->{
            Ui.activate(Ui.Mode.TR);
            card[0]=Cards.create("files",shelf(List.of(letter.toString(),folder.toString(),lost.toString())),()->{},false);
            check(!row(card[0],"Kayıp.docx").getText().contains("bulunamadı"),"nothing is said before anybody looked");
        });
        until(()->row(card[0],"Kayıp.docx").getText().contains("bulunamadı"),"a missing file is named");
        EventQueue.invokeAndWait(()->{
            for(String name:List.of("Mektup.pdf","Ders notları"))check(!row(card[0],name).getText().contains("bulunamadı"),name+" is there");
            check(row(card[0],"Kayıp.docx").getAccessibleContext().getAccessibleName().equals("Kayıp.docx, bulunamadı"),"said aloud too");
        });
        // The drive is back. Opening fails here, looking again does not.
        Files.writeString(lost,"x");var real=Tools.start;Tools.start=(what,reveal)->{throw new java.io.IOException();};
        EventQueue.invokeAndWait(()->row(card[0],"Kayıp.docx").doClick(0));
        until(()->!row(card[0],"Kayıp.docx").getText().contains("bulunamadı"),"found again");
        Tools.start=(what,reveal)->{};returned(home);moved(home);waiting(home);silent();Tools.start=real;
        EventQueue.invokeAndWait(()->Tools.dispose(card[0]));
        // A full shelf: many small files, a few rounds of drawing.
        var many=new ArrayList<String>();for(int i=0;i<Items.MAX;i++)many.add(home.resolve("Dosya "+i+".txt").toString());
        var rounds=new AtomicInteger();var icons=new FileIcons[1];
        EventQueue.invokeAndWait(()->{icons[0]=new FileIcons(new Tools.Card("files",new Properties(),()->{},false),rounds::incrementAndGet);icons[0].look(many);icons[0].look(many);});
        until(()->icons[0].gone(many.get(Items.MAX-1))&&many.stream().allMatch(icons[0]::gone),"every entry was looked up");
        check(rounds.get()<=Items.MAX/50,"drawn again "+rounds+" times");
        long began=System.nanoTime();
        EventQueue.invokeAndWait(()->{card[0]=Cards.create("files",shelf(many),()->{},false);Cards.layout(card[0]);Tools.dispose(card[0]);});
        long spent=(System.nanoTime()-began)/1_000_000;check(spent<3000,"a full shelf in "+spent+" ms");
        try(var all=Files.walk(home)){for(var path:all.sorted(Comparator.reverseOrder()).toList())Files.delete(path);}
        System.out.println("Icons · present, missing and returned files, "+Items.MAX+" entries drawn again "+rounds+" times, "+spent+" ms");
        System.exit(0);
    }
}
