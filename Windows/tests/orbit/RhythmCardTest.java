package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.RhythmTest.*;

/** The study card as one page: one day, its goal, its week or its hours, one sentence and the topics.
 * Synthetic intervals in a temporary folder only. */
public final class RhythmCardTest {
    private static final long HOUR=60*MIN;
    private static Path root;
    private static int folders;
    private static void same(Object expected,Object seen,String why){check(Objects.equals(expected,seen),why+": "+seen+" instead of "+expected);}
    private static long at(LocalDate day,int hour,int minute){return day.atTime(hour,minute).atZone(Z).toInstant().toEpochMilli();}
    private static TimeHistory history(){return new TimeHistory(root.resolve(""+folders++));}
    private static void log(TimeHistory history,LocalDate day,int hour,int minute,int minutes,String topic){
        long from=at(day,hour,minute);history.save(new TimeHistory.Entry(UUID.randomUUID().toString(),from,from+minutes*MIN,topic));
    }
    /** Two weeks with everything a day can be. Friday, 1 January 2027 is today. */
    private static final LocalDate DAY=LocalDate.of(2027,1,1);
    private static TimeHistory weeks(){
        var history=history();
        log(history,DAY.minusDays(9),9,0,70,"CS 301");log(history,DAY.minusDays(8),9,0,48,"");
        log(history,DAY.minusDays(3),9,0,63,"CS 301");log(history,DAY.minusDays(3),13,0,42,"CS 310");log(history,DAY.minusDays(3),15,0,30,"cs 301");
        log(history,DAY.minusDays(2),8,0,695,"Diferansiyel denklemler ve uygulamaları");log(history,DAY,9,0,35,"CS 310");
        return history;
    }
    /** The same with one hour of work in December, a week without any after it and another one before today's two. */
    private static TimeHistory longer(){var history=weeks();log(history,DAY.minusDays(25),9,0,60,"CS 301");return history;}
    private record Shown(Cards.Surface shell,Tools.Card host,RhythmCard view){
        static Shown of(TimeHistory history,int goal,long now){
            var host=new Tools.Card("rhythm",new Properties(),()->{throw new AssertionError("unexpected write");},false);
            var view=new RhythmCard(host,Rhythm.Goal.sample(goal),day->Rhythm.week(history,List.of(),Z,now,false,day,Ui.first()));
            var shell=new Cards.Surface(host,0);shell.setSize(Cards.size("rhythm"));Cards.layout(shell);return new Shown(shell,host,view);
        }
        void press(String name){click(shell,name);}
        void key(String key){
            var name=view.getInputMap(JComponent.WHEN_ANCESTOR_OF_FOCUSED_COMPONENT).get(KeyStroke.getKeyStroke(key));
            view.getActionMap().get(name).actionPerformed(new ActionEvent(view,1,key));Cards.layout(shell);
        }
        String says(String name){return said(shell,name);}
        JComponent part(String name){return find(shell,name);}
        /** The day that the chart lights up. */
        String chosen(){
            for(int i=0;i<7;i++)if(part("day"+i).isFocusable())return part("day"+i).getToolTipText();
            return null;
        }
        List<String> topics(){return Arrays.stream(((Container)part("topics")).getComponents()).map(Component::getName).toList();}
    }

