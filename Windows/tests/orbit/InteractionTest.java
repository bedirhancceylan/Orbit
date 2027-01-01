package orbit;

import java.awt.*;
import java.awt.event.MouseEvent;
import java.io.File;
import java.nio.file.*;
import java.util.List;
import java.util.*;
import javax.swing.*;

/** Offline interactions with synthetic data only. Never opens files, sounds, accounts or Explorer. */
public final class InteractionTest {
    private static int checks;
    static void check(boolean value,String what){if(!value)throw new AssertionError(what);checks++;}
    static JButton button(Container root,String title){
        JButton b=ToolsTest.find(root,JButton.class,title);
        if(b==null)throw new AssertionError("Missing "+title);
        return b;
    }
    static JTextField field(Container root){return ToolsTest.find(root,JTextField.class,null);}
    static void click(JComponent c,int x,int y){
        c.dispatchEvent(new MouseEvent(c,MouseEvent.MOUSE_CLICKED,100,0,x,y,1,false,MouseEvent.BUTTON1));
        Cards.layout(c);
    }
    static void model(){
        Properties props=new Properties();
        var history=new TimeHistory(null);
        var timer=new TimeModel("timer",props,history);
        timer.toggle(1_000);long start=timer.deadline();
        check(timer.updateDurations(new long[]{360_000},61_000),"extend");
        check(timer.running()&&timer.deadline()==start+60_000&&timer.elapsed(61_000)==60_000,"running deadline");
        var snapshot=(Properties)props.clone();
        check(!timer.updateDurations(new long[]{60_000},61_000)&&snapshot.equals(props),"cannot erase elapsed");
        check(!timer.updateDurations(new long[]{100_000_000},61_000)&&snapshot.equals(props),"overflow");
        check(!timer.updateDurations(new long[]{500_000},start+60_000)&&snapshot.equals(props),"expired race");
        timer.toggle(64_000);
        check(timer.updateDurations(new long[]{300_000},71_000),"edit paused");
        var restored=new TimeModel("timer",props,history);
        check(!restored.running()&&restored.active()&&restored.value(111_111)==237_000,"pause survives reload");
        restored.toggle(120_000);restored.expire(357_000);
        check(restored.done()&&restored.updateDurations(new long[]{90_000},358_000)&&!restored.done()&&restored.value(358_000)==90_000,"restart after finish");
        props.clear();var focus=new TimeModel("pomodoro",props,history);
        focus.toggle(1_000);String segment=props.getProperty("time.segment");
        check(focus.updateDurations(new long[]{2_000_000,300_000,900_000},360_000)&&segment.equals(props.getProperty("time.segment")),"segment kept");
        focus.skip(365_000);
        check(focus.updateDurations(new long[]{1_500_000,600_000,900_000},400_000),"edit break");
        check(focus.running()&&focus.phase()==1&&focus.elapsed(400_000)==35_000&&focus.length()==600_000,"break kept");
        snapshot=(Properties)props.clone();
        check(!focus.updateDurations(new long[]{1_500_000,700_000,0},400_000)&&snapshot.equals(props),"no partial save");
        check(!new TimeModel("stopwatch",new Properties(),history).updateDurations(new long[]{60_000},1_000),"watch has no duration");
    }
    static void editors(){
        for(String key:List.of("timer","ink.timer","pomodoro","ink.pomodoro")){
            boolean focus=key.contains("pomodoro");
            {
                Properties state=new Properties();
                int[] saves={0};
                JComponent view=Cards.create(key,state,()->saves[0]++,false);view.setSize(Cards.size(key));
                int x=140;click(view,x,60);
                check(TimeCards.editing(view),"inline "+key);
                check(field(view).getWidth()>49,"field width");
                button(view,"+1").doClick(0);button(view,"Ses").doClick(0);Cards.layout(view);
                check(button(view,"Dinle").getHeight()>16,"sound fits");
                button(view,"Vazgeç").doClick(0);
                check(!TimeCards.editing(view)&&state.isEmpty()&&saves[0]==0,"cancel leaves card untouched");
                click(view,x,60);field(view).setText("0:99");button(view,"Uygula").doClick(0);
                check(TimeCards.editing(view)&&state.isEmpty(),"invalid duration");
                field(view).setText("27:30");button(view,focus?"Konu":"Etiket").doClick(0);
                field(view).setText("Örnek");button(view,"Uygula").doClick(0);
                check(!TimeCards.editing(view)&&"1650000".equals(state.getProperty("time.duration0"))&&"Örnek".equals(state.getProperty("time.label"))&&saves[0]==1,"save once");
                click(view,56,Ink.pick(key)?128:56);
                check("running".equals(state.getProperty("time.state")),"start");
                String started=state.getProperty("time.start");
                click(view,x,60);button(view,"+1").doClick(0);button(view,"Uygula").doClick(0);
                check("1710000".equals(state.getProperty("time.duration0"))&&started.equals(state.getProperty("time.start"))&&"running".equals(state.getProperty("time.state")),"live edit");
                Cards.dispose(key,view);
            }
        }
    }
    static void files(Path base){
        check(FileShelf.accepts(TransferHandler.COPY_OR_MOVE)&&!FileShelf.accepts(TransferHandler.MOVE),"never move");
        int[] saves={0};var data=new Properties();
        var c=new Tools.Card("files",data,()->saves[0]++,false);FileShelf shelf=new FileShelf(c);
        var first=base.resolve("Rapor.pdf").toFile();var second=base.resolve("Proje").toFile();
        check(c.getTransferHandler()!=null,"local drop");
        check(shelf.append(List.of(first,second,first))&&saves[0]==1&&"2".equals(data.getProperty("item.size")),"one batch write");
        check(!shelf.append(List.of(first))&&!shelf.append(List.of(new File("not-absolute")))&&saves[0]==1,"reject duplicate and relative");
        var copy=(Properties)data.clone();
        check(!shelf.append(List.of(base.resolve("Other").toFile(),"url"))&&copy.equals(data),"atomic invalid batch");
        check(!shelf.append(Collections.nCopies(501,first))&&copy.equals(data),"bounded list");
        field(c).setText("rapor");
        check(ToolsTest.find(c,JButton.class,"Rapor.pdf")!=null&&ToolsTest.find(c,JButton.class,"Proje")==null,"local search");
        shelf.remove(0);check(second.getPath().equals(data.getProperty("item.0"))&&saves[0]==2,"only local reference removed");
        shelf.restore();check(copy.equals(data)&&saves[0]==3,"undo order");
        c.dispose();check(!shelf.append(List.of(base.resolve("Unused").toFile()))&&copy.equals(data),"closed");
        var demo=Tools.create("files",new Properties(),()->{throw new AssertionError("preview write");},true);
        check(demo.getTransferHandler()==null,"no preview drop");Tools.dispose(demo);
    }
    static void entries(){
        for(String key:List.of("tasks","ink.tasks","reading")){
            Properties p=new Properties();var view=Cards.create(key,p,()->{},false);
            var draft=field(view);
            boolean url=key.equals("reading");
            if(url){
                draft.setText("file:///not-a-link");draft.postActionEvent();
                check(p.isEmpty()&&!draft.getText().isBlank(),"invalid URL stays in draft");
            }
            String value=url?"https://example.org/":"Test";
            draft.setText(value);draft.postActionEvent();
            check("1".equals(p.getProperty("item.size"))&&(url?value:"0"+value).equals(p.getProperty("item.0"))&&draft.getText().isEmpty(),"Enter saves "+key);
            Cards.dispose(key,view);
        }
    }
    /** A row is one plate. Its commands stand beside it as words and signs. */
    static void rows(){
        for(String key:List.of("tasks","files","reading","apps")){
            var view=Cards.create(key,CardWordsTest.used(key),()->{},false);view.setSize(Cards.size(key));Cards.layout(view);
            var list=ToolsTest.find(view,RowList.class,null);
            check(list.row(0)!=null&&plates((Container)list.row(0))==1,"one plate in a row of "+key);Cards.dispose(key,view);
        }
    }
    /** A countdown shows what is used every time. The rest waits in one menu, for the keyboard and a screen reader too. */
    static void more(){
        for(String key:List.of("pomodoro","ink.pomodoro","timer","ink.timer")){
            boolean focus=key.endsWith("pomodoro");
            var view=Cards.create(key,new Properties(),()->{},false);view.setSize(Cards.size(key));
            var said=new HashSet<String>();
            for(int y=1;y<view.getHeight();y+=3)for(int x=1;x<view.getWidth();x+=3)
                said.add(view.getToolTipText(new MouseEvent(view,MouseEvent.MOUSE_MOVED,1,0,x,y,0,false)));
            check(said.contains("Kart işlemleri")&&said.contains("Başlat / devam et"),"on the card "+key+" "+said);
            check(said.containsAll(focus?List.of("Konuya göre günlük çalışma","25/5 dk","50/10 dk"):List.of("1 dk","3 dk","5 dk","10 dk","25 dk")),"every choice of a length "+key+" "+said);
            check(!said.contains("Sıfırla")&&!said.contains("Sonraki aşamaya geç"),"not on the card "+key+" "+said);
            var menu=new ArrayList<String>();
            for(var part:TimeCards.more(view).getComponents())menu.add(part instanceof JMenuItem item?item.getText():"-");
            check(menu.equals(focus?List.of("Süre, konu ve alarm sesi","Sonraki aşamaya geç","-","Sıfırla"):List.of("Süre, etiket ve alarm sesi","-","Sıfırla")),"in the menu "+menu);
            for(String stroke:List.of("CONTEXT_MENU","shift F10"))check(view.getActionForKeyStroke(KeyStroke.getKeyStroke(stroke))!=null,"menu of the keyboard "+stroke);
            var words=new ArrayList<String>();var actions=view.getAccessibleContext().getAccessibleAction();
            for(int i=0;i<actions.getAccessibleActionCount();i++)words.add(actions.getAccessibleActionDescription(i));
            check(words.contains("Sıfırla")&&words.contains("Sonraki aşamaya geç")==focus,"every command for a screen reader "+words);
            if(focus){
                ((JMenuItem)TimeCards.more(view).getComponent(1)).doClick(0);
                check(view.getAccessibleContext().getAccessibleName().startsWith("Mola"),"the next stage "+view.getAccessibleContext().getAccessibleName());
            }
            ((JMenuItem)TimeCards.more(view).getComponent(0)).doClick(0);check(TimeCards.editing(view),"the editor");
            Cards.dispose(key,view);
        }
        // The stopwatch shows all it has, and each command once.
        var watch=Cards.create("stopwatch",new Properties(),()->{},false);watch.setSize(Cards.size("stopwatch"));check(TimeCards.more(watch).getComponentCount()==0,"no menu");
        var above=new HashSet<String>();var row=new HashSet<String>();
        for(int y=1;y<watch.getHeight();y+=3)for(int x=1;x<watch.getWidth();x+=3)
            (y<111?above:row).add(watch.getToolTipText(new MouseEvent(watch,MouseEvent.MOUSE_MOVED,1,0,x,y,0,false)));
        check(row.equals(Set.of("Sıfırla","Tur kaydet","Tur sürelerini gör"))&&above.equals(Set.of("Başlat / devam et")),"one place for each "+above+" "+row);
        Cards.dispose("stopwatch",watch);
    }
    static void weather(){
        String current="\"current\":{\"temperature_2m\":9.2,\"relative_humidity_2m\":62,\"wind_speed_10m\":8.3}";
        String hourly="\"hourly\":{\"time\":[\"2026-02-03T23:00\",\"2026-02-04T00:00\"],\"temperature_2m\":[9.2,8.1],\"precipitation_probability\":[15,42]}";
        var result=ToolOnline.weather("{"+current+","+hourly+"}");
        check(result.hours().size()==2&&result.hours().get(1).label().equals("00:00"),"city midnight");
        check(ToolOnline.weather("{"+current+"}").hours().isEmpty(),"legacy response");
        check(ToolOnline.weather("{"+current+","+hourly.replace("[15,42]","[15,null]")+"}").hours().isEmpty(),"missing hourly value");
        check(ForecastStrip.unpack(ForecastStrip.pack(result.hours())).equals(result.hours()),"local forecast cache");
        check(ForecastStrip.unpack("arbitrary").isEmpty(),"invalid cache");
        Properties state=new Properties();state.setProperty("date","08.30");state.setProperty("hours",ForecastStrip.pack(result.hours()));
        var widget=Tools.create("weather",state,()->{throw new AssertionError("inspection saved");},false);
        widget.setSize(Cards.size("weather"));Cards.layout(widget);
        var strip=ToolsTest.find(widget,ForecastStrip.class,null);
        check(strip.getWidth()>160&&strip.sample(-200)==0&&strip.sample(999)==1,"bounded scrub");
        var event=new MouseEvent(strip,MouseEvent.MOUSE_PRESSED,0,0,strip.getWidth()-2,32,1,false,MouseEvent.BUTTON1);
        check(CardGestures.owns(event),"move disabled on chart");strip.dispatchEvent(event);
        var credit=button(widget,"Open-Meteo ↗");
        check(strip.selected()==1&&credit.isVisible(),"local inspection and source");
        check(credit.getToolTipText().contains("Open-Meteo · CC BY 4.0")
            && credit.getToolTipText().equals(credit.getAccessibleContext().getAccessibleName()),"accessible source and license");
        Tools.dispose(widget);
        // With a forecast the card has one command. The name of the city leads to another one, and the values keep their place.
        state.setProperty("city","İzmir · Türkiye");
        widget=Tools.create("weather",state,()->{throw new AssertionError("inspection saved");},false);widget.setSize(Cards.size("weather"));Cards.layout(widget);
        check(plates(widget)==1,"one plate");check(!button(widget,"Şehir seç").isVisible(),"no second command beside it");
        var place=button(widget,"İzmir");check(place.isVisible()&&place.getAccessibleContext().getAccessibleName().equals("İzmir · Türkiye, Şehir seç"),"the city in words");
        place.doClick(0);check(CardSheet.open(widget),"another city");CardSheet.leave(widget);check(!CardSheet.open(widget)&&button(widget,"İzmir").isVisible(),"back to the same city");
        Tools.dispose(widget);
        var empty=Tools.create("weather",new Properties(),()->{},false);check(button(empty,"Şehir seç").isVisible()&&plates(empty)==1,"the first city has a button");Tools.dispose(empty);
        var preview=Tools.create("weather",new Properties(),()->{},true);
        check(!button(preview,"Open-Meteo ↗").isVisible(),"no credit for synthetic data");Tools.dispose(preview);
    }
    /** Visible buttons that stand out with a plate of their own. */
    private static int plates(Container root){
        int count=0;
        for(var child:root.getComponents()){
            if(!child.isVisible())continue;
            if(child instanceof JButton b&&b.getBackground().getAlpha()>0)count++;
            if(child instanceof Container c)count+=plates(c);
        }
        return count;
    }
    public static void main(String[] args)throws Exception{
        Path base=Files.createTempDirectory("orbit-actions-");
        try{SwingUtilities.invokeAndWait(()->{model();editors();files(base);entries();rows();more();weather();});}
        finally{Files.delete(base);}
        System.out.println("Interactions · "+checks+" checks passed");
    }
}
