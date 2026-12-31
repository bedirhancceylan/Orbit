package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import java.util.function.Consumer;
import javax.imageio.ImageIO;
import javax.swing.*;

/** The pages that open on a card, the empty lists and lists in use. */
public final class Pages {
    record Shot(String name,String kind,Properties data,Consumer<Tools.Card> open){}
    static <T> List<T> all(Container root,Class<T> type){
        var found=new ArrayList<T>();
        for(var child:root.getComponents()){if(!child.isVisible())continue;if(type.isInstance(child))found.add(type.cast(child));if(child instanceof Container box)found.addAll(all(box,type));}
        return found;
    }
    static void press(Container root,String words){
        for(var b:all(root,JButton.class))if(words.equals(b.getText())||Ui.t(words).equals(b.getText())||Ui.t(words).equals(b.getAccessibleContext().getAccessibleName())){b.doClick(0);return;}
        throw new IllegalStateException("no "+words);
    }
    static Properties data(String... pairs){var p=new Properties();for(int i=0;i<pairs.length;i+=2)p.setProperty(pairs[i],pairs[i+1]);return p;}
    public static void main(String[] args)throws Exception{
        Path target=Files.createDirectories(Path.of(args[0]));
        for(Ui.Mode mode:List.of(Ui.Mode.TR,Ui.Mode.EN))SwingUtilities.invokeAndWait(()->{
            Ui.activate(mode);
            var tasks=data("item.size","6","item.0","0Haftalık raporu yaz 🙂","item.1","1Kitapları iade et","item.2","0Sunum provası","item.3","0夜に駆ける dinle","item.4","0Beş","item.5","0Altı");
            var reading=data("item.size","6","item.0","https://www.example.org/collections/2026/reading-list-of-the-week.html","item.1","https://example.com/","item.2","https://example.org/mimari","item.3","https://a.example.org/x","item.4","https://b.example.org/x","item.5","https://c.example.org/x");
            reading.setProperty("read."+Integer.toHexString("https://example.com/".hashCode()),"1");
            var shots=List.of(
                new Shot("countdown","countdown",data("label","Mezuniyet","target","12.06.2027 14:00"),c->press(c,"Düzenle")),
                new Shot("countdown wrong","countdown",data(),c->{press(c,"Düzenle");all(c,JTextField.class).get(1).setText("31.04.2027 10:00");press(c,"Kaydet");}),
                new Shot("world","world",data(),c->press(c,"Şehir seç")),
                new Shot("world search","world",data(),c->{press(c,"Şehir seç");all(c,JTextField.class).get(0).setText("ber");}),
                new Shot("units","units",data(),c->press(c,"Birim seç")),
                new Shot("color","color",data(),c->press(c,"Renk seç")),
                new Shot("water","water",data(),c->press(c,"Hedef")),
                new Shot("weather","weather",data(),c->press(c,"Şehir seç")),
                new Shot("world face","world",data("zone1","America/Argentina/Buenos_Aires"),c->{}),
                new Shot("tasks empty","tasks",data(),c->{}),
                new Shot("tasks used","tasks",tasks,c->{}),
                new Shot("tasks removed","tasks",(Properties)tasks.clone(),c->press(c,"Listeden kaldır")),
                new Shot("reading empty","reading",data(),c->{}),
                new Shot("reading used","reading",reading,c->{}),
                new Shot("reading removed","reading",(Properties)reading.clone(),c->press(c,"Listeden kaldır")),
                new Shot("apps empty","apps",data(),c->{}),
                new Shot("files empty","files",data(),c->{}),
                new Shot("files program","files",data("item.size","1","item.0","C:\\Kurulum\\setup.exe"),c->all(c,JButton.class).stream().filter(b->b.getText().contains("setup.exe")).findFirst().orElseThrow().doClick(0)),
                new Shot("budget empty","budget",data(),c->{}),
                new Shot("compare","compare",data(),c->{var t=all(c,JTextArea.class);t.get(0).setText("bir\niki\nüç 📚\ndört");t.get(1).setText("bir\nyeni\niki\nüç 📖\nbeş");press(c,"Sonraki fark");}));
            double S=1.5;int cols=5,rows=0;for(int i=0;i<shots.size();i+=cols)rows++;
            int[] h=new int[rows];for(int i=0;i<shots.size();i++)h[i/cols]=Math.max(h[i/cols],Cards.size(shots.get(i).kind).height);
            int total=16;for(int x:h)total+=x+34;
            var image=new BufferedImage((int)((cols*336+16)*S),(int)(total*S),BufferedImage.TYPE_INT_RGB);var g=image.createGraphics();
            Cards.quality(g);g.scale(S,S);g.setColor(new Color(0x4a5260));g.fillRect(0,0,9999,9999);int y=16;
            for(int row=0;row<rows;row++){
                for(int col=0;col<cols&&row*cols+col<shots.size();col++){
                    var shot=shots.get(row*cols+col);int x=16+col*336;var size=Cards.size(shot.kind);
                    g.setColor(Color.WHITE);g.setFont(CardStyle.font(Font.BOLD,12));g.drawString(shot.name,x,y+12);
                    try{
                        var card=(Tools.Card)Tools.create(shot.kind,shot.data,()->{},false);var surface=new Cards.Surface(card,0);
                        surface.setSize(size);Cards.layout(surface);shot.open.accept(card);Cards.layout(surface);Cards.layout(surface);
                        var c=(Graphics2D)g.create(x,y+18,size.width,size.height);Cards.quality(c);surface.printAll(c);c.dispose();Tools.dispose(card);
                    }catch(Throwable problem){g.setColor(Color.PINK);g.drawString(problem.toString(),x,y+60);problem.printStackTrace();}
                }
                y+=h[row]+34;
            }
            g.dispose();try{ImageIO.write(image,"PNG",target.resolve("pages-"+mode.name().toLowerCase(Locale.ROOT)+".png").toFile());}catch(Exception e){throw new RuntimeException(e);}
        });
        System.exit(0);
    }
}
