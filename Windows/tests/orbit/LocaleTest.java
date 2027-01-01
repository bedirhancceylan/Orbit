package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import javax.swing.*;
import static orbit.ToolsTest.check;
import static orbit.ToolsTest.find;

/** System language and format can differ. No changes to system preferences,
 * network calls, live hardware samples or authentic workspace data. */
public final class LocaleTest {
    private static final Locale TR=Ui.TR,US=Locale.US,DE=Locale.GERMANY;
    private static final LocalDateTime REFERENCE=LocalDateTime.of(2026,12,29,14,5);
    private static void system(){
        var trUs=new Ui.SystemChoice(List.of(TR),TR,US,true,DayOfWeek.SUNDAY,true);
        var enTr=new Ui.SystemChoice(List.of(US),US,TR,false,DayOfWeek.MONDAY,false);
        var german=new Ui.SystemChoice(List.of(DE),DE,DE,false,DayOfWeek.MONDAY,false);
        var both=Ui.options("de-DE,tr-TR|false|1|true",german);
        check(both.reduce()&&both.first()==DayOfWeek.MONDAY,"local options");
        check(Ui.options("bad",german)==german,"restricted system fallback");
        Ui.apply(Ui.resolve(Ui.Mode.SYSTEM,trUs));
        check(!Ui.en()&&Ui.format().equals(US)&&Ui.clock(REFERENCE).startsWith("2:05")&&
            Ui.date(REFERENCE).startsWith("Salı, Aralık")&&Ui.weekdays()[0].equals("Pa")&&
            Ui.percent(75).equals("75%")&&ToolOnline.number("3,2").equals("3.2"),"tr + US");
        Ui.apply(Ui.resolve(Ui.Mode.SYSTEM,enTr));
        check(Ui.en()&&Ui.format().equals(TR)&&Ui.clock(REFERENCE).equals("14:05")&&
            Ui.date(REFERENCE).equals("29 December Tuesday")&&Ui.percent(75).equals("%75"),"en + TR");
        check(Ui.resolve(Ui.Mode.SYSTEM,german).words()==Locale.ENGLISH,"unsupported");
        check(Ui.resolve(Ui.Mode.SYSTEM,both).words().equals(TR),"second supported");
        check(Ui.resolve(Ui.Mode.SYSTEM,Ui.options("|true|0|false",trUs)).words().equals(TR),"display fallback");
        check(Ui.resolve(Ui.Mode.EN,german).format().equals(US),"explicit English");
        check(Ui.resolve(Ui.Mode.TR,trUs).format().equals(TR),"explicit Turkish");
        var uk=new Ui.SystemChoice(List.of(TR),TR,Locale.UK,false,DayOfWeek.MONDAY,false);
        check(Ui.resolve(Ui.Mode.EN,uk).format().equals(Locale.UK)&&!Ui.resolve(Ui.Mode.EN,uk).amPm(),"region preserved");
        for(Ui.Mode mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            boolean en=mode==Ui.Mode.EN;
            Ui.apply(Ui.resolve(mode,german));
            check(Ui.date(REFERENCE).equals(en?"Tuesday, December 29":"29 Aralık Salı"),"named day");
            check(Ui.clock(REFERENCE).equals(en?"2:05 PM":"14:05"),"clock");
            check(Ui.percent(75).equals(en?"75%":"%75"),"percent");
            check(MeterCard.amount(9.8).equals(en?"9.8":"9,8")&&MeterCard.amount(16).equals("16")&&MeterCard.amount(15.98).equals("16"),"RAM");
            check(ToolOnline.humidity("Nem  %62").equals(en?"Humidity  62%":"Nem  %62"),"stored weather");
            check(Ui.input(false).parse(Ui.input(false).format(REFERENCE),LocalDateTime::from).equals(REFERENCE),"date input");
            for(String key:Ink.catalog){
                String name=Ink.title(key);
                check(!name.isBlank()&&(!en||!name.equals(Ink.originalTitle(key))),"title "+key);
            }
            Set<String> spoken=new HashSet<>();
            for(int i=0;i<1440;i++){
                var t=LocalTime.ofSecondOfDay(i*60L);
                check(spoken.add(ToolTime.hours(t)+" "+ToolTime.minutes(t)),"ambiguous "+t);
            }
            if(en){
                check(ToolTime.minutes(LocalTime.MIDNIGHT).endsWith("AM"),"midnight");
                check(ToolTime.minutes(LocalTime.NOON).endsWith("PM"),"noon");
                check(ToolWork.counts("A day of learning",1).equals("4 Words · 17 Characters · 1 Line"),"one line");
            }
        }
        Ui.activate(Ui.Mode.TR);
    }
    private static void labels(Container root,String key){
        for(Component c:root.getComponents()){
            String value=c instanceof JLabel l?l.getText():c instanceof AbstractButton b?b.getText():null;
            if(value!=null&&!value.isBlank()&&Ui.en())check(value.equals(Ui.english(value)),"stale "+key+" "+value);
            if(c instanceof Container p)labels(p,key);
        }
    }
    private static void render(String key,JComponent live){
        var frame=new Cards.Surface(live,0);frame.setSize(Cards.size(key));Cards.layout(frame);
        labels(frame,key);
        var poster=Example.surface(key);
        try{
            for(var container:List.of(frame,poster))for(int scale:new int[]{1,2}){
                int width=container.getWidth(),height=container.getHeight();
                var img=new BufferedImage(width*scale,height*scale,BufferedImage.TYPE_INT_ARGB);
                var g=img.createGraphics();g.scale(scale,scale);container.printAll(g);g.dispose();
                check((img.getRGB(0,0)>>>24)==0&&(img.getRGB(width*scale/2,height*scale/2)>>>24)>0,key+" mask");
            }
        }finally{Cards.dispose(key,(JComponent)poster.getComponent(0));}
    }
    private static void live(Board board){
        var all=new LinkedHashMap<String,JComponent>();
        var edits=new AtomicInteger();
        for(String key:Ink.catalog){
            var p=new Properties();
            if(key.equals("timer"))p.setProperty("time.label","Ders");
            all.put(key,Cards.create(key,p,edits::incrementAndGet,false));
        }
        var app=new Orbit(board);var pane=app.content();pane.setSize(840,525);
        var menu=app.gallery;menu.active="Tümü";menu.refresh();Cards.layout(pane);Cards.layout(pane);
        menu.catalog.getViewport().setViewPosition(new Point(0,120));var old=menu.catalog.getViewport().getViewPosition();
        var calculator=find(all.get("calculator"),JTextField.class,null);
        calculator.setText("3,2 + 1");calculator.select(1,3);
        var input=find(all.get("note"),JTextArea.class,null);input.setText("Ders");input.select(1,3);
        var budgetCard=new Tools.Card("budget",new Properties(),()->{},false);
        var expenses=new Spending(budgetCard,()->YearMonth.of(2026,12));expenses.amount.setText("3,2");
        var model=new TimeModel("pomodoro",new Properties(),new TimeHistory(null));model.toggle(1000);
        var deadline=model.deadline();
        var editor=new TimeEditor(model,0,0,()->{},()->{});
        var duration=find(editor,JTextField.class,null);duration.setText("12:");duration.select(1,3);
        var tasks=new Tools.Card("tasks",new Properties(),()->{},false);
        tasks.data.setProperty("item.0","0Odak");tasks.data.setProperty("item.size","1");
        var list=new TaskList(tasks,()->1000L);list.choose(0);list.subject.setText("Odak");list.subject.select(0,2);
        int initial=edits.get();
        for(int i=0;i<10;i++){
            boolean en=(i&1)==0;
            app.language(en?Ui.Mode.EN:Ui.Mode.TR);
            Cards.layout(pane);Cards.layout(pane);
            check(menu.title.getText().equals(en?"All":"Tümü")&&menu.displayed().size()==48,"catalog relabel");
            check(menu.catalog.getViewport().getViewPosition().equals(old),"catalog scroll");
            check(find(pane,JButton.class,en?"Settings":"Ayarlar")!=null,"settings");
            check("er".equals(input.getSelectedText())&&input.getText().equals("Ders"),"note untouched");
            check("Od".equals(list.subject.getSelectedText())&&list.subject.getText().equals("Odak"),"task subject untouched");
            check("2:".equals(duration.getSelectedText())&&deadline==model.deadline(),"timer text and deadline");
            check(",2".equals(calculator.getSelectedText()),"calculator cursor");
            check(expenses.amount.getText().equals("3,2")&&expenses.save.getText().equals(en?"Add":"Ekle"),"budget");
            if(i<2)for(var pair:all.entrySet())render(pair.getKey(),pair.getValue());
            check(edits.get()==initial,"no writes on change");
            for(var c:all.values())if(c instanceof Tools.Card tool)check(!tool.busy(),"no background refresh");
        }
        app.language(Ui.Mode.EN);
        calculator.postActionEvent();check(calculator.getText().equals("4.2"),"prior editing locale");
        expenses.add();check(budgetCard.data.getProperty("m.2026-12.0").startsWith("3.2 "),"prior amount locale");
        check(menu.results("Tümü","zamanlayici").size()==2&&menu.results("Tümü","timer").size()==2,"bilingual search");
        for(var pair:all.entrySet())Cards.dispose(pair.getKey(),pair.getValue());
        budgetCard.dispose();tasks.dispose();editor.close();Ui.activate(Ui.Mode.TR);
    }
    public static void main(String[] args)throws Exception{
        var root=Files.createTempDirectory("orbit-languages-");Locale before=Locale.getDefault();
        try{
            try(Board fresh=new Board(root)){
                check(fresh.language==Ui.Mode.SYSTEM,"new installation");
                var legacy=fresh.snapshot();legacy.remove("language");fresh.save(legacy);
            }
            try(Board legacy=new Board(root)){
                check(legacy.language==Ui.Mode.TR,"existing installation");
                SwingUtilities.invokeAndWait(()->{system();live(legacy);});
                legacy.save(legacy.snapshot());
            }
            try(Board next=new Board(root)){check(next.language==Ui.Mode.EN,"persistent preference");}
            check(Locale.getDefault().equals(before),"VM locale unchanged");
        }finally{
            try(var walk=Files.walk(root)){for(Path p:walk.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(p);}
        }
        System.out.println("Languages · system priority, region, 1,440 minutes, 48 surfaces, 10 switches, inputs, scroll, data and migration passed");
    }
}
