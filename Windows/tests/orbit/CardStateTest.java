package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.image.BufferedImage;
import java.time.*;
import java.util.*;
import java.util.List;
import java.util.function.Consumer;
import javax.swing.*;
import static orbit.ToolsTest.*;

/** What a card says and keeps while days, zones, sensors and the keyboard change around it. */
public final class CardStateTest {
    private static final ZoneId HOME=ZoneId.of("Europe/Istanbul");
    private static void at(String local){Tools.time=Clock.fixed(LocalDateTime.parse(local).atZone(HOME).toInstant(),HOME);}
    private static Tools.Card card(String kind,String... data){
        var state=new Properties();for(int i=0;i<data.length;i+=2)state.setProperty(data[i],data[i+1]);
        var card=(Tools.Card)Tools.create(kind,state,()->{},false);card.setSize(Tools.size(kind));Cards.layout(card);Cards.layout(card);return card;
    }
    private static List<WordRecorder.Word> words(JComponent card){
        var g=new BufferedImage(card.getWidth(),card.getHeight(),BufferedImage.TYPE_INT_ARGB).createGraphics();
        var recorder=new WordRecorder(g);card.printAll(recorder);g.dispose();return recorder.words;
    }
    /** The digits of a number are drawn one after the other. */
    private static boolean shows(JComponent card,String text){
        var line=new StringBuilder();for(var w:words(card))line.append(w.text().length()>1?"\n"+w.text()+"\n":w.text());
        return line.indexOf(text)>=0;
    }
    private static void key(JComponent owner,String stroke){
        for(int when:new int[]{JComponent.WHEN_FOCUSED,JComponent.WHEN_ANCESTOR_OF_FOCUSED_COMPONENT}){
            var name=owner.getInputMap(when).get(KeyStroke.getKeyStroke(stroke));if(name==null)continue;
            owner.getActionMap().get(name).actionPerformed(new ActionEvent(owner,ActionEvent.ACTION_PERFORMED,""));return;
        }
        throw new AssertionError("no key "+stroke);
    }
    private static void calendar(){
        at("2026-02-27T10:00:00");var card=card("calendar");
        for(String[] step:new String[][]{{"RIGHT","28 Şubat"},{"RIGHT","1 Mart"},{"DOWN","8 Mart"},{"UP","1 Mart"},{"LEFT","28 Şubat"}}){key(card,step[0]);Cards.layout(card);check(shows(card,step[1]),step[0]+" goes to "+step[1]);}
        // The way back is there on every other day, and the arrows stay where they are.
        var before=find(card,JButton.class,"Önceki ay");var after=find(card,JButton.class,"Sonraki ay");var back=find(card,JButton.class,"Bugüne dön");
        var place=places(card,before,after);check(back.isVisible(),"a way back");
        for(int i=0;i<12;i++){(i<7?before:after).doClick(0);Cards.layout(card);check(places(card,before,after).equals(place),"the arrows moved "+i);check(CardWordsTest.look("calendar","used",new Cards.Surface(card,0)).faults().isEmpty(),"words "+i);}
        back.doClick(0);Cards.layout(card);check(!back.isVisible()&&shows(card,"27 Şubat")&&places(card,before,after).equals(place),"back on today");
        Tools.dispose(card);
    }
    private static List<Point> places(JComponent card,JComponent... parts){return Arrays.stream(parts).map(part->SwingUtilities.convertPoint(part,0,0,card)).toList();}
    private static void moon(){
        at("2027-01-05T23:59:59");var card=card("moon");
        var next=find(card,JButton.class,"Sonraki gün");var back=find(card,JButton.class,"Bugüne dön");check(!back.isVisible(),"no way back on today");
        var place=places(card,next);next.doClick(0);next.doClick(0);
        check(shows(card,"7 Oca")&&back.isVisible()&&places(card,next).equals(place),"two days on");at("2027-01-06T00:00:01");check(shows(card,"7 Oca"),"midnight moved the chosen day "+words(card));
        check(card.getAccessibleContext().getAccessibleName().contains("7 Ocak Perşembe"),"the whole date in words");
        back.doClick(0);check(shows(card,"6 Oca")&&!back.isVisible(),"today");at("2027-01-07T08:00:00");check(shows(card,"7 Oca"),"without a choice it follows the calendar");Tools.dispose(card);
    }
    private static double left(Tools.Card card){return words(card).stream().filter(w->w.font().getSize()>30).mapToDouble(w->w.ink().getCenterX()).min().orElseThrow();}
    private static void clocks(){
        at("2026-12-31T23:47:00");
        for(String kind:List.of("clock","digital","flip","word")){
            var card=card(kind);String said=card.getAccessibleContext().getAccessibleName();
            check(said.contains("23:47")&&said.contains("31 Aralık"),kind+" says "+said);Tools.dispose(card);
        }
        var card=card("digital");double place=left(card);
        for(int second=0;second<60;second++){at("2026-12-31T23:47:%02d".formatted(second));check(Math.abs(left(card)-place)<.01,"the time stands still at "+second);}
        var g=new BufferedImage(9,9,BufferedImage.TYPE_INT_ARGB).createGraphics();check(ToolTime.steady(g,"",0,0,true)==0,"an empty beginning");Tools.dispose(card);
    }
    private static void scenes(){
        var stars=card("stars");var motion=ToolVisual.motion(stars);
        try{Thread.sleep(40);}catch(InterruptedException e){throw new AssertionError(e);}
        check(motion.advancing&&motion.time()==0,"stars moved while nobody could see them "+motion.time());Tools.dispose(stars);
        var breath=card("breathe");var exercise=ToolVisual.motion(breath);var button=find(breath,JButton.class,"Başlat");button.doClick(0);
        for(double[] step:new double[][]{{1,4},{5,6}}){
            exercise.say(step[0]);String said=(step[0]<4?"Al":"Ver")+" "+(int)step[1]+" sn";
            check(breath.getAccessibleContext().getAccessibleName().contains(said)&&button.getAccessibleContext().getAccessibleName().equals("Bitir, "+said),"the breath in words "+button.getAccessibleContext().getAccessibleName());
        }
        button.doClick(0);exercise.say(0);check(button.getAccessibleContext().getAccessibleName().equals("Başlat"),"quiet again");Tools.dispose(breath);
    }
    private static void heat(){
        long now=System.currentTimeMillis();HeatHub.shared.accept(new HeatHub.Reading(56,87,0,41,-1),now);
        var card=card("heat");
        for(String[] turn:new String[][]{{"Sistem sensörü","41","Sistem"},{"Grafik işlemci","56","Grafik"}}){
            find(card,JButton.class,turn[2]).doClick(0);String said=card.getAccessibleContext().getAccessibleName();
            check(said.startsWith(turn[0]+" "+turn[1])&&shows(card,turn[0])&&shows(card,turn[1]),"the name and the number of one sensor "+said);
        }
        Tools.dispose(card);
        var rows=List.of(new HeatHub.Sample(now,HeatHub.shared.latest()));
        check(HeatCard.old(rows,false,now+5000)==null&&HeatCard.old(List.of(),true,now)==null,"a present reading");
        check(HeatCard.old(rows,false,now+60_000).startsWith("Son ölçüm ")&&HeatCard.old(rows,true,now).contains("tıkla"),"an old reading says so");
    }
    private static void counters(){
        double[] given={0,.4,.3,.05,.6};int[] asked={0,0};long[] clock={5};var load=new ToolVisual.Load();
        java.util.function.DoubleSupplier read=()->load.read(()->given[asked[0]++],()->clock[0],()->asked[1]++);
        check(read.getAsDouble()==.4&&asked[1]==1,"the first answer covers no time");clock[0]+=1_500_000_000L;check(read.getAsDouble()==.3&&asked[1]==1,"then every answer counts");
        clock[0]+=60_000_000_000L;check(read.getAsDouble()==.6&&asked[1]==2,"an answer about the whole pause is left out");
        var image=new BufferedImage(280,128,BufferedImage.TYPE_INT_ARGB);
        for(boolean attempted:new boolean[]{false,true}){
            var g=new WordRecorder(image.createGraphics());MeterCard.paint(g,280,128,CardMotion.of(new JPanel()).frame(true),"both","Disk",new double[]{.4,-1,-1,-1,-1,-1,-1,0},ToolVisual.history(false,-1),0,attempted);
            check(g.words.stream().anyMatch(w->w.text().contains(attempted?"Ölçüm alınamadı":"Ölçüm bekleniyor")),"missing memory is explained");
        }
    }
    /** Whole places would put some of the memory cells side by side without a gap. */
    private static void rhythm(){
        for(double scale:new double[]{1,1.25,1.5,2.2}){
            int w=(int)(280*scale),y=(int)(106*scale);var image=new BufferedImage(w,(int)(128*scale),BufferedImage.TYPE_INT_ARGB);
            var g=image.createGraphics();Cards.quality(g);g.scale(scale,scale);MeterCard.paint(g,280,128,CardMotion.of(new JPanel()).frame(true),"ram","Disk",new double[]{.4,1,-1,16,16,-1,-1,0},ToolVisual.history(false,-1),0,true);g.dispose();
            // The light between two marks, wherever it falls on the pixels.
            double least=9,most=0,light=0;int marks=0;
            for(int x=0;x<w;x++){
                double ink=(image.getRGB(x,y)>>>24)/255.,before=x==0?0:(image.getRGB(x-1,y)>>>24)/255.;
                if(ink>=.999){if(before<.999&&marks++>0){least=Math.min(least,light);most=Math.max(most,light);}light=0;}else light+=1-ink;
            }
            check(marks==MeterCard.CELLS&&most-least<.35*scale,"memory cells at "+scale+": "+marks+" with "+least+" to "+most+" between them");
        }
    }
    private static void controls(){
        int[] pressed={0};var button=Tools.button("Ders",()->pressed[0]++);
        key(button,"ENTER");check(pressed[0]==0&&button.getModel().isArmed(),"Enter holds the button down");key(button,"released ENTER");check(pressed[0]==1,"and presses it once");
        key(button,"released ENTER");check(pressed[0]==1,"a key that was pressed elsewhere does nothing");
    }
    private static void rules(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var count=card("words");var foot=(JLabel)((BorderLayout)count.getLayout()).getLayoutComponent(BorderLayout.SOUTH);
            check(foot.getToolTipText().contains("Unicode")&&!String.valueOf(foot.getAccessibleContext().getAccessibleName()).contains("Unicode"),"the rule of the count "+mode);Tools.dispose(count);
        }
        Ui.activate(Ui.Mode.TR);
        for(boolean active:new boolean[]{false,true}){
            var model=new TimeModel("pomodoro",new Properties(),new TimeHistory(null));if(active)model.toggle(System.currentTimeMillis());
            var editor=new TimeEditor(model,0,0,()->{},()->{});find(editor,JButton.class,"Mola").doClick(0);editor.setSize(320,168);Cards.layout(editor);
            check(shows(editor,active?"Bu bölüm başlayınca geçerli olur":"Dakika veya dk:sn"),"when a change counts "+active);editor.close();
        }
    }
    /** The computer stands in another country after a journey. The property is what Java finds out at its start. */
    private static void zone(){
        var before=TimeZone.getDefault();Tools.time=Clock.systemDefaultZone();
        var other=TimeZone.getTimeZone(before.getID().equals("Asia/Tokyo")?"Asia/Dubai":"Asia/Tokyo");
        try{
            check(!Ui.zone(),"nothing changed");TimeZone.setDefault(other);System.setProperty("user.timezone",other.getID());Tools.time=Clock.systemDefaultZone();
            check(Ui.zone()&&TimeZone.getDefault().hasSameRules(before)&&Tools.time.getZone().equals(ZoneId.systemDefault()),"the zone of the computer counts again "+Tools.time);
            at("2026-12-31T10:00:00");var fixed=Tools.time;TimeZone.setDefault(other);Ui.zone();check(Tools.time==fixed,"a clock of its own stays");
        }finally{TimeZone.setDefault(before);}
    }
    public static void main(String[] args)throws Exception{
        SwingUtilities.invokeAndWait(()->{
            Ui.activate(Ui.Mode.TR);
            try{calendar();moon();clocks();scenes();heat();counters();rhythm();controls();rules();zone();}finally{Tools.time=Clock.systemDefaultZone();}
        });
        System.out.println("Card states · arrows over a month, midnight, spoken clocks, steady digits, resting scenes, old sensors, first counters, Enter, rules in words, another zone passed");
    }
}
