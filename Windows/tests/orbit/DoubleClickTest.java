package orbit;

import java.awt.*;
import java.awt.event.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import javax.swing.*;
import static java.awt.event.MouseEvent.*;
import static orbit.ToolsTest.check;

/** The second half of a double click never answers a question that the first half has opened,
 * never presses what moved under the pointer and never starts the same program again. */
public final class DoubleClickTest {
    private static final SelectionQueue QUEUE=new SelectionQueue(c->false);
    private static long now=1_000_000;
    private static Cards.Surface surface(JComponent view,String kind){
        var surface=new Cards.Surface(view,0);surface.setSize(Cards.size(kind));settle(surface);return surface;
    }
    private static void settle(Cards.Surface surface){Cards.layout(surface);Cards.layout(surface);}
    /** One click at a place of the card, whatever stands there at that moment. */
    private static void click(Cards.Surface surface,Point at,long when){
        for(int id:new int[]{MOUSE_PRESSED,MOUSE_RELEASED,MOUSE_CLICKED}){
            var hit=SwingUtilities.getDeepestComponentAt(surface,at.x,at.y);var local=SwingUtilities.convertPoint(surface,at,hit);
            // A list asks the desktop for its menu key at a press, the click that chooses comes later.
            try{QUEUE.dispatchEvent(new MouseEvent(hit,id,when+(id==MOUSE_PRESSED?0:20),id==MOUSE_PRESSED?InputEvent.BUTTON1_DOWN_MASK:0,local.x,local.y,at.x,at.y,1,false,BUTTON1));}
            catch(HeadlessException press){/* nothing was pressed */}
        }
        settle(surface);
    }
    private static void twice(Cards.Surface surface,Point at,int gap){now+=5000;click(surface,at,now);click(surface,at,now+20+gap);}
    private static Point middle(Cards.Surface surface,Component part){return SwingUtilities.convertPoint(part,part.getWidth()/2,part.getHeight()/2,surface);}
    private static JButton button(Container root,String words){return seen(root,JButton.class).stream().filter(b->words.equals(b.getText())||words.equals(b.getAccessibleContext().getAccessibleName())).findFirst().orElseThrow(()->new AssertionError("no "+words));}
    private static <T> List<T> seen(Container root,Class<T> type){
        var found=new ArrayList<T>();
        for(var child:root.getComponents())if(child.isVisible()){if(type.isInstance(child))found.add(type.cast(child));if(child instanceof Container box)found.addAll(seen(box,type));}
        return found;
    }
    private static void stopwatch(){
        for(int gap:new int[]{60,120,200,360}){
            var data=new Properties();data.setProperty("time.carried","61000");data.setProperty("time.laps","30000,60000");
            var view=TimeCards.create("stopwatch",data,()->{},false);var card=surface(view,"stopwatch");
            now+=5000;click(card,new Point(58,56),now);check("running".equals(data.getProperty("time.state")),"runs "+data);
            var reset=new Point(256,132);twice(card,reset,gap);
            check(CardSheet.open(card)&&data.containsKey("time.laps"),"the question waits after "+gap+" ms");
            // A click of its own answers.
            var yes=middle(card,button(card,"Sıfırla"));now+=5000;click(card,yes,now);check(!data.containsKey("time.laps"),"then it is answered");
            TimeCards.dispose(view);
        }
    }
    private static void pages(){
        var data=new Properties();data.setProperty("cups","3");data.setProperty("day",java.time.LocalDate.now().toString());
        var view=Cards.create("water",data,()->{},false);var card=surface(view,"water");
        for(String way:List.of("Vazgeç","Kaydet")){
            now+=5000;click(card,middle(card,button(card,"Hedef")),now);twice(card,middle(card,button(card,way)),120);
            check(!CardSheet.open(card)&&data.getProperty("cups").equals("3"),way+" changed the glasses to "+data.getProperty("cups"));
        }
        var more=middle(card,button(card,"+ Bardak"));twice(card,more,60);check(data.getProperty("cups").equals("5"),"two quick glasses are two "+data.getProperty("cups"));
        Cards.dispose("water",view);
        data=new Properties();view=Cards.create("world",data,()->{},false);card=surface(view,"world");
        twice(card,middle(card,seen(card,JButton.class).get(1)),120);check(CardSheet.open(view)&&data.isEmpty(),"no city was chosen "+data);
        now+=5000;var list=seen(card,JList.class).get(0);click(card,SwingUtilities.convertPoint(list,30,45,card),now);check(!CardSheet.open(view)&&data.containsKey("zone1"),"until it is clicked");
        Cards.dispose("world",view);
        // The entry of a menu is no part of the card, the question opens below it.
        view=Cards.create("note",new Properties(),()->{},false);card=surface(view,"note");
        for(var at:List.of(new Point(90,140),new Point(230,140))){
            var asked=new AtomicInteger();var menu=new JPanel();menu.setSize(400,400);var home=card;now+=5000;
            menu.addMouseListener(new MouseAdapter(){@Override public void mouseReleased(MouseEvent e){CardSheet.ask(home,"Kart kaldırılsın mı?","","Kaldır",asked::incrementAndGet);settle(home);}});
            for(int id:new int[]{MOUSE_PRESSED,MOUSE_RELEASED,MOUSE_CLICKED})
                QUEUE.dispatchEvent(new MouseEvent(menu,id,now,id==MOUSE_PRESSED?InputEvent.BUTTON1_DOWN_MASK:0,at.x,at.y,at.x,at.y,1,false,BUTTON1));
            click(card,at,now+120);check(asked.get()==0&&CardSheet.open(card),"the menu entry answered its own question");CardSheet.leave(card);settle(card);
        }
        Cards.dispose("note",view);
    }
    /** Quick fingers press two keys near the edge between them. Both are meant. */
    private static void neighbours(){
        var view=Cards.create("calculator",new Properties(),()->{},false);var card=surface(view,"calculator");
        var four=button(card,"4");var one=button(card,"1");var field=seen(card,JTextField.class).get(0);
        var low=SwingUtilities.convertPoint(four,four.getWidth()/2,four.getHeight()-5,card);var high=SwingUtilities.convertPoint(one,one.getWidth()/2,5,card);
        check(low.distance(high)<=16,"the keys are close "+low.distance(high));
        for(int gap:new int[]{60,200,360}){
            field.setText("");now+=5000;click(card,low,now);click(card,high,now+20+gap);
            check(field.getText().equals("41"),"4 and 1 after "+gap+" ms are "+field.getText());
        }
        Cards.dispose("calculator",view);
    }
    private static void rows(){
        for(String kind:List.of("tasks","reading","files","budget")){
            var data=new Properties();String prefix=kind.equals("budget")?"m."+java.time.YearMonth.now()+".":"item.";
            for(int i=0;i<5;i++)data.setProperty(prefix+i,switch(kind){case "tasks"->"0Görev "+i;case "reading"->"https://example.org/"+i;case "budget"->(i+1)+" Kayıt";default->"C:\\Dosya "+i+".txt";});
            data.setProperty(prefix+"size","5");
            var view=Cards.create(kind,data,()->{},false);var card=surface(view,kind);
            var signs=seen(card,JButton.class).stream().filter(b->List.of("Listeden kaldır","Raftan kaldır").contains(b.getAccessibleContext().getAccessibleName())).toList();
            twice(card,middle(card,signs.get(1)),120);check(data.getProperty(prefix+"size").equals("4"),kind+" lost "+(5-Integer.parseInt(data.getProperty(prefix+"size"))));
            Cards.dispose(kind,view);
        }
    }
    private static void session(){
        var data=new Properties();data.setProperty("item.0","0Ders");data.setProperty("item.size","1");
        var view=new Tools.Card("tasks",data,()->{},false);long[] time={System.currentTimeMillis()};
        var list=new TaskList(view,()->time[0]);var card=surface(view,"tasks");
        list.choose(0);list.start();for(int i=0;i<60;i++){time[0]+=1000;list.focus.observe();}settle(card);
        twice(card,middle(card,button(card,"Bitir")),120);
        check(list.focus.stage()==TaskFocus.Stage.CONFIRM,"the round ended without an answer "+list.focus.stage());view.dispose();
    }
    /** Windows takes a moment to start something, the second click comes after that. */
    private static void starts(String kind,Path file)throws Exception{
        var started=new AtomicInteger();Tools.start=(what,folder)->started.incrementAndGet();
        var data=new Properties();data.setProperty("item.0",file.toString());data.setProperty("item.size","1");
        var card=new Tools.Card[1];
        EventQueue.invokeAndWait(()->card[0]=(Tools.Card)Tools.create(kind,data,()->{},false));
        for(int i=0;i<2;i++){
            EventQueue.invokeAndWait(()->seen(card[0],JButton.class).stream().filter(b->file.toString().equals(b.getToolTipText()==null?"":b.getToolTipText().strip())).findFirst().orElseThrow().doClick(0));
            boolean[] busy={true};while(busy[0]){Thread.sleep(5);EventQueue.invokeAndWait(()->busy[0]=card[0].busy());}
        }
        check(started.get()==1,kind+" started "+started.get()+" times");EventQueue.invokeAndWait(()->Tools.dispose(card[0]));
    }
    public static void main(String[] args)throws Exception{
        Path home=Files.createTempDirectory("orbit-click-");var real=Tools.start;
        try{SwingUtilities.invokeAndWait(()->{Ui.activate(Ui.Mode.TR);TimeCards.initialize(home);stopwatch();pages();neighbours();rows();session();});
            starts("apps",Files.writeString(home.resolve("Bir.lnk"),"x"));starts("files",Files.writeString(home.resolve("Bir.pdf"),"x"));}
        finally{Tools.start=real;try(var all=Files.walk(home)){for(var path:all.sorted(Comparator.reverseOrder()).toList())Files.delete(path);}}
        System.out.println("Double clicks · questions, pages, two keys, moved rows, a round and two starts passed");System.exit(0);
    }
}
