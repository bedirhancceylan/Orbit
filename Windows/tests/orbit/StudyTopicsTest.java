package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.font.FontRenderContext;
import java.awt.geom.AffineTransform;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import java.util.stream.LongStream;
import javax.swing.*;
import javax.swing.plaf.basic.BasicHTML;

/** What study time is for, its colours, the topic row, its editor and the daily list.
 * Synthetic intervals in a temporary folder only. */
public final class StudyTopicsTest {
    private static int checks;
    private static final ZoneId Z=ZoneId.of("Europe/Istanbul");
    private static final LocalDate TODAY=LocalDate.of(2026,12,29);
    private static final long MIN=60_000L,DAY=86_400_000L;
    private static final int[] HUES={0xffab6c,0x894ac2,0x29f1b9,0xe95cb6,0xffea48,0xd20143,0x45a66f,0xd16f02};
    private static final String LONG="Olasılık ve istatistik bitirme projesi hazırlığı, dördüncü bölüm";
    private static void check(boolean test,String why){checks++;if(!test)throw new AssertionError(why);}
    private static void same(Object expected,Object seen,String why){check(Objects.equals(expected,seen),why+": "+seen+" instead of "+expected);}
    private static long at(int offset,int hour,int minute){return TODAY.plusDays(offset).atTime(hour,minute).atZone(Z).toInstant().toEpochMilli();}
    private static Rhythm.Span span(long from,long to,String topic){return new Rhythm.Span(from,to,topic);}
    private static void log(TimeHistory history,long from,long minutes,String topic){
        history.save(new TimeHistory.Entry(UUID.randomUUID().toString(),from,from+minutes*MIN,topic));
    }
    private static String order(List<StudyTopics.Piece> pieces){
        return String.join(" ",pieces.stream().map(p->StudyTopics.title(p.topic())+"="+p.net()).toList());
    }

    private static void names(){
        same("CS 301",StudyTopics.named("  CS \t  301 "),"outer and inner space");
        same(StudyTopics.key("CS 301"),StudyTopics.key("cs 301"),"capital letters");
        for(String pair:List.of("Fizik|FİZİK","Sınıf|SINIF","ÇAĞ|çağ","I\u0307ş|iş"))
            same(StudyTopics.key(pair.split("\\|")[0]),StudyTopics.key(pair.split("\\|")[1]),"capital letters "+pair);
        for(String pair:List.of("CS 301|CS301","CS 301|CS-301","CS 301|CS 301.","Ça|Ca","CS 301|CS 310"))
            check(!StudyTopics.key(pair.split("\\|")[0]).equals(StudyTopics.key(pair.split("\\|")[1])),"two topics "+pair);
        for(String none:List.of("","  \t ","Odak","ODAK"," odak ","Focus","Nova","Boşluğum","BOŞLUĞUM","Focus Window","focus  window","Serbest odak",
                "Free focus","Sınıflandırılmamış","SINIFLANDIRILMAMIŞ","Unclassified"))check(StudyTopics.named(none)==null,"no topic: "+none);
        for(String own:List.of("Odak 2","Novalar","Focused","Boşluk"))same(own,StudyTopics.named(own),"a topic of its own");
        same("Sınıflandırılmamış",StudyTopics.title(null),"name of unclassified time");
        var recent=List.of("CS 310","CS301","Fizik","cs 301");
        same(List.of("CS 310","CS301","Fizik"),StudyTopics.suggestions(recent,"CS 301","CS 301"),"the current topic is left out");
        same(List.of("CS301","cs 301"),StudyTopics.suggestions(recent,"301",null),"contains");
        same(List.of("Fizik"),StudyTopics.suggestions(recent,"İZİ",null),"without case");
        same(List.of(),StudyTopics.suggestions(recent,"kimya",null),"nothing fits");
    }

    private static void pieces(){
        same("CS 301=60 CS 310=30 CS 301=45",order(StudyTopics.pieces(List.of(span(200,245,"CS 301"),span(0,60,"CS 301"),span(100,130,"CS 310")),0,1000)),"301, 310, 301");
        same("CS 301=60 CS301=30",order(StudyTopics.pieces(List.of(span(0,60,"CS 301"),span(60,90,"CS301")),0,1000)),"one space makes a topic");
        same("CS 301=90",order(StudyTopics.pieces(List.of(span(0,60,"CS 301"),span(70,100," cs  301 ")),0,1000)),"equal neighbours join over a pause");
        same("Sınıflandırılmamış=20 A=10 Sınıflandırılmamış=30",
            order(StudyTopics.pieces(List.of(span(0,10,"Odak"),span(10,20,""),span(20,30,"A"),span(30,60,"Nova")),0,1000)),"unclassified");
        same("A=50 B=20",order(StudyTopics.pieces(List.of(span(0,50,"A"),span(30,70,"B")),0,1000)),"the earlier one wins");
        same("A=50",order(StudyTopics.pieces(List.of(span(0,50,"A"),span(10,40,"B")),0,1000)),"nothing left of the inner one");
        same("A=40 B=20",order(StudyTopics.pieces(List.of(span(0,50,"A"),span(50,90,"B")),10,70)),"both ends are cut");
        same("A=60",order(StudyTopics.pieces(List.of(span(0,30,"B"),span(0,60,"A")),0,1000)),"a common start goes to the first name");
        same("Sınıflandırılmamış=30 A=30",order(StudyTopics.pieces(List.of(span(0,60,"A"),span(0,30,"Nova")),0,1000)),"a common start without a name");
        var joined=StudyTopics.pieces(List.of(span(5,10,"A"),span(20,30,"a")),0,1000).get(0);
        check(joined.from()==5&&joined.to()==30&&joined.net()==15&&joined.topic().equals("A"),"hours and spelling of a joined piece");
        // Every moment belongs to the first interval that covers it.
        var random=new Random(301);
        for(int round=0;round<400;round++){
            var spans=new ArrayList<Rhythm.Span>();
            for(int i=random.nextInt(7);i>=0;i--){int from=random.nextInt(80);spans.add(span(from,from+1+random.nextInt(30),List.of("A","B","b ","","C").get(random.nextInt(5))));}
            var sorted=new ArrayList<>(spans);
            sorted.sort(Comparator.comparingLong(Rhythm.Span::from).thenComparing(s->Objects.requireNonNullElse(StudyTopics.named(s.topic()),""))
                .thenComparingLong(Rhythm.Span::to));
            var expected=new ArrayList<String>();int covered=0;
            for(int moment=10;moment<90;moment++)for(var s:sorted)if(s.from()<=moment&&moment<s.to()){
                covered++;String id=StudyTopics.id(StudyTopics.named(s.topic()));
                if(expected.isEmpty()||!expected.get(expected.size()-1).equals(id))expected.add(id);
                break;
            }
            var pieces=StudyTopics.pieces(spans,10,90);
            same(expected,pieces.stream().map(p->StudyTopics.id(p.topic())).toList(),"order "+spans);
            check(pieces.stream().mapToLong(StudyTopics.Piece::net).sum()==covered,"net "+spans);
        }
        var shares=StudyTopics.shares(StudyTopics.pieces(List.of(span(0,10,"CS 301"),span(10,15,""),span(15,30,"cs 301"),span(30,31,"CS301")),0,100));
        same("[Share[topic=CS 301, net=25], Share[topic=null, net=5], Share[topic=CS301, net=1]]",shares.toString(),"one row per topic");
    }

