package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** Placed views, not catalogue samples. Never start a media channel, native
 * chooser, real metrics watcher or network service. All data lives in tmp. */
public final class LiveResultTest {
    private static int controls;
    private static void buttons(Container parent,String key){
        for(var child:parent.getComponents()){
            if(!child.isVisible())continue;
            if(child instanceof AbstractButton b&&b.getWidth()>0&&b.getHeight()>0){
                check(b.getWidth()>=28&&b.getHeight()>=28,key+" small: "+b.getText()+" "+b.getSize());
                controls++;
            }
            if(child instanceof Container c)buttons(c,key);
        }
    }
    private static void desktop(){
        check(Ink.catalog.size()==48&&new HashSet<>(Ink.catalog).size()==48,"inventory");
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            for(String key:Ink.catalog){
                var state=new Properties();
                var view=Cards.create(key,state,()->{throw new AssertionError("implicit write "+key);},false);
                var face=new Cards.Surface(view,0);
                try{
                    face.setSize(Cards.size(key));Cards.layout(face);Cards.layout(face);
                    check(Ink.active(view)==Ink.pick(key),"wrong face "+key);
                    buttons(face,key);
                    for(int style=0;style<3;style++){
                        face.style=style;
                        double scale=new double[]{1.25,1.5,2}[style];
                        var img=new BufferedImage((int)(face.getWidth()*scale),(int)(face.getHeight()*scale),BufferedImage.TYPE_INT_ARGB);
                        var g=img.createGraphics();g.scale(scale,scale);face.printAll(g);g.dispose();
                        for(int x:new int[]{0,img.getWidth()-3})for(int y:new int[]{0,img.getHeight()-3})
                            check((img.getRGB(x,y)>>>24)==0,"corner "+key);
                        check((img.getRGB(img.getWidth()/2,img.getHeight()/2)>>>24)>150,"empty "+key);
                    }
                    check(state.isEmpty(),"fixture leak "+key);
                }finally{Cards.dispose(key,view);}
            }
        }
        Ui.activate(Ui.Mode.TR);
    }
    private static void sequence(){
        var deck=new DeckPulse();
        var ids=List.of(1,2,3);deck.visible(ids,-1,0,false);
        check(DeckPulse.LENGTH>=800&&DeckPulse.LENGTH<=1200,"bounded appearance");
        for(int time=0;time<1800;time+=16)deck.update(time);
        deck.visible(ids,2,2400,false);
        check(deck.update(2400)==0&&deck.update(8500)==0&&deck.update(125000)==0,"no hover or idle replay");
        deck.visible(List.of(),-1,125010,false);check(deck.count()==0,"off screen");
    }
    private static void motion(){
        check(ResultMotion.DURATION>=140_000_000&&ResultMotion.DURATION<=220_000_000,"result duration");
        double prior=0;
        for(int step=0;step<=20;step++){
            double next=ResultMotion.ease(ResultMotion.DURATION*step/20);
            check(prior<=next&&next<=1,"monotonic");
            check(ResultMotion.between(-1,.85,next)==.85&&ResultMotion.between(.7,-1,next)==-1,"missing is not zero");
            prior=next;
        }
        check(prior==1&&ResultMotion.between(.25,.75,.5)==.5,"adjacent values");
        var control=new JPanel(){public boolean isShowing(){return isVisible();}};
        var motion=ResultMotion.of(control);
        motion.start();check(motion.running(),"visible active");
        control.setVisible(false);motion.start();check(!motion.running()&&motion.fraction()==1,"hidden");
        control.setVisible(true);Ink.reduced=true;
        try{motion.start();check(!motion.running()&&motion.fraction()==1,"reduced");}
        finally{Ink.reduced=false;}
        TimeCards.privacy(true);
        try{motion.start();check(!motion.running(),"private");}finally{TimeCards.privacy(false);}
        motion.start();ResultMotion.dispose(control);motion.start();check(!motion.running(),"discarded");
    }
    private static MouseEvent press(JComponent view,int x,int y){
        return new MouseEvent(view,MouseEvent.MOUSE_PRESSED,1,0,x,y,1,false,MouseEvent.BUTTON1);
    }
    private static void periodLimits(){
        var days=new ArrayList<Rhythm.Day>();
        for(int i=0;i<7;i++)days.add(new Rhythm.Day(LocalDate.of(2026,12,22+i),true,i==2?58000:2000,List.of()));
        var week=new Rhythm.Week(Rhythm.Status.READY,ZoneOffset.UTC,LocalDate.of(2026,12,28),List.copyOf(days));
        check(RhythmPlot.scale(week,0)==120_000,"a round value above the tallest day");
        check(RhythmPlot.scale(week,25)==1_800_000,"a higher goal remains visible");
        Ui.activate(Ui.Mode.TR);
        check(ToolTime.countdownText(86399).equals("23:59:59"),"under day TR");
        check(ToolTime.countdownText(86400).startsWith("1 gün"),"day TR");
        Ui.activate(Ui.Mode.EN);
        check(ToolTime.countdownText(86399).equals("23:59:59"),"under day EN");
        check(ToolTime.countdownText(86400).startsWith("1 day  "),"one day EN");
        check(ToolTime.countdownText(172800).startsWith("2 days  "),"days EN");
        Ui.activate(Ui.Mode.TR);
    }
    private static void actions(){
        for(String key:List.of("ink.timer","ink.pomodoro","timer","pomodoro","stopwatch")){
            var p=new Properties();
            var card=Cards.create(key,p,()->{},false);card.setSize(Cards.size(key));
            try{
                var controls=card.getAccessibleContext().getAccessibleAction();
                check(controls!=null&&controls.getAccessibleActionCount()>=4,"actions "+key);
                check(controls.getAccessibleActionDescription(0).contains("Başlat"),"primary "+key);
                check(!CardGestures.blocksMove(press(card,5,83)),"margin "+key);
                check(CardGestures.blocksMove(press(card,60,Ink.pick(key)?138:60)),"protected press "+key);
                check(controls.doAccessibleAction(0)&&"running".equals(p.getProperty("time.state")),"start "+key);
                check(controls.doAccessibleAction(0)&&!"running".equals(p.getProperty("time.state")),"pause "+key);
            }finally{Cards.dispose(key,card);}
        }
        var music=new MediaCard(false,()->{throw new AssertionError("unexpected media request");});
        try{
            check(music.getAccessibleContext().getAccessibleAction().getAccessibleActionDescription(0).equals("Bağlan"),"media primary");
            check(music.getActionForKeyStroke(KeyStroke.getKeyStroke("ENTER"))!=null,"keyboard");
        }finally{MediaCard.dispose(music);}
        var weather=(Tools.Card)Cards.create("weather",new Properties(),()->{},false);
        var strip=new ForecastStrip(weather,ForecastStrip.examples());strip.setSize(177,71);
        var before=strip.getAccessibleContext().getAccessibleName();
        strip.getActionForKeyStroke(KeyStroke.getKeyStroke("RIGHT")).actionPerformed(new ActionEvent(strip,1,""));
        check(strip.selected()==1&&!before.equals(strip.getAccessibleContext().getAccessibleName()),"selected hour");
        check(CardGestures.blocksMove(press(strip,18,35)),"forecast owns drag");
        Cards.dispose("weather",weather);
    }
    private static double luminance(Color color){
        double sum=0;
        for(int i=0;i<3;i++){
            double x=new int[]{color.getRed(),color.getGreen(),color.getBlue()}[i]/255.;
            sum+=new double[]{.2126,.7152,.0722}[i]*(x<=.04045?x/12.92:Math.pow((x+.055)/1.055,2.4));
        }
        return sum;
    }
    private static void contrast(){
        var surface=new Cards.Surface(Tools.panel(new BorderLayout()),0);surface.setSize(320,168);
        double minimum=Double.MAX_VALUE;
        for(int style=0;style<3;style++)for(var background:List.of(Color.WHITE,Color.BLACK)){
            surface.style=style;var img=new BufferedImage(320,168,BufferedImage.TYPE_INT_RGB);
            var g=img.createGraphics();g.setColor(background);g.fillRect(0,0,320,168);surface.printAll(g);g.dispose();
            for(int x:new int[]{30,160,290})for(int y:new int[]{20,84,148}){
                double base=luminance(new Color(img.getRGB(x,y)));
                for(var ink:List.of(CardStyle.SUB,CardStyle.BLUE,CardStyle.FG,CardStyle.MINT,CardStyle.GOLD,CardStyle.ROSE,CardLook.FAINT,CardLook.TRACE)){
                    minimum=Math.min(minimum,(luminance(ink)+.05)/(base+.05));
                }
            }
        }
        check(minimum>=4.5,"contrast "+minimum);
        System.out.printf(Locale.ROOT,"Live surfaces · lowest sampled text contrast %.2f:1%n",minimum);
    }
    private static boolean has(Container p,String text){
        for(var item:p.getComponents()){
            if(item instanceof JLabel l&&l.getText().equals(text))return true;
            if(item instanceof Container c&&has(c,text))return true;
        }
        return false;
    }
    private static void receipt(Path dir)throws Exception{
        var board=new Board(dir);
        var item=Ink.item("note",new Point());
        board.items.add(item);
        Tools.Card[] host={null};
        List<Boolean> receipts=new ArrayList<>();
        try(board;var writer=new Orbit.Writer(board,()->{},(snapshot,ok)->{
            check(SwingUtilities.isEventDispatchThread(),"receipt outside EDT");
            receipts.add(ok);host[0].written(snapshot,item.id,ok);
        })){
            SwingUtilities.invokeAndWait(()->{
                host[0]=(Tools.Card)Cards.create("note",item.content,()->{},false);
                var field=ToolsTest.find(host[0],JTextArea.class,null);
                field.setText("bir");var stale=board.snapshot();field.setText("iki");
                host[0].written(stale,item.id,true);
                check(!has(host[0],"Kaydedildi"),"early acknowledgement");
                writer.schedule(board.snapshot());
            });
            writer.finishPending();
            SwingUtilities.invokeAndWait(()->{
                check(has(host[0],"Kaydedildi"),"missing receipt");
                ToolsTest.find(host[0],JTextArea.class,null).setText("üç");
                check(!has(host[0],"Kaydedildi"),"stale acknowledgement");
            });
            board.close();writer.schedule(board.snapshot());
            try{writer.finishPending();throw new AssertionError("closed board accepted write");}
            catch(java.util.concurrent.ExecutionException expected){}
            SwingUtilities.invokeAndWait(()->{
                check(has(host[0],"Kaydedilemedi")&&item.content.getProperty("text").equals("üç"),"edit retained");
                check(receipts.equals(List.of(true,false)),"receipt count");
                Cards.dispose("note",host[0]);
            });
        }
        try(var read=new Board(dir)){check(read.items.get(0).content.getProperty("text").equals("iki"),"previous file retained");}
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("orbit-live-");
        try{
            TimeCards.initialize(root);
            SwingUtilities.invokeAndWait(()->{sequence();motion();desktop();contrast();periodLimits();actions();});
            receipt(root);
        }finally{
            try(var files=Files.walk(root)){for(var f:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(f);}
        }
        System.out.println("Live results · 48 placed cards × TR/EN × 3 surfaces, "+controls+" controls, selection, motion, save and failure passed");
    }
}
