package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** The results of a search go to their places: no jump at the beginning, none when somebody types on, and everything
 * is where it can be pressed from the first picture on. */
public final class CatalogMotionTest {
    private static Gallery made(Board board){
        var gallery=new Gallery(board,new CatalogTest.Host());gallery.setSize(1160,794);
        gallery.active="Tümü";gallery.refresh();Cards.layout(gallery);Cards.layout(gallery);return gallery;
    }
    private static Map<Gallery.Target,Point> search(Gallery gallery,String words,Map<Gallery.Target,Point> seen){
        gallery.query.setText(words);Cards.layout(gallery);gallery.grid.pass(seen);return gallery.grid.seen();
    }
    private static double far(Point a,Point b){return a.distance(b);}
    private static void passage(Board board){
        var gallery=made(board);gallery.query.setText("s");Cards.layout(gallery);
        var before=gallery.grid.seen();check(before.size()>3,"nothing in sight "+before.size());
        var began=search(gallery,"sa",before);check(gallery.grid.passing(),"the results stand still");
        var stay=new ArrayList<>(before.keySet());stay.retainAll(began.keySet());check(stay.size()>1,"nothing stays");
        for(var card:stay)check(far(before.get(card),began.get(card))<=1,card.key()+" jumps at first "+before.get(card)+" "+began.get(card));
        // Half way somebody asks for something else. Every card goes on from where it is.
        gallery.grid.passed(.15);var half=gallery.grid.seen();check(stay.stream().anyMatch(card->half.containsKey(card)&&far(half.get(card),began.get(card))>3),"no way");
        var next=search(gallery,"o",half);check(next.keySet().stream().anyMatch(half::containsKey),"nothing stays a second time");
        for(var card:half.keySet())if(next.containsKey(card))check(far(half.get(card),next.get(card))<=1,card.key()+" jumps half way");
        // The place to press is the last one from the beginning.
        var place=gallery.grid.getComponent(0).getBounds();gallery.grid.passed(1);
        check(!gallery.grid.passing()&&gallery.grid.getComponent(0).getBounds().equals(place),"the place to press moved");
        var end=gallery.grid.seen();
        for(int i=0;i<gallery.displayed().size();i++){
            var at=end.get(gallery.displayed().get(i));if(at!=null)check(at.equals(gallery.grid.getComponent(i).getLocation()),"not at its place");
        }
        var same=gallery.grid.seen();gallery.grid.pass(same);check(!gallery.grid.passing(),"a motion without a way");
        gallery.query.setText("zzzz");gallery.grid.pass(same);check(!gallery.grid.passing(),"no result has no motion");
    }
    private static BufferedImage paint(Gallery gallery){
        var image=new BufferedImage(1740,1191,BufferedImage.TYPE_INT_RGB);var g=image.createGraphics();g.scale(1.5,1.5);gallery.paint(g);g.dispose();return image;
    }
    /** What a card looks like on its way is exactly what it is at its place. */
    private static void picture(Board board){
        var gallery=made(board);gallery.query.setText("saat");Cards.layout(gallery);var usual=paint(gallery);
        var seen=new HashMap<>(gallery.grid.seen());var first=gallery.displayed().get(0);seen.put(first,new Point(seen.get(first).x+300,seen.get(first).y));
        gallery.grid.pass(seen);paint(gallery);gallery.grid.passed(.999999);var way=paint(gallery);int other=0;
        for(int y=0;y<usual.getHeight();y+=3)for(int x=0;x<usual.getWidth();x+=3){
            int a=usual.getRGB(x,y),b=way.getRGB(x,y);
            if(Math.abs((a>>16&255)-(b>>16&255))+Math.abs((a>>8&255)-(b>>8&255))+Math.abs((a&255)-(b&255))>60)other++;
        }
        check(other<260,"a card changes at the end of its way "+other);
    }
    public static void main(String[] args) throws Exception {
        var root=Files.createTempDirectory("catalog-motion-");
        try(Board board=new Board(root)){
            SwingUtilities.invokeAndWait(()->{Ui.activate(Ui.Mode.TR);passage(board);picture(board);});
        }finally{
            try(var files=Files.walk(root)){for(var f:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(f);}
        }
        System.out.println("Catalog motion · results move from where they are, also half way, with their places ready at once");
    }
}