    private static void days(Path home)throws Exception{
        var history=new TimeHistory(home);
        log(history,at(-1,9,0),60,"CS 301");log(history,at(-1,10,30),30,"CS 310");log(history,at(-1,13,0),45,"cs 301");
        log(history,at(-1,23,50),20,"Gece");log(history,at(0,8,0),30,"A");log(history,at(0,8,20),30,"B");
        byte[] file=Files.readAllBytes(home.resolve("focus-history.tsv"));
        long now=at(0,8,45);
        var week=Rhythm.week(history,List.of(),Z,now,false);
        same("CS 301="+60*MIN+" CS 310="+30*MIN+" cs 301="+45*MIN+" Gece="+10*MIN,order(week.days().get(5).pieces()),"the day in its order, cut at midnight");
        same("Gece="+10*MIN+" A="+30*MIN+" B="+15*MIN,order(week.today().pieces()),"after midnight, overlap once, cut now");
        for(int i=0;i<7;i++){
            var day=week.days().get(i);
            same(day.net(),day.pieces().stream().mapToLong(StudyTopics.Piece::net).sum(),"pieces are the net time");
            if(day.known())same(day,Rhythm.day(history,List.of(),Z,day.date(),now),"the list and the chart agree");
        }
        same(week.colors(),Rhythm.week(new TimeHistory(home),List.of(),Z,now,false).colors(),"same colours after a start");
        same(List.of("B","A","Gece","cs 301","CS 310"),history.recent(),"newest first, newest spelling");
        check(Arrays.equals(file,Files.readAllBytes(home.resolve("focus-history.tsv"))),"labels are only read");
    }

