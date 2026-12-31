package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.time.*;
import java.util.HashSet;
import java.util.Properties;
import java.util.concurrent.atomic.AtomicInteger;
import javax.swing.*;

/** Headless and offline. Only synthetic values and in-memory Swing surfaces. */
public final class ToolsTest {
    static void check(boolean ok,String reason){if(!ok)throw new AssertionError(reason);}
    static void near(double x,double y){check(Math.abs(x-y)<1e-8,"Expected "+y+", got "+x);}
    static void invalid(Runnable f){try{f.run();throw new AssertionError("Invalid input accepted");}catch(IllegalArgumentException expected){}}
    static void layout(Container root){
        root.doLayout();
        for(Component child:root.getComponents())if(child instanceof Container sub)layout(sub);
    }
    static <T> T find(Container root,Class<T> type,String label){
        for(Component child:root.getComponents()){
            if(type.isInstance(child)&&(label==null||child instanceof JButton b&&(label.equals(b.getText())||label.equals(b.getAccessibleContext().getAccessibleName()))))return type.cast(child);
            if(child instanceof Container sub){T match=find(sub,type,label);if(match!=null)return match;}
        }
        return null;
    }
    static void render(){
        var kinds=Tools.kinds();check(kinds.size()==new HashSet<>(kinds).size()&&kinds.size()>=24,"Catalog");
        for(String kind:kinds)for(boolean preview:new boolean[]{false,true}){
            Properties p=new Properties();
            p.setProperty("unit","-999");p.setProperty("period","1000");p.setProperty("target","?");
            AtomicInteger changes=new AtomicInteger();
            JComponent card=Tools.create(kind,p,changes::incrementAndGet,preview);
            Dimension size=Tools.size(kind);check(!Tools.name(kind).isBlank()&&!Tools.category(kind).isBlank(),"Metadata");
            check((size.equals(WidgetSize.WIDE.size())||size.equals(WidgetSize.SQUARE.size()))&&card.getPreferredSize().equals(size),kind+" size");
            card.setSize(size);layout(card);
            BufferedImage image=new BufferedImage(size.width,size.height,BufferedImage.TYPE_INT_ARGB);
            Graphics2D context=image.createGraphics();card.printAll(context);context.dispose();
            int painted=0;
            for(int x=0;x<size.width;x+=2)for(int y=0;y<size.height;y+=2)if((image.getRGB(x,y)>>>24)>0)painted++;
            check(painted>60,kind+" blank");check(changes.get()==0,kind+" writes at construction");
            Tools.dispose(card);Tools.dispose(card);
        }
        Properties note=new Properties();JComponent card=Tools.create("note",note,()->{},false);
        find(card,JTextArea.class,null).setText("Ders · bilgisayar bilimi");Tools.dispose(card);
        check(note.getProperty("text").equals("Ders · bilgisayar bilimi"),"Save note");
        Properties cups=new Properties();card=Tools.create("water",cups,()->{},false);
        find(card,JButton.class,"+ Bardak").doClick(0);check("1".equals(cups.getProperty("cups")),"Water add");
        find(card,JButton.class,"− Geri al").doClick(0);check("0".equals(cups.getProperty("cups")),"Water undo");
        Tools.dispose(card);
        Properties tasks=new Properties();tasks.setProperty("item.0","0Ders");tasks.setProperty("item.size","1");
        card=Tools.create("tasks",tasks,()->{},false);
        find(card,JButton.class,"○   Ders").doClick(0);check(tasks.getProperty("item.0").equals("1Ders"),"Check task");
        find(card,JButton.class,"Listeden kaldır").doClick(0);check(!tasks.containsKey("item.0"),"Remove task");
        find(card,JButton.class,"Geri al").doClick(0);check("1Ders".equals(tasks.getProperty("item.0")),"A removed task comes back");Tools.dispose(card);
    }
    public static void main(String[] args)throws Exception{
        SwingUtilities.invokeAndWait(ToolsTest::render);
        near(ToolWork.evaluate("1+2×3"),7);near(ToolWork.evaluate("(-1,5+5) / 2"),1.75);
        near(ToolWork.evaluate("200*25%"),50);invalid(()->ToolWork.evaluate("1/0"));invalid(()->ToolWork.evaluate("2+"));
        invalid(()->ToolWork.evaluate("(".repeat(170)));invalid(()->ToolWork.safeURL("file:///x"));
        invalid(()->ToolWork.safeURL("https://user:pass@example.invalid"));ToolWork.safeURL("https://example.invalid/");
        for(int i=0;i<8;i++)near(ToolWork.convert(ToolWork.convert(17,i,false),i,true),17);
        near(ToolWork.convert(0,3,false),32);
        for(boolean url:new boolean[]{true,false})check("Çağrı +/= %".equals(ToolWork.encode(ToolWork.encode("Çağrı +/= %",url,false),url,true)),"UTF-8");
        near(ToolTime.progress(ZonedDateTime.parse("2026-03-29T12:00:00+02:00[Europe/Berlin]"),0),11.0/23);
        near(ToolTime.progress(ZonedDateTime.parse("2026-10-25T12:00:00+01:00[Europe/Berlin]"),0),13.0/25);
        near(ToolVisual.moonPhase(Instant.ofEpochSecond(947182440)),0);
        var cities=ToolOnline.cities("{\"results\":[{\"name\":\"Örnek\",\"latitude\":-45.1,\"longitude\":10,\"country\":\"Test\"}]}");
        check(cities.size()==1&&cities.get(0).name().startsWith("Örnek"),"City");near(cities.get(0).lat(),-45.1);
        var w=ToolOnline.weather("{\"current\":{\"temperature_2m\":-1,\"relative_humidity_2m\":69,\"wind_speed_10m\":8.3}}");
        near(w.temp(),-1);check(w.humidity()==69&&w.wind()==8,"Weather");
        var data=ToolOnline.rates("<Cube time='2025-01-01'><Cube currency='TRY' rate='40'/><Cube currency='USD' rate='1'/><Cube currency='GBP' rate='.75'/></Cube>");
        check(data.get("TRY").startsWith("40"),"Rates");
        System.out.println("Tools · "+Tools.kinds().size()+" cards × live/preview rasterization, state, arithmetic, DST, offline feeds passed");
    }
}
