package orbit;

import java.awt.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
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
    public static void main(String[] args)throws Exception{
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
        // The drive is back. Opening fails here because nothing on this machine opens files, looking again does not.
        Files.writeString(lost,"x");
        if(GraphicsEnvironment.isHeadless()){
            EventQueue.invokeAndWait(()->row(card[0],"Kayıp.docx").doClick(0));
            until(()->!row(card[0],"Kayıp.docx").getText().contains("bulunamadı"),"found again");
        }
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