    private static StudyTopics.Palette palette(Object... rows){
        var spans=new ArrayList<Rhythm.Span>();
        for(int i=0;i<rows.length;i+=3)spans.add(span(((Number)rows[i]).longValue(),((Number)rows[i+1]).longValue(),(String)rows[i+2]));
        Collections.shuffle(spans,new Random(7));
        return new StudyTopics.Palette(spans);
    }
    private static Object[] crowd(int count,long length){
        var rows=new Object[count*3];
        for(int i=0;i<count;i++){rows[3*i]=i*DAY;rows[3*i+1]=i*DAY+length;rows[3*i+2]="T"+i;}
        return rows;
    }
    private static Object[] plus(Object[] rows,Object... more){
        var all=new ArrayList<>(Arrays.asList(rows));all.addAll(Arrays.asList(more));return all.toArray();
    }
    private static void colours(){
        var crowd=crowd(16,MIN);var full=palette(crowd);
        for(int i=0;i<16;i++)same(i,full.slot("T"+i),"places in the order of the first study");
        check(full.slot(null)==-1&&full.slot("t3")==3&&full.slot("T 3")==-1,"no topic, capital letters, a space");
        for(int count=1;count<16;count++)for(int i=0;i<count;i++)same(i,palette(crowd(count,MIN)).slot("T"+i),"new topics change nothing");
        same(-1,palette(0,MIN,"Odak",0,MIN,"Nova").slot("Odak"),"unclassified time takes no place");
        same(0,palette(0,MIN,"Odak",MIN,2*MIN,"A").slot("A"),"nor a colour of the first topic");
        // The seventeenth topic takes the place that rested longest, not the oldest one.
        var kept=plus(crowd,16*DAY,16*DAY+MIN,"T0",17*DAY,17*DAY+MIN,"New");
        var more=palette(kept);
        same(1,more.slot("New"),"longest rest");same(0,more.slot("T0"),"still studied");
        for(int i=2;i<16;i++)same(i,more.slot("T"+i),"the others keep their colour");
        // T1 lost its place and comes back to the one that rests longest by then.
        var back=palette(plus(kept,18*DAY,18*DAY+MIN,"T1"));
        same(2,back.slot("T1"),"a new place after its return");same(1,back.slot("New"),"the new owner stays");
        same(2,more.preview("T1",18*DAY),"the row shows that place before the start");
        same(3,more.preview("T3",18*DAY),"a topic with a place");same(-1,more.preview(null,18*DAY),"no topic");
        same(List.of(10L,15L),minutes(601,899),"25 minutes, not 24");
        same(List.of(1L,1L,1L),minutes(59,59,62),"three minutes in three parts");
        same(List.of(20L,5L),minutes(1200,300),"whole minutes stay");
        same(45_000L,StudyTopics.rounded(List.of(new StudyTopics.Share("A",45_000))).get(0).net(),"less than a minute stays");
        var parts=new Random(7);
        for(int run=0;run<500;run++){
            long[] seconds=parts.longs(1+parts.nextInt(9),0,5000).toArray();
            var shown=minutes(seconds);
            check(shown.stream().mapToLong(Long::longValue).sum()==LongStream.of(seconds).sum()/60,"labels add up to their sum");
        }
        long rest=60*DAY;
        same(0,palette(0,MIN,"A",MIN+rest,MIN+rest+1,"B").slot("B"),"rested for exactly 60 days");
        same(1,palette(0,MIN,"A",MIN+rest-1,MIN+rest,"B").slot("B"),"one millisecond less");
        same(1,palette(0,20*MIN,"A",MIN,2*MIN,"A",5*MIN+rest,6*MIN+rest,"B").slot("B"),"a short interval inside a longer one ends no rest");
        same(0,palette(0,MIN,"A",MIN+3*rest,MIN+3*rest+1,"A").slot("A"),"a long rest without a successor");
        var lost=palette(0,MIN,"A",MIN+rest,2*MIN+rest,"B",3*MIN+rest,4*MIN+rest,"A");
        check(lost.slot("B")==0&&lost.slot("A")==1,"B took the colour of A, and A returned");
        for(int slot=0;slot<16;slot++){
            same(HUES[slot%8],TopicInk.color(slot).getRGB()&0xffffff,"hue "+slot);
            same(slot>=8,TopicInk.framed(slot),"frame "+slot);
        }
        same(0x43b5ff,TopicInk.color(-1).getRGB()&0xffffff,"blue without a topic");
    }
    private static BufferedImage canvas(int w,int h){return new BufferedImage(w,h,BufferedImage.TYPE_INT_ARGB);}
    private static void near(int hue,int seen,int most,String why){
        for(int shift:new int[]{0,8,16})check(Math.abs((hue>>shift&255)-(seen>>shift&255))<=most,why+": "+Integer.toHexString(seen)+" instead of "+Integer.toHexString(hue));
        check(seen>>>24==255,why+" is solid");
    }
    private static void bars(){
        var parts=StudyTopics.pieces(List.of(span(0,40,"CS 301"),span(40,60,"CS 310"),span(60,100,"CS 301")),0,100);
        var colors=palette(0,40,"CS 301",40,60,"CS 310");
        var up=canvas(20,100);var g=up.createGraphics();TopicInk.bar(g,parts,colors,0,0,20,100);g.dispose();
        near(HUES[0],up.getRGB(10,81),9,"first at the ground");near(HUES[1],up.getRGB(10,51),9,"then 310");near(HUES[0],up.getRGB(10,21),9,"301 again on top");
        var along=canvas(100,20);g=along.createGraphics();TopicInk.strip(g,parts,colors,0,0,100,20);g.dispose();
        near(HUES[0],along.getRGB(20,10),9,"first at the left");near(HUES[1],along.getRGB(51,10),9,"then 310, left to right");near(HUES[0],along.getRGB(81,10),9,"301 again at the right");
        // At four times the size, 1.5 px are exactly six clear pixels.
        up=canvas(80,400);g=up.createGraphics();g.scale(4,4);TopicInk.bar(g,parts,colors,0,0,20,100);g.dispose();
        along=canvas(400,80);var wide=along.createGraphics();wide.scale(4,4);TopicInk.strip(wide,parts,colors,0,0,100,20);wide.dispose();
        for(int border:new int[]{160,240}){
            int clear=0,open=0;
            for(int i=border-20;i<border+20;i++){if(up.getRGB(40,i)>>>24==0)clear++;if(along.getRGB(i,40)>>>24==0)open++;}
            check(clear==6&&open==6,"1.5 px between the topics: "+clear/4.+" and "+open/4.);
        }
        along=canvas(100,20);g=along.createGraphics();TopicInk.strip(g,parts,colors,0,0,100,20);g.dispose();
        check(along.getRGB(0,0)>>>24<128&&along.getRGB(99,19)>>>24<128,"round ends");
        // Time without a topic: 98e2ff at the top of the bar, 43b5ff in its middle, 297ff5 at the ground.
        var blue=canvas(20,100);g=blue.createGraphics();TopicInk.bar(g,StudyTopics.pieces(List.of(span(0,100,"")),0,100),colors,0,0,20,100);g.dispose();
        near(0x98e2ff,blue.getRGB(10,0),3,"top");near(0x43b5ff,blue.getRGB(10,50),3,"middle");near(0x297ff5,blue.getRGB(10,99),3,"ground");
        var mixed=canvas(20,100);g=mixed.createGraphics();
        TopicInk.bar(g,StudyTopics.pieces(List.of(span(0,30,""),span(30,70,"CS 301"),span(70,100,"Odak")),0,100),colors,0,0,20,100);g.dispose();
        for(int y:new int[]{5,25,75,95})near(blue.getRGB(10,y),mixed.getRGB(10,y),1,"one blue over the whole bar at "+y);
        var frame=canvas(20,100);g=frame.createGraphics();
        TopicInk.bar(g,StudyTopics.pieces(List.of(span(0,100,"T8")),0,100),palette(crowd(16,MIN)),0,0,20,100);g.dispose();
        near(HUES[0],frame.getRGB(1,50),3,"frame of the ninth topic");
        check(Math.abs((frame.getRGB(10,50)>>>24)-77)<=2,"30 percent inside");
        // A moment that is thinner than a pixel must not stop the drawing.
        g=canvas(20,100).createGraphics();
        TopicInk.bar(g,StudyTopics.pieces(List.of(span(0,1,"A"),span(1,DAY,"B")),0,DAY),palette(0,1,"A",1,DAY,"B"),0,80,20,63);g.dispose();
    }

