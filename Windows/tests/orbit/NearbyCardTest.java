package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.PeerWire.*;
import static orbit.ToolsTest.check;

/** The rows of the friends keep their places, a new state turns into the next one and a new friend makes room. */
public final class NearbyCardTest {
    private static final class Desk extends JPanel{@Override public boolean isShowing(){return true;}}
    private static final UUID ADA=new UUID(1,1),MERT=new UUID(1,2);
    private static Peers.Person person(UUID id,String name,int state){return new Peers.Person(id,name,true,state);}
    private static List<WordRecorder.Word> paint(CardMotion motion,List<Peers.Person> list,Set<UUID> fresh){
        var image=new BufferedImage(320,168,BufferedImage.TYPE_INT_ARGB);var g=image.createGraphics();Cards.quality(g);
        var pen=new WordRecorder(g);NearbyCard.paint(pen,motion.frame(!list.isEmpty()),list,fresh);g.dispose();return pen.words;
    }
    private static WordRecorder.Word word(List<WordRecorder.Word> words,String text){return words.stream().filter(w->w.text().equals(text)).findFirst().orElseThrow(()->new AssertionError("no "+text));}
    private static void room(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            var three=List.of(person(ADA,"Ada Nur Karahanoğlu Yıldırım",CLEAR),person(MERT,"Mert",WORK),person(new UUID(1,3),"Deniz",BREAK));
            for(var list:List.of(three,three.subList(0,2),three.subList(0,1),List.<Peers.Person>of())){
                var words=paint(CardMotion.of(new JPanel()),list,new HashSet<>());
                for(var w:words)check(!w.cut()&&w.ink().getMinX()>18.5&&w.ink().getMaxX()<301.5&&w.ink().getMinY()>18&&w.ink().getMaxY()<149.5,w.text()+" in "+mode+" "+w.ink());
                for(int i=0;i<words.size();i++)for(int j=0;j<i;j++){
                    var both=words.get(i).ink().createIntersection(words.get(j).ink());check(both.getWidth()<1||both.getHeight()<1,words.get(i).text()+" on "+words.get(j).text());
                }
            }
        }
        Ui.activate(Ui.Mode.TR);
    }
    public static void main(String[] args) throws Exception {
        var desk=new Desk();var fresh=new HashSet<UUID>();var alone=List.of(person(ADA,"Ada",WORK));double[] stood={0};
        SwingUtilities.invokeAndWait(()->{room();check(word(paint(CardMotion.of(desk),alone,fresh),"Ada").alpha()<1,"The first friends arrive");});
        Thread.sleep(600);
        SwingUtilities.invokeAndWait(()->{
            var motion=CardMotion.of(desk);stood[0]=word(paint(motion,alone,fresh),"Ada").ink().getY();check(!motion.running(),"A quiet card moves");
            // Somebody else comes: the first one goes on from where the name is, the new one appears.
            fresh.add(MERT);var both=paint(motion,List.of(person(ADA,"Ada",BREAK),person(MERT,"Mert",WORK)),fresh);
            check(Math.abs(word(both,"Ada").ink().getY()-stood[0])<1.5&&motion.running(),"Ada jumps");
            check(word(both,"Mert").alpha()<.3&&fresh.isEmpty(),"Mert is there at once");
        });
        Thread.sleep(700);
        SwingUtilities.invokeAndWait(()->{
            var motion=CardMotion.of(desk);var both=paint(motion,List.of(person(ADA,"Ada",BREAK),person(MERT,"Mert",WORK)),fresh);
            check(!motion.running()&&word(both,"Ada").ink().getY()<stood[0]-10&&word(both,"Mert").alpha()==1,"They do not get to their places");
            Ink.reduced=true;
            try{check(word(paint(motion,alone,fresh),"Ada").ink().getY()>stood[0]-.6&&!motion.running(),"Motion although it is reduced");}finally{Ink.reduced=false;}
        });
        System.out.println("Nearby card · room for long names, one arrival, a friend more and a new state passed");
    }
}