    private static void model(){
        var history=weeks();long now=at(DAY,14,0);
        for(var first:List.of(DayOfWeek.MONDAY,DayOfWeek.SUNDAY,DayOfWeek.SATURDAY)){
            var week=Rhythm.week(history,List.of(),Z,now,false,null,first);
            same(first,week.days().get(0).date().getDayOfWeek(),"first day of the region");
            check(!week.days().get(0).date().isAfter(DAY)&&week.today().date().equals(DAY),"the week that holds today");
            for(var day:week.days())check(week.coming(day)==day.date().isAfter(DAY)&&(!week.coming(day)||!day.known()&&day.net()==0),"a day to come has no time "+day);
            same(week,Rhythm.week(history,List.of(),Z,now,false,DAY.plusDays(40),first),"no week after the present one");
        }
        var week=Rhythm.week(history,List.of(),Z,now,false,DAY.minusDays(7),DayOfWeek.MONDAY);
        same(LocalDate.of(2026,12,21),week.days().get(0).date(),"another week");check(week.today()==null,"without today");
        same(List.of(false,false,true,true,true,true,true),week.days().stream().map(Rhythm.Day::known).toList(),"nobody knows the days before the first record");
        same(new Rhythm.Total(118*MIN,118*MIN/5),week.total(null),"known days only are counted");
        week=Rhythm.week(history,List.of(),Z,now,false,null,DayOfWeek.MONDAY);
        same(new Rhythm.Total((135+695+35)*MIN,(135+695+35)*MIN/5),week.total(null),"five days so far");
        same(93*MIN,week.total("cs 301").net(),"one topic in any spelling");
        same(new Rhythm.Total(0,-1),Rhythm.week(history,List.of(),Z,now,false,DAY.minusDays(30),DayOfWeek.MONDAY).total(null),"no average of unknown days");
        for(var day:week.days()){
            var hours=Rhythm.hours(day,Z);same(24,hours.size(),"hours of a day");
            same(day.net(),hours.stream().mapToLong(Rhythm.Hour::net).sum(),"the hours are the day");
            check(hours.stream().allMatch(hour->hour.net()<=HOUR),"no hour is longer than itself");
        }
        var berlin=ZoneId.of("Europe/Berlin");
        for(var change:Map.of(LocalDate.of(2026,3,29),23,LocalDate.of(2026,10,25),25).entrySet())
            same(change.getValue(),Rhythm.hours(new Rhythm.Day(change.getKey(),true,0,List.of()),berlin).size(),"hours of a clock change");
    }
    private static void guides(){
        var steps=Set.of(1L,2L,5L,10L,15L,30L,60L,120L,240L,480L,720L);
        for(int minutes=1;minutes<=1440;minutes++){
            var day=new Rhythm.Day(DAY,true,minutes*MIN,List.of());
            long scale=RhythmPlot.scale(new Rhythm.Week(Rhythm.Status.READY,Z,DAY,List.of(day)),0);
            check(scale>minutes*MIN,"room above the bar "+minutes);
            for(int goal:new int[]{0,1,minutes}){
                if(goal*MIN>scale)continue;
                var guides=RhythmPlot.Guides.of(scale,goal);
                check(guides.lines().size()<=2&&guides.lines().stream().allMatch(line->steps.contains(line/MIN)||steps.contains(line/2/MIN)),"at most two round lines "+minutes+" "+guides);
                check(goal>0||!guides.lines().isEmpty(),"a measure without a goal "+minutes);
                // Two lines of text belong to the goal. A round value beside them would pass for it.
                for(long line:guides.lines())check(goal==0||Math.abs(RhythmPlot.Guides.height(line,scale)-guides.goal())>=17.99,"the goal stands alone "+minutes+" "+goal);
            }
        }
    }
    private static void value(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);boolean en=mode==Ui.Mode.EN;
            same(en?List.of("45 min","1 h","1.5 h","1.75 h","10 h"):List.of("45 dk","1 sa","1,5 sa","1,75 sa","10 sa"),List.of(45,60,90,105,600).stream().map(RhythmPlot::goal).toList(),"one short unit");
        }
        Ui.activate(Ui.Mode.TR);
    }
    /** Whatever day or week is chosen, every control and every line of text stays in its place. */
    private static void still(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var card=Shown.of(longer(),120,at(DAY,14,0));
            Map<String,Rectangle> places=new TreeMap<>();
            for(int week=0;week<4;week++){if(week>0)card.press("before");for(int i=0;i<7;i++){
                card.press("day"+i);
                for(String name:List.of("edit","net","detail","before","after","span","views","week","hours","plot","total","topics","menu","hint")){
                    var bounds=card.part(name).getBounds();var old=places.putIfAbsent(name,bounds);
                    check(old==null||old.equals(bounds),name+" moved on "+card.chosen()+" "+mode);
                }
                var pill=card.part("today");
                if(pill.isVisible())check(pill.getX()+pill.getWidth()<=card.part("edit").getX()&&pill.getX()>=card.part("date").getX()+card.part("date").getPreferredSize().width,"room for the way back, "+mode);
            }}
            check(!card.part("before").isEnabled(),"the week of the first record, "+mode);
            card.host.dispose();
        }
        Ui.activate(Ui.Mode.TR);
    }
    /** One can go back as far as there are records, and no further. */
    private static void first(){
        var card=Shown.of(longer(),90,at(DAY,14,0));
        for(String span:List.of("21 – 27 Ara","14 – 20 Ara","7 – 13 Ara")){
            card.press("before");same(span,card.says("span"),"week by week");check(card.view.getComponentCount()>0&&card.part("total").isVisible()==!span.startsWith("14"),"an empty week says so once "+span);
        }
        check(!card.part("before").isEnabled(),"the week of the first record");card.press("day0");same("1 sa",card.says("net"),"the first record");card.key("LEFT");same("7 Ara Pzt",card.says("date"),"ends there");
        card.press("after");check(card.part("before").isEnabled(),"and back is open again");card.host.dispose();
        // On the first day there is no week before, and neither without any record.
        var one=history();log(one,DAY,9,0,35,"CS 310");
        for(var history:List.of(one,history())){
            card=Shown.of(history,0,at(DAY,14,0));check(!card.part("before").isEnabled()&&!card.part("after").isEnabled(),"one week only");
            card.key("HOME");card.key("LEFT");same("28 Ara – 3 Oca",card.says("span"),"and the keys stay in it");same("Bu günden kayıt yok",card.says("detail"),"nobody knows these days");card.host.dispose();
        }
        // The round that runs for the first time began yesterday. It is a record like any other.
        var sunday=history();log(sunday,LocalDate.of(2026,12,27),23,50,20,"");
        card=Shown.of(sunday,0,at(LocalDate.of(2026,12,28),14,0));check(card.part("before").isEnabled(),"ten minutes before midnight");
        card.press("before");same("10 dk",card.part("day6").getAccessibleContext().getAccessibleName().split(", ")[1],"belong to the week before");card.host.dispose();
        // The same answer from every week, and none from a record that is still to come.
        var week=Rhythm.week(longer(),List.of(),Z,at(DAY,14,0),false,null,DayOfWeek.MONDAY);same(DAY.minusDays(25),week.first(),"the day of the first record");
        for(int back:new int[]{7,14,21,25})same(week.first(),Rhythm.week(longer(),List.of(),Z,at(DAY,14,0),false,DAY.minusDays(back),DayOfWeek.MONDAY).first(),"seen from "+back+" days before");
        var wrong=Rhythm.week(one,List.of(),Z,at(DAY.minusDays(3),14,0),false,null,DayOfWeek.MONDAY);check(wrong.first()==null&&!wrong.earlier(),"a clock that was set back");
    }
    private static void walking(){
        var card=Shown.of(weeks(),0,at(DAY,14,0));
        same("Bugün · 1 Oca Cum",card.says("date"),"opens today");same("35 dk",card.says("net"),"its time");same("28 Ara – 3 Oca",card.says("span"),"its week");
        check(!card.part("after").isEnabled()&&!card.part("today").isVisible(),"nothing after the present week");
        card.key("LEFT");same("31 Ara Per",card.says("date"),"one day back");same("0 dk",card.says("net"),"a known day without time");check(card.part("today").isVisible(),"a way back");
        for(int i=0;i<4;i++)card.key("LEFT");
        same("27 Ara Paz",card.says("date"),"on into the week before");same("21 – 27 Ara",card.says("span"),"which is shown");check(card.part("after").isEnabled(),"and can be left");
        card.key("RIGHT");same("28 Ara – 3 Oca",card.says("span"),"and back");
        card.key("HOME");same("28 Ara Pzt",card.says("date"),"first day");card.key("END");same("3 Oca Paz",card.says("date"),"last day");
        same("—",card.says("net"),"no number for a day to come");same("Henüz başlamadı",card.says("detail"),"it says so");
        card.key("RIGHT");same("3 Oca Paz",card.says("date"),"the next week stays closed");
        card.press("before");same("27 Ara Paz",card.says("date"),"the same weekday");card.press("after");same("Bugün · 1 Oca Cum",card.says("date"),"a week ahead ends today");
        card.press("day0");card.press("before");same("21 Ara Pzt",card.says("date"),"week before");same("Bu günden kayıt yok",card.says("detail"),"before the first record");
        check(card.part("day0").getAccessibleContext().getAccessibleName().contains("Kayıt yok"),"in words too");
        check(!card.part("before").isEnabled()&&card.part("after").isEnabled(),"nothing before the first record");
        card.key("LEFT");same("21 Ara Pzt",card.says("date"),"the keys end there too");same("21 – 27 Ara",card.says("span"),"on its week");card.press("today");same("Bugün · 1 Oca Cum",card.says("date"),"one press to today");
        int stops=0;for(int i=0;i<7;i++)if(card.part("day"+i).isFocusable())stops++;same(1,stops,"one Tab for the whole chart");
        check(card.part("day4").getAccessibleContext().getAccessibleName().endsWith("seçili")&&card.part("week").getAccessibleContext().getAccessibleName().equals("Hafta, seçili"),"what is chosen, in words");
        card.press("hours");check(card.part("hours").getAccessibleContext().getAccessibleName().equals("Saatler, seçili")&&!card.part("day0").isShowing(),"hours");
        card.key("LEFT");same("31 Ara Per",card.says("date"),"days change in the hours too");
        card.host.dispose();
        first();
        // A chosen day stays over midnight, today goes on with the calendar.
        long[] now={at(DAY,23,59)};var history=weeks();
        var host=new Tools.Card("rhythm",new Properties(),()->{},false);
        var view=new RhythmCard(host,Rhythm.Goal.sample(0),day->Rhythm.week(history,List.of(),Z,now[0],false,day,Ui.first()));
        now[0]=at(DAY.plusDays(1),0,1);view.refresh();same("Bugün · 2 Oca Cmt",said(host,"date"),"follows the calendar");
        ((JButton)find(host,"day4")).doClick(0);now[0]=at(DAY.plusDays(2),0,1);view.refresh();same("1 Oca Cum",said(host,"date"),"a choice stays");
        ((JButton)find(host,"day6")).doClick(0);now[0]=at(DAY.plusDays(3),0,1);view.refresh();same("Bugün · 4 Oca Pzt",said(host,"date"),"today was no choice");
        host.dispose();
        // Sunday is still to come. Where the week begins with it, it belongs to a week that stays closed.
        card=Shown.of(weeks(),0,at(DAY,14,0));card.press("day6");same("3 Oca Paz",card.says("date"),"a day to come");
        // English alone does not imply Sunday. Exercise the US case even when the host uses en-GB or en-TR.
        Ui.apply(new Ui.Profile(java.util.Locale.ENGLISH,java.util.Locale.US,true,java.time.DayOfWeek.SUNDAY));
        Cards.layout(card.shell);
        check(card.says("date").startsWith("Today")&&card.says("span").equals("Dec 27 – Jan 2"),"another first weekday "+card.says("date")+" "+card.says("span"));
        card.host.dispose();Ui.activate(Ui.Mode.TR);
        // The clock stood a month ahead and was set right.
        long[] clock={at(DAY.plusDays(30),12,0)};var past=weeks();
        var wrong=new Tools.Card("rhythm",new Properties(),()->{},false);
        var late=new RhythmCard(wrong,Rhythm.Goal.sample(0),day->Rhythm.week(past,List.of(),Z,clock[0],false,day,Ui.first()));
        ((JButton)find(wrong,"day1")).doClick(0);clock[0]=at(DAY,14,0);late.refresh();
        same("Bugün · 1 Oca Cum",said(wrong,"date"),"a clock that was set back");wrong.dispose();
    }
    private static void goal(){
        var card=Shown.of(weeks(),120,at(DAY,14,0));
        same("Hedef 2 sa · 1 sa 25 dk kaldı",card.says("detail"),"what is left");same("Günlük hedef · 2 sa · %29",card.part("edit").getAccessibleContext().getAccessibleName(),"the ring in words");
        check(!card.part("link").isVisible(),"no invitation with a goal");
        card.press("day0");same("Hedef 2 sa · 2 sa eksik",card.says("detail"),"nothing is left of a day that is over");check(card.part("total").isVisible(),"the week has time");
        card.press("day1");same("Hedef 2 sa · tamam",card.says("detail"),"reached");
        card.press("edit");check(find(card.shell,"minutes")!=null,"the ring opens the editor");card.key("ESCAPE");same("29 Ara Sal",card.says("date"),"and the day is still chosen");
        card.host.dispose();
        var none=Shown.of(weeks(),0,at(DAY,14,0));
        check(none.part("link").isVisible()&&!none.part("link").isFocusable()&&((JButton)none.part("link")).getText().equals("Günlük hedef koy"),"an invitation without a goal");
        none.press("link");check(find(none.shell,"minutes")!=null,"which opens the editor");none.host.dispose();
    }
    private static void topics(){
        var many=history();
        for(int i=0;i<16;i++)log(many,DAY,5+i/3,i%3*20,19,"Konu "+(i+1));
        var card=Shown.of(many,0,at(DAY,14,0));var seen=new LinkedHashSet<String>();
        for(int i=0;i<16;i++){
            check(card.topics().contains("more"),"more topics");
            var row=(Container)card.part("topics");var last=row.getComponent(row.getComponentCount()-1);check(last.getX()+last.getWidth()<=row.getWidth(),"inside of the row");
            seen.addAll(card.topics());card.press("more");
        }
        same(17,seen.size(),"every topic can be reached");card.host.dispose();

        card=Shown.of(weeks(),0,at(DAY,14,0));
        same(List.of("topic cs 310"),card.topics(),"topics of the day");same("Hafta 14 sa 25 dk · günde 2 sa 53 dk",card.says("total"),"the week in one sentence");
        int plain=pixel(card,2,30);card.press("topic cs 310");
        same("CS 310 1 sa 17 dk · günde 15 dk",card.says("total"),"one topic takes the place of the week");
        check(card.part("topic cs 310").getAccessibleContext().getAccessibleName().equals("CS 310, 35 dk, seçili"),"chosen, in words");
        check(luminance(pixel(card,2,30))<luminance(plain),"every other topic steps back");
        card.press("day2");same("Hafta 14 sa 25 dk · günde 2 sa 53 dk",card.says("total"),"nothing stays dim without its name");
        card.press("day1");check(card.says("total").startsWith("CS 310"),"and comes back with it");card.press("topic cs 310");check(card.says("total").startsWith("Hafta"),"a second press shows everything");
        card.press("day3");same(List.of(),card.topics(),"no topics without time");same("",card.says("hint"),"and no advice for a day that is over");
        card.host.dispose();

        // Time without a topic has a chip too, as soon as the day has a topic beside it.
        var mixed=history();log(mixed,DAY,8,0,20,"");log(mixed,DAY,9,0,40,"CS 310");log(mixed,DAY.minusDays(1),9,0,10,"");
        card=Shown.of(mixed,0,at(DAY,14,0));same(List.of("topic ","topic cs 310"),card.topics(),"named and unnamed time");
        card.press("topic ");
        check(card.says("total").startsWith("Sınıfland")&&card.says("total").contains("30 dk"),"unnamed time in the sentence "+card.says("total"));
        check(card.part("topic ").getAccessibleContext().getAccessibleName().endsWith(", seçili"),"and chosen, in words");
        card.view.refresh();card.press("topic ");same("Hafta 1 sa 10 dk · günde 35 dk",card.says("total"),"a second press shows everything");
        card.host.dispose();
    }
    private static double luminance(int rgb){return .2126*(rgb>>16&255)+.7152*(rgb>>8&255)+.0722*(rgb&255);}
    /** In the middle of a day, so many points above the ground. */
    private static int pixel(Shown card,int day,int above){
        return draw(card.shell,1).getRGB(22+34*day+17,210-above);
    }
    /** One quiet mark for a day without time, a fainter one before the first record, none for a day to come. */
    private static void marks(){
        var history=history();log(history,DAY.minusDays(2),9,0,60,"");
        var card=Shown.of(history,0,at(DAY,14,0));card.press("day2");
        double unknown=luminance(pixel(card,0,3)),known=luminance(pixel(card,3,3)),coming=luminance(pixel(card,5,3)),nothing=luminance(pixel(card,5,20));
        check(known>unknown+12&&unknown>nothing+12&&Math.abs(coming-nothing)<4,"marks %.0f %.0f %.0f %.0f".formatted(unknown,known,coming,nothing));
        card.host.dispose();
    }
    /** Reads every word in the hard states, in both languages and with a clock of twelve hours. */
    private static void words(){
        var many=history();for(int i=0;i<16;i++)log(many,DAY,5+i/3,i%3*20,19,"Konu "+(i+1));
        var empty=history();
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            for(int goal:new int[]{0,1,137,1439})for(var history:List.of(longer(),many,empty)){
                var card=Shown.of(history,goal,at(DAY,23,50));
                for(String view:List.of("week","hours"))for(int i=0;i<2;i++){
                    card.press("week");
                    for(int day=0;day<7;day++){
                        card.press("week");card.press("day"+day);card.press(view);
                        // A long name ends with three dots, as in every card.
                        var faults=CardWordsTest.look("rhythm","used",card.shell).faults();
                        check(faults.isEmpty(),"words "+mode+" goal "+goal+" "+view+" "+card.says("date")+" "+faults);
                    }
                    card.press("week");if(card.part("before").isEnabled())card.press("before");
                }
                card.press("edit");var page=card.shell;
                check(CardWordsTest.look("rhythm","used",page).faults().isEmpty(),"words of the editor "+mode);
                ((JTextField)find(page,"minutes")).setText("x");check(CardWordsTest.look("rhythm","used",page).faults().isEmpty(),"words of a mistake "+mode);
                card.host.dispose();
            }
        }
        Ui.activate(Ui.Mode.TR);
    }
    /** The list keeps the day that it was opened for, and the way back. */
    private static void intervals(){
        var card=Shown.of(weeks(),0,at(DAY,14,0));card.press("day1");card.view.intervals();Cards.layout(card.shell);
        same("29 Aralık Salı",card.says("heading"),"the day of the list");same("2 sa 15 dk",card.says("net"),"its time");
        card.press("back");same("29 Ara Sal",card.says("date"),"back on the same day");
        card.press("day3");card.view.intervals();check(find(card.shell,"rows")==null,"no list for a day without time");card.host.dispose();
    }
    public static void main(String[] args)throws Exception{
        root=Files.createTempDirectory("orbit-study-");
        try{
            model();guides();var failure=new Throwable[1];
            SwingUtilities.invokeAndWait(()->{
                Ui.activate(Ui.Mode.TR);
                try{value();still();walking();goal();topics();marks();intervals();words();}catch(Throwable t){failure[0]=t;}
            });
            if(failure[0]!=null)throw new AssertionError(failure[0].getMessage(),failure[0]);
            System.out.println("Study card · weeks, hours, guides, places, keyboard, goal, topics, marks and words in both languages passed");
        }finally{
            try(var all=Files.walk(root)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}
        }
    }
}
