package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.util.*;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import javax.swing.*;

public final class HeatTest {
    private static void check(boolean ok,String what){if(!ok)throw new AssertionError(what);}
    private static void rejected(String line){
        try{HeatHub.parse(line);}catch(IOException expected){return;}
        throw new AssertionError(line);
    }
    private static void parsing() throws Exception {
        var r=HeatHub.parse("heat|612:870:1240|3182:0,301:3010");
        check(r.gpu()==61.2&&r.limit()==87&&r.fan()==1240,"graphics "+r);
        check(r.zone()==27.9||r.zone()==27.8,"an implausible zone is left out "+r);
        r=HeatHub.parse("heat|440:0:0,718:0:0|");
        check(r.gpu()==71.8&&Double.isNaN(r.limit())&&r.fan()==0&&Double.isNaN(r.zone()),"the warmest adapter "+r);
        r=HeatHub.parse("heat||");check(!r.any()&&Double.isNaN(r.gpu()),"nothing invented");
        r=HeatHub.parse("heat|0:870:900|0:0");check(!r.any(),"zero is not a measurement");
        r=HeatHub.parse("heat||318:0");check(r.zone()==44.9||r.zone()==44.8,"whole kelvin "+r);
        rejected("ok||");rejected("heat|1");rejected("heat|a:b:c|");rejected("heat|1:2|");rejected("heat||1:2:3");
        check(!HeatHub.SCRIPT.contains("\""),"one argument without quotes");
        check(HeatHub.SCRIPT.contains("\n'@\n")&&HeatHub.SCRIPT.length()<20_000,"here-string ends at the margin");
    }
    private static void colours(){
        // A colour means something. Until it is hot a temperature has none.
        for(double c=20;c<120;c+=.5)for(boolean graphics:new boolean[]{true,false}){
            var tone=HeatCard.tone(new HeatHub.Reading(c,95,0,c,-1),graphics);
            check(tone.equals(graphics&&c>=95?CardLook.CRITICAL:c>=HeatCard.HOT?CardLook.CAUTION:CardLook.TEXT),"colour of "+c+" "+graphics);
        }
        var hot=new HeatHub.Reading(88,87,0,60,-1);
        check(HeatCard.critical(hot,true)&&!HeatCard.critical(hot,false),"only the driver limit is critical");
        check(!HeatCard.critical(new HeatHub.Reading(110,Double.NaN,0,60,-1),true),"no limit, no alarm");
        check(HeatCard.graphics(hot,"")&&!HeatCard.graphics(hot,"zone"),"choice");
        check(!HeatCard.graphics(new HeatHub.Reading(Double.NaN,Double.NaN,0,60,-1),"gpu"),"missing graphics");
    }
    private static void curve(){
        var points=new ArrayList<Point2D>();double[] y={40,41,78,77,42,42,60};
        for(int i=0;i<y.length;i++)points.add(new Point2D.Double(i*10,y[i]));
        var flat=new PathIterator[]{HeatCard.curve(points).getPathIterator(null,.05)};double[] at=new double[6];
        for(;!flat[0].isDone();flat[0].next()){
            flat[0].currentSegment(at);check(at[1]>=39.99&&at[1]<=78.01,"no invented peak "+at[1]);
        }
        check(HeatCard.band(31.2,31.4)[1]-HeatCard.band(31.2,31.4)[0]>=8,"a calm line stays calm");
    }
    private static void history(){
        var hub=new HeatHub(()->{throw new AssertionError("no reader");},()->.4);
        for(int i=0;i<200;i++)hub.accept(new HeatHub.Reading(50+i%7,87,0,40,-1),i*5000L);
        var rows=hub.samples();
        check(rows.size()==61&&rows.get(60).time()-rows.get(0).time()==HeatHub.WINDOW,"five minutes "+rows.size());
        check(HeatCard.notes(rows,true)[1].equals("50 – 56°")&&HeatCard.notes(rows,true)[0].equals("Son 5 dk"),String.join(" ",HeatCard.notes(rows,true)));
        check(HeatCard.notes(rows,false)[0].equals(Ui.t("Sensör değeri değişmiyor"))&&HeatCard.notes(rows,false)[1].isEmpty(),"a frozen firmware value is named");
        hub.accept(new HeatHub.Reading(50,87,0,40,-1),0);check(hub.samples().size()==1,"clock moved back");
    }
    private static void faces() throws Exception {
        String folder=System.getProperty("orbit.heat");
        var none=new HeatHub.Reading(Double.NaN,Double.NaN,0,Double.NaN,.38);
        var critical=new ArrayList<>(HeatCard.example());critical.add(new HeatHub.Sample(310_000,new HeatHub.Reading(91,87,2980,46,-1)));
        Map<String,Object[]> all=new LinkedHashMap<>();
        all.put("graphics",new Object[]{HeatCard.example(),"",false});
        all.put("zone",new Object[]{HeatCard.example(),"zone",false});
        all.put("critical",new Object[]{critical,"",false});
        all.put("none",new Object[]{List.of(new HeatHub.Sample(0,none)),"",false});
        all.put("waiting",new Object[]{List.of(),"",false});
        all.put("failed",new Object[]{List.of(),"",true});
        var seen=new HashSet<Integer>();
        for(boolean english:new boolean[]{false,true})for(var e:all.entrySet()){
            SwingUtilities.invokeAndWait(()->Ui.activate(english?Ui.Mode.EN:Ui.Mode.TR));
            var image=new BufferedImage(600,280,BufferedImage.TYPE_INT_RGB);var g=image.createGraphics();
            g.scale(2,2);Cards.quality(g);g.translate(10,6);
            @SuppressWarnings("unchecked") var rows=(List<HeatHub.Sample>)e.getValue()[0];
            HeatCard.paint(g,280,128,CardMotion.of(new JPanel()),rows,(String)e.getValue()[1],(Boolean)e.getValue()[2],null);g.dispose();
            int ink=0,hash=1;
            for(int y=0;y<280;y++)for(int x=0;x<600;x++){int p=image.getRGB(x,y);hash=31*hash+p;if((p&0xffffff)!=0)ink++;}
            check(ink>300,e.getKey()+" is blank");check(seen.add(hash),e.getKey()+" repeats another state");
            if(folder!=null)javax.imageio.ImageIO.write(image,"png",new java.io.File(folder,"heat-"+e.getKey()+(english?"-en":"-tr")+".png"));
        }
        SwingUtilities.invokeAndWait(()->Ui.activate(Ui.Mode.TR));
    }
    private static void lifetime() throws Exception {
        // A card that is not on screen must never start the reader.
        var started=new AtomicInteger();
        SwingUtilities.invokeAndWait(()->{
            var hub=new HeatHub(()->{started.incrementAndGet();throw new AssertionError();},()->0.);
            var card=new Tools.Card("heat",new Properties(),()->{},false);
            hub.watch(card,()->{});hub.leave(card);
            var sample=new Tools.Card("heat",new Properties(),()->{},true);hub.join(sample,()->{throw new AssertionError("preview");});
        });
        check(started.get()==0,"hidden cards read nothing");
    }
    private static void computer() throws Exception {
        if(!System.getProperty("os.name","").startsWith("Windows"))return;
        var worker=new HeatHub.Worker();
        try{
            long from=System.nanoTime();var first=worker.read();long mid=System.nanoTime();var second=worker.read();
            System.out.printf("  this PC %s, first %d ms, next %d ms, then %s%n",first,(mid-from)/1_000_000,(System.nanoTime()-mid)/1_000_000,second);
        }finally{worker.close();}
    }
    public static void main(String[] args) throws Exception {
        SwingUtilities.invokeAndWait(()->Ui.activate(Ui.Mode.TR));
        parsing();colours();curve();history();faces();lifetime();computer();
        System.out.println("Heat · parsing, colours, curve, five minutes, 12 states and lifetime passed");
    }
}