    /** Applies a change through the editor, as the card does. */
    private static void write(TimeModel clock,String topic,long now){
        var editor=new TimeEditor(clock,0,0,()->{},()->{});editor.subject();editor.topic.setText(topic);
        check(editor.commit(now),"accepted "+topic);editor.close();
    }
    private static void session(Path home)throws Exception{
        String[][] cases={{"","CS 301"},{"CS 301","CS 310"},{"CS 301","CS301"},{"CS 301",""},{"CS 301","Nova"}};
        long start=at(0,9,0);
        for(int i=0;i<cases.length;i++){
            Path folder=home.resolve("split"+i);
            var history=new TimeHistory(folder);var data=new Properties();data.setProperty("time.label",cases[i][0]);
            var clock=new TimeModel("pomodoro",data,history);clock.attach(start,false);clock.toggle(start);
            for(long t=start;t<=start+7*MIN;t+=1000)clock.observe(t,false);
            long change=start+7*MIN+345,deadline=clock.deadline(),left=clock.value(change);clock.observe(change,false);
            write(clock,cases[i][1],change);
            String name=String.join(" to ",cases[i]);
            check(clock.running()&&clock.deadline()==deadline&&clock.value(change)==left,"the countdown goes on, "+name);
            for(long t=change;t<=start+12*MIN;t+=1000)clock.observe(t,false);
            clock.observe(start+12*MIN,false);clock.toggle(start+12*MIN);
            var rows=new TimeHistory(folder).endingAfter(0);
            same(2,rows.size(),"two intervals, "+name);
            check(rows.get(0).from()==start&&rows.get(0).to()==change&&rows.get(1).from()==change&&rows.get(1).to()==start+12*MIN,"no moment lost or twice, "+name);
            same(StudyTopics.named(cases[i][0]),StudyTopics.named(rows.get(0).topic()),"before, "+name);
            same(StudyTopics.named(cases[i][1]),StudyTopics.named(rows.get(1).topic()),"after, "+name);
            same(12*MIN,clock.elapsed(start+20*MIN),"elapsed, "+name);
            same(cases[i][1].equals("Nova")?"":cases[i][1],data.getProperty("time.label"),"kept label, "+name);
        }
        Path folder=home.resolve("other");var history=new TimeHistory(folder);var data=new Properties();data.setProperty("time.label","cs 301");
        var clock=new TimeModel("pomodoro",data,history);clock.toggle(start);
        String segment=data.getProperty("time.segment");
        write(clock," CS  301 ",start+3*MIN);
        check(history.endingAfter(0).isEmpty()&&segment.equals(data.getProperty("time.segment")),"capital letters end no interval");
        same("CS 301",data.getProperty("time.label"),"the new spelling, cleaned");
        clock.toggle(start+5*MIN);
        same("CS 301",history.endingAfter(0).get(0).topic(),"one interval with the new spelling");
        String before=Files.readString(folder.resolve("focus-history.tsv"));
        write(clock,"CS 310",start+6*MIN);
        check(!clock.running()&&clock.elapsed(start+9*MIN)==5*MIN&&history.endingAfter(0).size()==1,"a change while paused");
        clock.toggle(start+10*MIN);clock.toggle(start+12*MIN);
        same("CS 310",history.endingAfter(0).get(1).topic(),"the next part has the new topic");
        clock.skip(start+12*MIN);clock.toggle(start+12*MIN);long end=clock.deadline();
        write(clock,"Fizik",start+13*MIN);
        check(clock.running()&&!clock.studying()&&clock.deadline()==end&&history.endingAfter(0).size()==2,"a break goes on and is not logged");
        clock.skip(start+14*MIN);clock.toggle(start+16*MIN);
        same("Fizik",history.endingAfter(0).get(2).topic(),"the round after the break");
        check(Files.readString(folder.resolve("focus-history.tsv")).startsWith(before),"earlier lines stay as they are");
        var live=new TimeModel("pomodoro",new Properties(),new TimeHistory(null));live.data.setProperty("time.label","Kimya");live.toggle(start);
        same(0,live.history.palette(List.of(live),start+1).slot("Kimya"),"a running topic has its colour at once");
        // The cards draw all the time, so there is always a palette before a topic is new.
        var drawn=new TimeHistory(null);log(drawn,start,1,"A");
        same(0,drawn.palette(List.of(),start+MIN).slot("A"),"the first drawing");
        log(drawn,start+MIN,1,"B");
        same(1,drawn.palette(List.of(),start+2*MIN).slot("B"),"a topic that is saved after a drawing");
        var next=new TimeModel("pomodoro",new Properties(),drawn);next.data.setProperty("time.label","C");
        same(-1,drawn.palette(List.of(next),start+3*MIN).slot("C"),"not studied yet");
        next.toggle(start+3*MIN);same(2,drawn.palette(List.of(next),start+4*MIN).slot("C"),"a topic that starts after a drawing");
        next.rename("D",start+5*MIN);same(3,drawn.palette(List.of(next),start+6*MIN).slot("D"),"a topic that changes after a drawing");
    }

    private static void press(JComponent card,int x,int y){
        for(int id:new int[]{MouseEvent.MOUSE_PRESSED,MouseEvent.MOUSE_RELEASED,MouseEvent.MOUSE_CLICKED})
            card.dispatchEvent(new MouseEvent(card,id,100,id==MouseEvent.MOUSE_PRESSED?InputEvent.BUTTON1_DOWN_MASK:0,x,y,1,false,MouseEvent.BUTTON1));
        Cards.layout(card);
    }
    private static String tip(JComponent card,int x,int y){return card.getToolTipText(new MouseEvent(card,MouseEvent.MOUSE_MOVED,1,0,x,y,0,false));}
    private static TimeEditor editor(JComponent card){return ToolsTest.find(card,TimeEditor.class,null);}
    private static JComponent card(String key,Properties data){
        var card=Cards.create(key,data,()->{},false);card.setSize(320,168);return card;
    }
    private static BufferedImage draw(JComponent view,double scale){
        var image=canvas((int)(view.getWidth()*scale),(int)(view.getHeight()*scale));
        var g=image.createGraphics();Cards.quality(g);g.scale(scale,scale);view.printAll(g);g.dispose();return image;
    }
    private static void row(){
        for(String key:List.of("pomodoro","ink.pomodoro")){
            boolean ink=Ink.pick(key);int x=ink?60:150,y=ink?24:20,dotX=ink?32:124;
            var empty=card(key,new Properties());
            same("Ne için çalıştığını yaz",tip(empty,x,y),"invitation "+key);
            check(CardGestures.blocksMove(new MouseEvent(empty,MouseEvent.MOUSE_PRESSED,1,0,x,y,1,false,MouseEvent.BUTTON1)),"a press on the row does not move the card "+key);
            // At least 24 px high at every place along the row, and nothing else is covered.
            int high=0;
            for(int at=0;at<168;at++)if("Ne için çalıştığını yaz".equals(tip(empty,x,at)))high++;
            check(high>=24,"height "+high+" "+key);
            for(int[] p:ink?new int[][]{{30,60},{30,130},{121,131},{155,131},{186,136},{215,136},{250,136},{295,136},{243,63}}:
                    new int[][]{{58,56},{58,20},{130,50},{250,50},{290,29},{290,81},{50,130},{120,130},{200,130},{280,130}})
                check(!"Ne için çalıştığını yaz".equals(tip(empty,p[0],p[1])),"row covers "+p[0]+","+p[1]+" "+key);
            press(empty,x,y);check(editor(empty)!=null&&editor(empty).topic.getParent()!=null,"opens on the topic "+key);
            Cards.dispose(key,empty);
            for(String state:List.of("idle","running","paused")){
                var data=new Properties();data.setProperty("time.label","CS 301");
                if(state.equals("running")){data.setProperty("time.state","running");data.setProperty("time.start",""+(System.currentTimeMillis()-MIN));}
                if(state.equals("paused"))data.setProperty("time.carried",""+MIN);
                var view=card(key,data);
                near(TopicInk.color(0).getRGB(),draw(view,2).getRGB(dotX*2,y*2),12,"colour mark, "+state+" "+key);
                press(view,x,y);
                var open=editor(view);
                check(open!=null&&"CS 301".equals(open.topic.getSelectedText())&&open.topic.getParent()!=null,"one click selects the topic, "+state+" "+key);
                InteractionTest.button(view,"Vazgeç").doClick(0);
                view.getActionForKeyStroke(KeyStroke.getKeyStroke("F2")).actionPerformed(null);
                check("CS 301".equals(editor(view).topic.getSelectedText()),"F2 "+state+" "+key);
                InteractionTest.button(view,"Vazgeç").doClick(0);
                var actions=view.getAccessibleContext().getAccessibleAction();int found=-1;
                for(int i=0;i<actions.getAccessibleActionCount();i++)if("Konu: CS 301".equals(actions.getAccessibleActionDescription(i)))found=i;
                check(found>=0&&actions.doAccessibleAction(found)&&"CS 301".equals(editor(view).topic.getSelectedText()),"accessible action "+key);
                check(view.getAccessibleContext().getAccessibleName().contains("CS 301"),"spoken topic");
                Cards.dispose(key,view);
            }
            var data=new Properties();data.setProperty("time.label","<html><b>"+LONG);
            var view=card(key,data);
            String words=tip(view,x,y);
            check(words.equals("Konu: <html><b>"+LONG)&&!BasicHTML.isHTMLString(words),"the whole name, never markup");
            // The long name ends before the icons and the flower.
            var image=draw(view,2);
            for(int at=(ink?186:269)*2;at<(ink?196:275)*2;at++)check(image.getRGB(at,y*2)==image.getRGB((ink?187:270)*2,y*2),"long name reaches "+at+" "+key);
            Cards.dispose(key,view);
            var preview=Cards.create(key,new Properties(),()->{throw new AssertionError("preview write");},true);preview.setSize(320,168);
            press(preview,x,y);check(editor(preview)==null,"inert preview");Cards.dispose(key,preview);
        }
        var timer=card("timer",new Properties());press(timer,150,20);
        check(editor(timer)!=null&&editor(timer).topic.getParent()==null,"a plain timer opens its duration");
        Cards.dispose("timer",timer);
        // On a break the row has no topic, so its words do not depend on one.
        var breaks=new ArrayList<BufferedImage>();
        for(String topic:List.of("","CS 301")){
            var rest=new Properties();rest.setProperty("time.label",topic);rest.setProperty("time.phase","1");
            var view=card("ink.pomodoro",rest);breaks.add(draw(view,2));
            same(topic.isEmpty()?"Ne için çalıştığını yaz":"Konu: CS 301",tip(view,60,24),"the topic stays one click away");
            Cards.dispose("ink.pomodoro",view);
        }
        int painted=0;
        for(int px=20;px<370;px++)for(int py=22;py<74;py++){
            check(breaks.get(0).getRGB(px,py)==breaks.get(1).getRGB(px,py),"the row shows the break");
            if(breaks.get(0).getRGB(px,py)>>>24>0)painted++;
        }
        check(painted>100,"the break is written");
    }

