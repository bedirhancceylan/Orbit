package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import java.util.function.Consumer;
import javax.imageio.ImageIO;
import javax.swing.*;
import static orbit.RhythmTest.*;

/** Optional visual audit of the study card in its hard states. No real readings, private profile or external services.
 * Arguments: a new folder, and TR or EN. */
public final class RhythmProof {
    /** The last day of a whole week, in the order of the region, and a Friday with days to come. */
    private static LocalDate last;
    private static final LocalDate FRIDAY=LocalDate.of(2027,1,1);
    private static final String LONG="Diferansiyel denklemler ve uygulamaları",OTHER="Bilgisayar mimarisi laboratuvarı";
    private record Look(String title,LocalDate today,int goal,TimeHistory history,Consumer<JComponent> act){}
    private static long at(LocalDate day,int hour,int minute){return day.atTime(hour,minute).atZone(Z).toInstant().toEpochMilli();}
    private static void log(TimeHistory history,LocalDate day,int hour,int minute,int minutes,String topic){
        long from=at(day,hour,minute);
        history.save(new TimeHistory.Entry(UUID.randomUUID().toString(),from,from+minutes*MIN,topic));
    }
    private static Path root;
    private static int folders;
    private static TimeHistory history(){return new TimeHistory(root.resolve(""+folders++));}
    /** Hours and topics as somebody studies them. */
    static TimeHistory full(String first,String second){
        var history=history();var monday=last.minusDays(6);
        log(history,monday.minusDays(4),9,0,70,first);
        log(history,monday,9,0,48,"");
        log(history,monday.plusDays(1),9,0,63,first);log(history,monday.plusDays(1),13,0,42,second);
        log(history,monday.plusDays(2),9,0,47,second);log(history,monday.plusDays(2),13,0,32,"");
        log(history,monday.plusDays(3),9,0,46,first);log(history,monday.plusDays(3),9,46,38,second);log(history,monday.plusDays(3),13,0,56,first);
        log(history,monday.plusDays(4),9,0,58,"");log(history,monday.plusDays(5),10,0,35,second);
        log(history,last,9,0,57,first);log(history,last,13,0,38,second);
        return history;
    }
    private static TimeHistory many(int count){
        var history=history();
        for(int i=0;i<count;i++)log(history,last,6+i/3,i%3*20,19,"T"+(i+1));
        return history;
    }
    private static TimeHistory single(int minutes,String... topics){
        var history=history();
        for(int i=0;i<topics.length;i++)log(history,FRIDAY.minusDays(2),8+i*minutes/60/topics.length,0,minutes/topics.length,topics[i]);
        return history;
    }
    private static String day(LocalDate date){return "day"+Rhythm.opening(date,Ui.first()).until(date).getDays();}
    private static Consumer<JComponent> press(String... names){return card->{for(String name:names)click(card,name);};}
    private static List<Look> looks(){
        var all=new ArrayList<Look>();
        var full=full("CS 301","CS 310");
        all.add(new Look("Week, goal reached",last,90,full,press()));
        all.add(new Look("Another day",last,240,full,press(day(last.minusDays(3)))));
        all.add(new Look("No goal, a day without topics",last,0,full,press(day(last.minusDays(2)))));
        all.add(new Look("First use",last,0,history(),press()));
        all.add(new Look("Hours",last,90,full,press("hours")));
        all.add(new Look("One topic",last,90,full,press(day(last.minusDays(3)),"topic cs 310")));
        all.add(new Look("Hours, one topic",last,90,full,press(day(last.minusDays(3)),"topic cs 301","hours")));
        all.add(new Look("The week before",last,90,full,press("before")));
        all.add(new Look("One long day",FRIDAY,0,single(308,""),press()));
        all.add(new Look("Day before the first record",FRIDAY,120,single(308,""),press(day(FRIDAY.minusDays(4)))));
        all.add(new Look("A day to come",FRIDAY,120,single(308,""),press(day(FRIDAY.plusDays(1)))));
        all.add(new Look("Twelve hours",FRIDAY,600,single(695,"Diferansiyel","Mekanik"),press(day(FRIDAY.minusDays(2)))));
        all.add(new Look("Long names",last,90,full(LONG,OTHER),press()));
        all.add(new Look("Long name chosen",last,90,full(LONG,OTHER),press(day(last.minusDays(3)),"topic "+StudyTopics.id(LONG))));
        all.add(new Look("Sixteen topics",last,0,many(16),press()));
        all.add(new Look("Sixteen topics, next ones",last,0,many(16),press("more")));
        all.add(new Look("Times of a day",last,90,full(LONG,"CS 310"),press(day(last.minusDays(3)))));
        all.add(new Look("Goal",last,90,full,press("edit")));
        all.add(new Look("Goal, wrong",last,90,full,card->{click(card,"edit");((JTextField)find(card,"minutes")).setText("1441");}));
        var gap=single(308,"");log(gap,FRIDAY.minusDays(23),9,0,50,"");
        all.add(new Look("An empty week",FRIDAY,90,gap,press("before","before")));
        all.add(new Look("The week of the first record",FRIDAY,90,gap,press("before","before","before")));
        return all;
    }
    /** Dark like a desktop at night, with the name of each state above its card. */
    private static BufferedImage page(List<Look> looks,double scale,int columns,boolean titles){
        int step=344,high=titles?352:344,rows=(looks.size()+columns-1)/columns;
        var page=new BufferedImage((int)((columns*step+24)*scale),(int)((rows*high+24)*scale),BufferedImage.TYPE_INT_RGB);
        var g=page.createGraphics();g.setColor(new Color(0x4b4f58));g.fillRect(0,0,page.getWidth(),page.getHeight());
        for(int i=0;i<looks.size();i++){
            var look=looks.get(i);long now=at(look.today,14,20);
            Tools.time=Clock.fixed(Instant.ofEpochMilli(now),Z);
            var host=new Tools.Card("rhythm",new Properties(),()->{throw new AssertionError();},false);
            new RhythmCard(host,Rhythm.Goal.sample(look.goal),day->Rhythm.week(look.history,List.of(),Z,now,false,day,Ui.first()));
            var shell=new Cards.Surface(host,0);shell.setSize(WidgetSize.SQUARE.size());Cards.layout(shell);look.act.accept(shell);Cards.layout(shell);
            if(look.title.equals("Times of a day"))list(host);
            var part=(Graphics2D)g.create();part.scale(scale,scale);part.translate(24+i%columns*step,24+i/columns*high);
            if(titles){part.setFont(CardStyle.font(Font.PLAIN,11));part.setColor(Color.WHITE);part.drawString(look.title,8,-5);}
            Cards.quality(part);shell.printAll(part);part.dispose();host.dispose();
        }
        Tools.time=Clock.systemDefaultZone();g.dispose();return page;
    }
    /** What the menu does, without a window for it. */
    private static void list(Tools.Card host){((RhythmCard)host.getComponent(0)).intervals();Cards.layout(host);}
    public static void main(String[] args)throws Exception{
        Path folder=Files.createDirectories(Path.of(args[0]));
        String mode=args.length>1?args[1]:"TR";
        root=Files.createTempDirectory("orbit-sample-");
        try{SwingUtilities.invokeAndWait(()->{
            Ui.activate(Ui.Mode.valueOf(mode));last=Rhythm.opening(LocalDate.of(2026,12,21),Ui.first()).plusDays(6);
            try{
                var looks=looks();
                ImageIO.write(page(looks,2,5,true),"png",folder.resolve("durumlar-"+mode.toLowerCase(Locale.ROOT)+".png").toFile());
                for(double scale:new double[]{1,1.25,1.5,2})
                    ImageIO.write(page(List.of(looks.get(1),looks.get(4),looks.get(12)),scale,3,false),"png",folder.resolve("olcek-"+(int)(scale*100)+"-"+mode.toLowerCase(Locale.ROOT)+".png").toFile());
            }catch(java.io.IOException failure){throw new java.io.UncheckedIOException(failure);}
        });}finally{try(var walk=Files.walk(root)){for(Path p:walk.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}}
    }
}