    /** Fixed words fit at every scale, also where the letters get a little wider. */
    private static void fits(Container parent,String where){
        for(var child:parent.getComponents()){
            if(!child.isVisible())continue;
            String text=child instanceof JLabel l?l.getText():child instanceof AbstractButton b?b.getText():null;
            if(text!=null&&!text.isEmpty()){
                var c=(JComponent)child;var icon=c instanceof JLabel l?l.getIcon():((AbstractButton)c).getIcon();
                int gap=icon==null?0:icon.getIconWidth()+(c instanceof JLabel l?l.getIconTextGap():((AbstractButton)c).getIconTextGap());
                for(double scale:new double[]{1,1.25,1.5,2}){
                    var context=new FontRenderContext(AffineTransform.getScaleInstance(scale,scale),true,false);
                    double width=c.getFont().getStringBounds(text,context).getWidth();
                    check(width<=c.getWidth()-gap+.5,where+" cuts “"+text+"” at "+scale+", "+width+" in "+(c.getWidth()-gap));
                }
                check(c.getY()>=0&&c.getY()+c.getHeight()<=parent.getHeight()&&c.getX()+c.getWidth()<=parent.getWidth(),where+" pushes out “"+text+"”");
                check(c.getClientProperty(BasicHTML.propertyKey)==null,where+" reads “"+text+"” as markup");
                check(c.getToolTipText()==null||!BasicHTML.isHTMLString(c.getToolTipText()),where+" has a tooltip with markup");
            }
            if(child instanceof JScrollPane)continue;
            if(child instanceof Container c)fits(c,where);
        }
    }
    private static List<JButton> chips(Container root){
        var list=new ArrayList<JButton>();
        for(var child:root.getComponents()){
            if(child instanceof JButton b&&b.getIcon() instanceof TopicInk.Dot)list.add(b);
            if(child instanceof Container c)list.addAll(chips(c));
        }
        return list;
    }
    private static List<String> topics(Container root){
        return chips(root).stream().map(b->b.getAccessibleContext().getAccessibleName().replaceFirst("^(Konu|Topic): ","")).toList();
    }
    private static boolean says(Container root,String key){
        for(var child:root.getComponents())
            if(child instanceof JLabel l&&Ui.t(key).equals(l.getText())||child instanceof Container c&&says(c,key))return true;
        return false;
    }
    /** The colour mark in front of every name, in the order of the screen. */
    private static List<String> marks(Container root){
        var list=new ArrayList<String>();
        for(var child:root.getComponents()){
            if(child instanceof JLabel l&&l.getIcon() instanceof TopicInk.Dot dot)list.add(l.getText()+"="+dot.slot());
            if(child instanceof Container c)list.addAll(marks(c));
        }
        return list;
    }
    private static String words(Container root){
        var all=new ArrayList<String>();
        for(var child:root.getComponents())all.add(child instanceof JLabel l?l.getText():words((Container)child));
        return String.join(" ",all);
    }
    /** Every place that names a topic shows the colour of its part in the bar. */
    private static void legend(Path home){
        var history=new TimeHistory(home);long now=at(0,20,0);
        log(history,at(-3,9,0),20,"CS 310");log(history,at(-1,9,0),60,"CS 301");log(history,at(-1,10,0),30,"CS 310");log(history,at(-1,11,0),45,"CS 301");log(history,at(-1,12,0),15,"");
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);String none=Ui.t("Sınıflandırılmamış"),min=Ui.t(" dk");
            var host=new Tools.Card("rhythm",new Properties(),()->{},false);
            new RhythmCard(host,new Rhythm.Goal(null),()->Rhythm.week(history,List.of(),Z,now,false));
            var shell=new Cards.Surface(host,0);shell.setSize(320,168);Cards.layout(shell);
            var column=(JButton)RhythmTest.find(shell,"day5");
            String spoken=", CS 301 105"+min+", CS 310 30"+min+", "+none+" 15"+min;
            check(column.getAccessibleContext().getAccessibleName().endsWith("150"+min+spoken)&&column.getToolTipText().endsWith(spoken),"names and durations of a bar "+column.getToolTipText());
            var brief=column.createToolTip();
            same(List.of("CS 301=1","CS 310=0",none+"=-1"),marks(brief),"colours beside the names over a bar");
            for(String part:List.of("CS 301 105"+min,"CS 310 30"+min,none+" 15"+min))check(words(brief).contains(part),"durations over a bar "+words(brief));
            RhythmTest.click(shell,"day5");Cards.layout(shell);
            same(List.of("CS 301=1","CS 310=0","CS 301=1",none+"=-1"),marks(shell),"colours in the list of a day");
            host.dispose();
        }
        Ui.activate(Ui.Mode.TR);
    }
    /** A note never leaves half a line of the list. */
    private static void notes(Path home)throws Exception{
        long day=at(-1,0,0),hour=60*MIN;
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            for(int hours:new int[]{1,4,20}){
                var history=new TimeHistory(home.resolve(mode+"-"+hours));
                history.save(new TimeHistory.Entry("a",day,day+hours*hour,"CS 301"));history.save(new TimeHistory.Entry("b",day+hour/2,day+hours*hour+hour,"CS 310"));
                history.save(new TimeHistory.Entry("c",day+hour*2/3,day+hours*hour+3*hour,"Fizik"));
                var host=new Tools.Card("rhythm",new Properties(),()->{},false);
                new RhythmCard(host,new Rhythm.Goal(null),()->Rhythm.week(history,List.of(),Z,at(0,20,0),false));
                var shell=new Cards.Surface(host,0);shell.setSize(320,168);Cards.layout(shell);RhythmTest.click(shell,"day5");Cards.layout(shell);
                var rows=(JScrollPane)RhythmTest.find(shell,"rows");int row=((Container)rows.getViewport().getView()).getComponent(0).getHeight();
                String where=hours+" h "+mode;
                check(rows.getHeight()==2*row,"two whole rows, "+where+": "+rows.getHeight()+" with "+row);
                var note=(JLabel)RhythmTest.find(shell,"adjustment");
                check(note.getPreferredSize().width<=note.getWidth(),"the whole note, "+where);
                for(String name:List.of("net","caption")){
                    var word=RhythmTest.find(shell,name);
                    check(!new Rectangle(word.getLocation(),new Dimension(word.getPreferredSize().width,word.getHeight())).intersects(note.getBounds()),"the note is free of "+name+", "+where);
                }
                check(note.getY()+note.getHeight()<=rows.getY(),"the note is above the list, "+where);
                host.dispose();
            }
        }
        Ui.activate(Ui.Mode.TR);
        // A clock change and a goal above that day make a note that needs a line of its own.
        var berlin=ZoneId.of("Europe/Berlin");var short23=LocalDate.of(2026,3,29);
        long from=short23.atStartOfDay(berlin).toInstant().toEpochMilli();
        var history=new TimeHistory(home);
        for(int i=0;i<3;i++)history.save(new TimeHistory.Entry("e"+i,from+i*hour,from+(i+20)*hour,"K"+i));
        var goal=new Rhythm.Goal(home);goal.save(1440);
        var host=new Tools.Card("rhythm",new Properties(),()->{},false);
        new RhythmCard(host,goal,()->Rhythm.week(history,List.of(),berlin,from+30*hour,false));
        var shell=new Cards.Surface(host,0);shell.setSize(320,168);Cards.layout(shell);RhythmTest.click(shell,"day5");Cards.layout(shell);
        var rows=(JScrollPane)RhythmTest.find(shell,"rows");var view=(Container)rows.getViewport().getView();
        check(RhythmTest.find(shell,"adjustment").getY()+RhythmTest.find(shell,"adjustment").getHeight()<=rows.getY(),"a long note is above the list");
        check(view.getComponent(0).getHeight()<rows.getHeight(),"one whole row");
        var words=(Container)((Container)view.getComponent(1)).getComponent(0);
        int name=SwingUtilities.convertPoint(words,0,words.getComponent(0).getY()+words.getComponent(0).getHeight(),view).y,times=SwingUtilities.convertPoint(words,0,words.getComponent(1).getY(),view).y;
        check(name<=rows.getHeight()&&times>=rows.getHeight(),"the list ends between two lines: "+name+", "+rows.getHeight()+", "+times);
        // The minutes stand on the line of the name, so nothing is drawn where the list ends.
        var image=draw(shell,2);int edge=(rows.getY()+rows.getHeight())*2-1;
        for(int x=rows.getX()*2;x<(rows.getX()+rows.getWidth()-14)*2;x++)near(image.getRGB(300,edge+4),image.getRGB(x,edge),12,"half a line at "+x);
        host.dispose();
    }
    /** After 60 days the first colour is free again. The row and the editor show it before the start. */
    /** What the labels say. Less than a minute counts as none. */
    private static List<Long> minutes(long... seconds){
        var shares=LongStream.of(seconds).mapToObj(value->new StudyTopics.Share("T"+value,value*1000)).toList();
        return StudyTopics.rounded(shares).stream().map(share->share.net()/60000).toList();
    }
    private static void previews(Path home){
        TimeCards.initialize(home);long now=System.currentTimeMillis();
        log(TimeCards.history(),now-61*DAY,20,"Eski");log(TimeCards.history(),now-DAY,20,"Fizik");
        for(String key:List.of("pomodoro","ink.pomodoro")){
            var data=new Properties();data.setProperty("time.label","Yeni");var view=card(key,data);boolean ink=Ink.pick(key);
            near(HUES[0],draw(view,2).getRGB((ink?32:124)*2,(ink?24:20)*2),12,"colour of a new topic on the card "+key);
            view.getActionForKeyStroke(KeyStroke.getKeyStroke("F2")).actionPerformed(null);Cards.layout(view);Cards.layout(view);
            var field=editor(view).topic;
            for(var typed:Map.of("Yeni",HUES[0],"Fizik",HUES[1],"Nova",0x43b5ff).entrySet()){
                field.setText(typed.getKey());Cards.layout(view);
                var at=SwingUtilities.convertPoint(field,15,field.getHeight()/2,view);
                near(typed.getValue(),draw(view,2).getRGB(at.x*2,at.y*2),12,"colour in the field, "+typed.getKey()+" "+key);
            }
            field.setText("Yeni");Cards.layout(view);
            for(var chip:chips(view))same("Fizik".equals(chip.getText())?1:0,((TopicInk.Dot)chip.getIcon()).slot(),"colour of a recent topic "+chip.getText());
            same(2,chips(view).size(),"both recent topics");
            Cards.dispose(key,view);
        }
    }
    private static void editing(Path home){
        TimeCards.initialize(home);var history=TimeCards.history();
        long now=System.currentTimeMillis();int back=9;
        for(String topic:List.of("Fizik",LONG,"<html><b>Kimya</b>","Diferansiyel denklemler","Odak","CS 301","CS 310"))log(history,now-back--*DAY,20,topic);
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            var data=new Properties();data.setProperty("time.label","CS 310");
            var view=card("pomodoro",data);press(view,150,20);
            var open=editor(view);
            check(topics(view).size()>=2&&topics(view).get(0).equals("CS 301"),"recent topics, newest first "+topics(view));
            check(!topics(view).contains("CS 310")&&!topics(view).contains("Odak"),"without the current one and unclassified time");
            var seen=new LinkedHashSet<String>();var more=InteractionTest.button(view,"›");
            for(int i=0;i<9;i++){
                fits(view,"topics "+mode);seen.addAll(topics(view));
                more.doClick(0);Cards.layout(view);
                // A button that leaves the card takes the keyboard with it.
                check(more.isVisible()&&SwingUtilities.isDescendingFrom(more,view)&&more==InteractionTest.button(view,"›"),"› stays in its place");
            }
            same(5,seen.size(),"every recent topic can be reached");
            open.topic.setText("İZİ");Cards.layout(view);same(List.of("Fizik"),topics(view),"filter while typing");check(!more.isVisible(),"nothing more to show");
            open.topic.setText("CS301");Cards.layout(view);
            check(topics(view).isEmpty()&&says(view,"Yeni konu, kendi rengini alır."),"a new topic");fits(view,"new topic "+mode);
            open.topic.setText("Nova");Cards.layout(view);check(says(view,"Bu ad konusuz sayılır."),"a name without a topic");fits(view,"reserved name "+mode);
            open.topic.setText("a".repeat(81));Cards.layout(view);
            check(says(view,"Konuyu 80 karaktere indir")&&!open.commit(now)&&"CS 310".equals(data.getProperty("time.label")),"too long");Cards.layout(view);fits(view,"long name "+mode);
            for(String page:List.of("Ses","Süre")){InteractionTest.button(view,Ui.t(page)).doClick(0);Cards.layout(view);fits(view,page+" "+mode);}
            InteractionTest.button(view,Ui.t("Ses")).doClick(0);
            var automatic=InteractionTest.button(view,Ui.t("Otomatik geçiş · ")+Ui.t("Açık"));automatic.doClick(0);
            check(InteractionTest.button(view,Ui.t("Otomatik geçiş · ")+Ui.t("Kapalı"))!=null&&data.getProperty("time.auto")==null,"automatic change stays a draft");
            check(SwingUtilities.isDescendingFrom(automatic,view),"the switch stays in its place");automatic.doClick(0);
            same(Ui.t("Otomatik geçiş · ")+Ui.t("Açık"),automatic.getText(),"and can be switched back");
            InteractionTest.button(view,Ui.t("Vazgeç")).doClick(0);
            press(view,150,20);editor(view).topic.setText("kim");Cards.layout(view);
            same(List.of("<html><b>Kimya</b>"),topics(view),"a name with a tag");
            chips(view).get(0).doClick(0);
            check(!TimeCards.editing(view)&&"<html><b>Kimya</b>".equals(data.getProperty("time.label")),"one click takes a topic");
            press(view,150,20);InteractionTest.button(view,Ui.t("Konusuz")).doClick(0);
            check(!TimeCards.editing(view)&&"".equals(data.getProperty("time.label")),"one click clears it");
            press(view,150,20);check(ToolsTest.find(view,JButton.class,Ui.t("Konusuz"))==null,"nothing to clear");
            Cards.dispose("pomodoro",view);
            var label=new Properties();label.setProperty("time.label","Çay");
            var timer=card("timer",label);timer.getActionForKeyStroke(KeyStroke.getKeyStroke("F2")).actionPerformed(null);Cards.layout(timer);
            check(topics(timer).isEmpty()&&"Çay".equals(editor(timer).topic.getSelectedText()),"label of a plain timer");fits(timer,"label "+mode);
            editor(timer).topic.setText("Odak");InteractionTest.button(timer,Ui.t("Uygula")).doClick(0);
            same("Odak",label.getProperty("time.label"),"a label is free text");
            Cards.dispose("timer",timer);
        }
        Ui.activate(Ui.Mode.TR);
        TimeCards.initialize(null);
        var first=card("pomodoro",new Properties());press(first,150,20);
        check(says(first,"Ne için çalıştığını yaz"),"without a history");fits(first,"first topic");Cards.dispose("pomodoro",first);
    }

    private static StudyDay list(TimeHistory history,Collection<TimeModel> live,long[] now){
        var view=new StudyDay(history,live,Z,()->now[0],()->now[0]=-now[0]);view.setSize(StudyDay.WIDTH,StudyDay.HEIGHT);Cards.layout(view);return view;
    }
    private static String text(StudyDay view,String name){return ((JLabel)RhythmTest.find(view,name)).getText();}
    private static void key(StudyDay view,String key){view.getActionForKeyStroke(KeyStroke.getKeyStroke(key)).actionPerformed(null);Cards.layout(view);}
    private static List<String> rows(StudyDay view){
        var list=(JComponent)((JScrollPane)RhythmTest.find(view,"rows")).getViewport().getView();var names=new ArrayList<String>();
        for(var child:list.getComponents())if(child instanceof JPanel row)names.add(row.getAccessibleContext().getAccessibleName());
        return names;
    }
    private static void daily(Path home)throws Exception{
        var history=new TimeHistory(home);long[] now={at(0,20,0)};
        log(history,at(-2,9,0),60,"CS 301");log(history,at(-2,10,30),30,"CS 310");log(history,at(-2,13,0),45,"cs 301");
        log(history,at(-2,14,0),50,"Odak");log(history,at(-2,16,0),1,"<html><b>"+LONG);log(history,at(-1,9,0),25,"CS301");
        var running=new Properties();running.setProperty("time.label","CS 301");
        var clock=new TimeModel("pomodoro",running,history);
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);boolean en=mode==Ui.Mode.EN;
            var view=list(history,List.of(clock),now);
            same(TODAY,view.day(),"opens today");
            check(RhythmTest.find(view,"empty").isVisible()&&RhythmTest.find(view,"invite").isVisible()&&!RhythmTest.find(view,"strip").isVisible(),"a quiet empty day");
            check(!RhythmTest.find(view,"after").isEnabled()&&!RhythmTest.find(view,"today").isEnabled(),"no day after today");
            fits(view,"empty day "+mode);
            key(view,"RIGHT");same(TODAY,view.day(),"the future stays closed");
            key(view,"LEFT");same(TODAY.minusDays(1),view.day(),"left arrow");
            same(en?"1 topic":"1 konu",text(view,"count"),"one topic");
            key(view,"LEFT");
            same(en?List.of("CS 301, 1 h 45 min","Unclassified, 50 min","CS 310, 30 min","<html><b>"+LONG+", 1 min"):
                List.of("CS 301, 1 sa 45 dk","Sınıflandırılmamış, 50 dk","CS 310, 30 dk","<html><b>"+LONG+", 1 dk"),rows(view),"rows, longest first");
            same(en?"3 topics":"3 konu",text(view,"count"),"unclassified time is no topic");
            same(en?"3 h 6 min":"3 sa 6 dk",text(view,"total"),"total");
            same(en?"9:00 AM":"09:00",text(view,"begin"),"first study");same(en?"4:01 PM":"16:01",text(view,"finish"),"last study");
            var strip=RhythmTest.find(view,"strip");
            String part=strip.getToolTipText(new MouseEvent(strip,MouseEvent.MOUSE_MOVED,1,0,strip.getWidth()*75/186,8,0,false));
            check(part.contains("CS 310")&&strip.getToolTipText(new MouseEvent(strip,MouseEvent.MOUSE_MOVED,1,0,strip.getWidth()*110/186,8,0,false)).contains("cs 301"),"parts in their order: "+part);
            check(!BasicHTML.isHTMLString(strip.getToolTipText(new MouseEvent(strip,MouseEvent.MOUSE_MOVED,1,0,strip.getWidth()-1,8,0,false))),"a name is text");
            var image=draw(view,1);
            near(HUES[0],image.getRGB(strip.getX()+50,strip.getY()+8),9,"301 first");near(HUES[1],image.getRGB(strip.getX()+142,strip.getY()+8),9,"then 310");
            fits(view,"several topics "+mode);
            fits((Container)((JScrollPane)RhythmTest.find(view,"rows")).getViewport().getView(),"rows "+mode);
            key(view,"RIGHT");same(TODAY.minusDays(1),view.day(),"right arrow");
            RhythmTest.click(view,"today");same(TODAY,view.day(),"today");RhythmTest.click(view,"before");same(TODAY.minusDays(1),view.day(),"before");RhythmTest.click(view,"after");
            for(int month=1;month<=12;month++){view.step((int)(LocalDate.of(2026,month,28).toEpochDay()-view.day().toEpochDay()));Cards.layout(view);fits(view,"month "+month+" "+mode);}
            long moment=now[0];key(view,"ESCAPE");same(-moment,now[0],"Escape closes");now[0]=moment;
        }
        Ui.activate(Ui.Mode.TR);
        // A running clock is counted while the list is open.
        clock.toggle(at(0,20,0));now[0]=at(0,20,5);
        var view=list(history,List.of(clock),now);same("5 dk",text(view,"total"),"running time");
        now[0]=at(0,20,7);view.refresh(false);same("7 dk",text(view,"total"),"grows");clock.toggle(now[0]);
        Path file=home.resolve("focus-history.tsv");Files.writeString(file,"bad\n",StandardOpenOption.APPEND);
        var broken=new TimeHistory(home);Files.move(file,home.resolve("kept"));Files.createDirectory(file);
        log(broken,at(0,8,0),10,"CS 301");
        view=list(broken,List.of(),now);
        check(says(view,"Bazı kayıtlar okunamadı.")&&says(view,"Kaydedilemeyen süre var. Günlüğü yeniden açarak dene."),"both warnings");fits(view,"warnings");
        Files.delete(file);
    }
    /** In the repeated hour of a clock change the end may carry a smaller number than the start. */
    private static void hours(){
        var zone=ZoneId.of("America/New_York");long start=OffsetDateTime.parse("2026-11-01T01:30-04:00").toInstant().toEpochMilli();
        var history=new TimeHistory(null);log(history,start,40,"CS 301");log(history,start+5*60*MIN,10,"CS 310");
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);boolean en=mode==Ui.Mode.EN;
            var view=new StudyDay(history,List.of(),zone,()->start+40*MIN,()->{});view.setSize(StudyDay.WIDTH,StudyDay.HEIGHT);Cards.layout(view);
            String from=en?"1:30 AM -04":"01:30 -04",to=en?"1:10 AM -05":"01:10 -05";
            same(from,text(view,"begin"),"before the change");same(to,text(view,"finish"),"after the change");
            check(RhythmTest.find(view,"strip").getAccessibleContext().getAccessibleName().startsWith(from+" – "+to),"hours of a part");
            fits(view,"repeated hour "+mode);
        }
        Ui.activate(Ui.Mode.TR);
    }
    /** One look for all tooltips, also over a disabled button. */
    private static void tips(){
        var view=list(new TimeHistory(null),List.of(),new long[]{at(0,9,0)});
        for(String name:List.of("strip","before","after")){
            var tip=RhythmTest.find(view,name).createToolTip();
            same(0x1b212b,tip.getBackground().getRGB()&0xffffff,"surface of a tooltip, "+name);same(0xf7f9fc,tip.getForeground().getRGB()&0xffffff,"its words, "+name);
        }
        check(!RhythmTest.find(view,"after").isEnabled(),"one of them is disabled");
    }
    private static void words(){
        for(String key:List.of("Konu ekle","Konu:","Konusuz","Diğer konular","Ne için çalıştığını yaz","Yeni konu, kendi rengini alır.","Bu ad konusuz sayılır.",
                "Bundan sonrasını konusuz say","Süre, konu ve alarm sesi","Sınıflandırılmamış","1 konu","%d konu","sa","Önceki gün","Sonraki gün","Ders odağını başlatınca burada görünür."))
            check(Strings.EN.containsKey(key),"English for "+key);
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("orbit-topics-");
        try{
            names();pieces();days(root.resolve("days"));colours();bars();session(root.resolve("session"));words();
            var failure=new Throwable[1];
            SwingUtilities.invokeAndWait(()->{
                try{TimeCards.initialize(root.resolve("cards"));row();legend(root.resolve("legend"));notes(root.resolve("notes"));previews(root.resolve("previews"));editing(root.resolve("editor"));hours();tips();daily(root.resolve("daily"));}
                catch(Throwable t){failure[0]=t;}
            });
            if(failure[0]!=null)throw new AssertionError(failure[0].getMessage(),failure[0]);
            System.out.println("Study topics · "+checks+" checks passed, including order, spelling, colours, splits, the topic row, its editor and the daily list");
        }finally{
            try(var all=Files.walk(root)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}
        }
    }
}
