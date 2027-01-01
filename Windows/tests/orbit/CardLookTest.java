package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** One look, one pace: what can be read, how a group arrives, and that a motion survives a second change half way. */
public final class CardLookTest {
    private static double light(Color c){
        double[] v={c.getRed()/255.,c.getGreen()/255.,c.getBlue()/255.};
        for(int i=0;i<3;i++)v[i]=v[i]<=.04045?v[i]/12.92:Math.pow((v[i]+.055)/1.055,2.4);
        return .2126*v[0]+.7152*v[1]+.0722*v[2];
    }
    static double contrast(Color a,Color b){return (Math.max(light(a),light(b))+.05)/(Math.min(light(a),light(b))+.05);}
    private static void colors(){
        for(var ink:List.of(CardLook.TEXT,CardLook.QUIET,CardLook.FAINT,CardLook.ACCENT,CardLook.CAUTION,CardLook.CRITICAL,CardLook.DATA))
            for(var ground:List.of(CardLook.GROUND,CardLook.RAISED))check(contrast(ink,ground)>4.5,"unreadable "+ink+" on "+ground+" "+contrast(ink,ground));
        check(contrast(CardLook.TEXT,CardLook.ACTIVE)>4.5&&contrast(CardLook.QUIET,CardLook.ACTIVE)>4.5,"words on a plate");
        for(var plate:List.of(CardLook.ACCENT,CardLook.DATA,CardLook.CAUTION,CardStyle.raised(CardLook.ACCENT)))check(contrast(CardLook.ON_ACCENT,plate)>4.5,"words on "+plate);
        // A surface gets lighter under the pointer, by one step and not by a jump.
        for(var plate:List.of(CardLook.GROUND,CardLook.RAISED,CardLook.ACTIVE,CardLook.ACCENT)){
            double lift=light(CardStyle.raised(plate))-light(plate);check(lift>0&&contrast(CardStyle.raised(plate),plate)<1.5,"one step from "+plate);
        }
        for(var role:CardLook.Role.values()){check(contrast(role.color,CardLook.GROUND)>4.5,"role "+role);check(!role.font.isBold(),"nothing is bold "+role);}
        for(int size=10;size<50;size++)check(!CardStyle.font(Font.BOLD,size).getFontName(Locale.ROOT).endsWith(" Bold"),"bold at "+size);
    }
    private static void pace(){
        double last=-1;
        for(int i=0;i<=1000;i++){double at=CardLook.ease(i/1000.);check(at>=last&&at<=1,"back at "+i);last=at;}
        check(CardLook.ease(0)==0&&CardLook.ease(1)==1&&CardLook.ease(.25)>.6&&CardLook.ease(.1)>.25,"fast at first "+CardLook.ease(.1)+" "+CardLook.ease(.25));
        // The curve of the cards at a few places, calculated on its own.
        for(double u:new double[]{.1,.3,.5,.7,.9}){
            double x=3*(1-u)*(1-u)*u*.23+3*(1-u)*u*u*.32+u*u*u,y=3*(1-u)*(1-u)*u+3*(1-u)*u*u+u*u*u;
            check(Math.abs(CardLook.ease(x)-y)<.01,"curve at "+x+" "+CardLook.ease(x)+" "+y);
        }
        long before=-1,gap=Long.MAX_VALUE;
        for(int i=0;i<10;i++){
            long wait=CardLook.wave(i,10);if(i>0){check(wait-before<gap&&wait>before,"gap "+i);gap=wait-before;}before=wait;
        }
        check(CardLook.wave(0,10)==0&&CardLook.wave(9,10)==CardLook.WAVE&&CardLook.wave(3,1)==0,"ends of the wave");
        check(CardLook.ARRIVE+CardLook.WAVE<=450_000_000L,"the whole card within half a second");
    }
    private static void travel(){
        var mark=new CardMotion.Track(true,.01);long ms=1_000_000;
        mark.to(10,0,true);check(mark.at(0)==10&&!mark.moving(0),"the first value simply stands there");
        mark.to(20,0,true);double most=0,last=10;
        for(int t=0;t<=600;t++){double at=mark.at(t*ms);check(Math.abs(at-last)<.35,"jump at "+t);last=at;most=Math.max(most,at);}
        check(last==20&&most>20&&most<20.3,"a little past the goal and back "+most);
        // A new goal half way: no jump and no stop, in place and in speed.
        mark.to(10,1000*ms,true);double at=mark.at(1080*ms),pace=(mark.at(1080*ms)-mark.at(1079*ms));
        mark.to(40,1080*ms,true);check(Math.abs(mark.at(1080*ms)-at)<1e-9,"place "+at+" "+mark.at(1080*ms));
        check(Math.abs(mark.at(1081*ms)-mark.at(1080*ms)-pace)<.02,"speed "+pace+" "+(mark.at(1081*ms)-mark.at(1080*ms)));
        check(mark.at(1800*ms)==40,"and arrives");
        mark.to(5,2000*ms,false);check(mark.at(2000*ms)==5,"without motion it is there at once");
        mark.to(5.004,2050*ms,true);check(!mark.moving(2050*ms),"what nobody sees is no motion");
        mark.to(Double.NaN,2100*ms,true);mark.to(7,2200*ms,true);check(mark.at(2200*ms)==7,"from nothing to a value");
        var tone=new CardMotion.Track(false,.002);tone.to(0,0,true);tone.to(1,0,true);
        check(tone.at(CardLook.CHANGE/4)>.6&&tone.at(CardLook.CHANGE)==1,"a light follows the curve");
    }
    private static void digits(){
        var g=new BufferedImage(200,80,BufferedImage.TYPE_INT_ARGB).createGraphics();Cards.quality(g);var font=CardLook.Role.HERO.font;
        var wheels=new RollingDigits();long ms=1_000_000;
        check(!wheels.set(g,font,"98.7",0,true)&&Arrays.equals(wheels.turns(0),new double[]{9,8,7}),"stands");
        check(wheels.set(g,font,"99.1",0,true),"rolls");
        double[] half=wheels.turns(20*ms);check(half[0]==9&&half[1]>8&&half[1]<9&&half[2]>7&&half[2]<11,"only what changes, and forward "+Arrays.toString(half));
        wheels.set(g,font,"98.5",20*ms,true);double[] turned=wheels.turns(20*ms);
        check(Math.abs(turned[1]-half[1])<1e-9&&Math.abs(turned[2]%10-half[2]%10)<1e-9,"turns around where it is "+Arrays.toString(turned));
        double[] end=wheels.turns(20*ms+CardLook.CHANGE);check(Math.abs(((end[2]%10)+10)%10-5)<1e-9&&end[1]==8,"and arrives "+Arrays.toString(end));
        wheels.set(g,font,"99.0",500*ms,true);end=wheels.turns(520*ms);check(end[1]>8&&end[2]%10>5,"up is forward for every wheel "+Arrays.toString(end));
        wheels.set(g,font,"98.9",900*ms,true);end=wheels.turns(920*ms);check(end[1]<9&&end[1]>8&&(end[2]+10)%10>9,"and down is back "+Arrays.toString(end));
        // A longer number: the tenths stay tenths, one wheel more in front.
        wheels.paint(g,Color.WHITE,0,60,1000*ms);wheels.set(g,font,"101.5",1000*ms,true);check(wheels.turns(1000*ms).length==4,"one more");
        check(!wheels.set(g,font,"—",1100*ms,false)&&wheels.turns(1100*ms).length==0,"no number, no wheel");
        // Whatever the digits are, they take the same room.
        check(Math.abs(RollingDigits.width(g,font,"8111.1")-RollingDigits.width(g,font,"8888.8"))<1e-9,"steady");
        wheels.set(g,font,"42",2000*ms,false);check(!wheels.running(2000*ms)&&Arrays.equals(wheels.turns(2000*ms),new double[]{4,2}),"without motion");
    }
    private static final class Desk extends JPanel{boolean away;@Override public boolean isShowing(){return !away;}}
    private static void once() throws Exception{
        var card=new Desk[1];
        SwingUtilities.invokeAndWait(()->{
            card[0]=new Desk();var motion=CardMotion.of(card[0]);
            check(motion.frame(false).arrive(0,3)==1&&!motion.running(),"nothing arrives without data");
            check(motion.frame(true).arrive(0,3)<.2&&motion.arrive(2,3)==0&&motion.running(),"the first data arrives as a wave");
        });
        Thread.sleep(600);
        SwingUtilities.invokeAndWait(()->{
            var motion=CardMotion.of(card[0]);check(motion.frame(true).arrive(2,3)==1&&!motion.running(),"and the clock stops");
            motion.share("bar",.2);check(motion.frame(true).share("bar",.8)<.3&&motion.running(),"a bar travels");
            // Hidden: what was on its way is there, and nothing is made up for later.
            card[0].away=true;check(motion.frame(true).share("bar",.5)==.5,"no motion that nobody sees");
            card[0].away=false;check(motion.frame(true).arrive(2,3)==1,"no second arrival");
            motion.frame(true).share("bar",.5);Ink.reduced=true;
            try{check(motion.frame(true).share("bar",.9)==.9&&CardMotion.of(new Desk()).frame(true).arrive(0,3)==1,"reduced");}finally{Ink.reduced=false;}
            TimeCards.privacy(true);try{check(motion.frame(true).share("bar",.1)==.1,"locked");}finally{TimeCards.privacy(false);}
            // Something rare is shown once: not at the first sight of it, not again while it lasts, and again after it was over.
            check(motion.frame(true).moment("full",true)==1&&motion.moment("other",false)==1,"what was so before is no event");
            check(motion.moment("other",true)<.1&&motion.running(),"the rare moment");motion.moment("full",false);check(motion.moment("full",true)<.1,"and the next one");
            card[0].away=true;motion.moment("other",false);check(motion.frame(true).moment("other",true)==1,"nobody was there");
            card[0].away=false;check(motion.frame(true).moment("other",true)==1,"so it is not caught up");
            for(int i=0;i<20;i++)check(CardMotion.glow(1,i,20)==0&&CardMotion.glow(.5,i,20)<=1,"no light after it");
            CardMotion.dispose(card[0]);check(motion.frame(true).share("bar",.9)==.9&&!motion.running(),"gone");
        });
    }
    private static void choice(){
        var asked=new ArrayList<Integer>();var parts=new Segments[1];parts[0]=new Segments(n->{asked.add(n);parts[0].choose(n);},"Hafta","Saatler");
        Ui.activate(Ui.Mode.TR);parts[0].part(1).doClick(0);parts[0].part(1).doClick(0);
        check(asked.equals(List.of(1))&&parts[0].chosen()==1,"asked once "+asked);
        check(parts[0].part(1).getAccessibleContext().getAccessibleName().equals("Saatler, seçili")&&parts[0].part(0).getAccessibleContext().getAccessibleName().equals("Hafta"),"in words");
        int wide=parts[0].getPreferredSize().width;Ui.activate(Ui.Mode.EN);check(parts[0].part(1).getText().equals("Hours")&&parts[0].getPreferredSize().width!=wide&&parts[0].chosen()==1,"fits the other language");
        Ui.activate(Ui.Mode.TR);
    }
    /** The plate of a button under the pointer and under a press. */
    private static void touch(){
        var button=new CardStyle.Button("Bağlan"){@Override public boolean isShowing(){return true;}};button.setSize(90,36);
        java.util.function.IntUnaryOperator at=x->{
            var image=new BufferedImage(90,36,BufferedImage.TYPE_INT_ARGB);var g=image.createGraphics();button.paint(g);g.dispose();return image.getRGB(x,18);
        };
        check((at.applyAsInt(8)&0xffffff)==(CardLook.RAISED.getRGB()&0xffffff)&&(at.applyAsInt(0)>>>24)>250,"at rest");
        button.getModel().setRollover(true);button.getModel().setArmed(true);button.getModel().setPressed(true);
        check((at.applyAsInt(0)>>>24)<250,"a press gives way at once");
        check((at.applyAsInt(8)&0xffffff)==(CardLook.ACTIVE.getRGB()&0xffffff),"and is raised");
        // The keyboard has no pointer over the button. It is back without a motion.
        button.getModel().setRollover(false);button.getModel().setPressed(false);button.getModel().setArmed(false);
        check((at.applyAsInt(0)>>>24)>250&&(at.applyAsInt(8)&0xffffff)==(CardLook.RAISED.getRGB()&0xffffff),"back at once");
    }
    /** A line of text keeps its distance to the bar below it, also with letters that reach under their line. */
    private static void clearance(){
        var clock=Tools.time;Tools.time=java.time.Clock.fixed(java.time.Instant.parse("2027-08-10T09:00:00Z"),java.time.ZoneOffset.UTC);
        try{
            for(String key:List.of("progress","ram","disks")){
                var data=new Properties();data.setProperty("period","2");
                // The buttons below the bar take room from the placed card only.
                var card=Cards.create(key,data,()->{},!key.equals("progress"));card.setSize(WidgetSize.WIDTH,168);Cards.layout(card);
                var image=new BufferedImage(WidgetSize.WIDTH,168,BufferedImage.TYPE_INT_ARGB);var g=image.createGraphics();card.printAll(g);g.dispose();Cards.dispose(key,card);
                // A segmented meter has transparent gaps. Locate its top through the centres
                // of the first and last cells, then check the clearance across the full width.
                boolean split=!key.equals("progress");
                int cell=(WidgetSize.WIDTH-2*CardLook.INSET+4)/MeterCard.CELLS;
                int left=split?CardLook.INSET+cell/2:30;
                int right=split?WidgetSize.WIDTH-left:150;
                int top=CardLook.INSET+56;
                while(top<168&&(image.getRGB(left,top)>>>24<250||image.getRGB(right,top)>>>24<250))top++;
                check(top<168,"no bar on "+key);
                for(int y=top-4;y<top-1;y++)for(int x=CardLook.INSET;x<WidgetSize.WIDTH-CardLook.INSET;x++)check(image.getRGB(x,y)>>>24<40,key+" writes into its bar at "+x+" "+y);
            }
        }finally{Tools.time=clock;}
    }
    /** The ink of a card on all four sides, at twice its size. Plates and tracks are as much a part of it as letters. */
    static double[] room(JComponent surface){
        int w=surface.getWidth()*2,h=surface.getHeight()*2;var image=new BufferedImage(w,h,BufferedImage.TYPE_INT_ARGB);
        var g=image.createGraphics();Cards.quality(g);g.scale(2,2);surface.printAll(g);g.dispose();
        int left=w,top=h,right=-1,bottom=-1;
        for(int y=0;y<h;y++)for(int x=0;x<w;x++){
            int c=image.getRGB(x,y);if((c>>>24)<255||Math.max(c>>16&255,Math.max(c>>8&255,c&255))<0x19)continue;
            left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=Math.max(bottom,y);
        }
        return new double[]{left/2.,top/2.,(w-1-right)/2.,(h-1-bottom)/2.};
    }
    private static void insets(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            for(String kind:List.of("ink.cpu","cpu","ram","disks","system","heat","ink.music","music")){
                var room=room(Cards.sample(kind));
                for(double side:room)check(side>=CardLook.INSET-2.5&&side<=CardLook.INSET+1.5,kind+" in "+mode+" "+Arrays.toString(room));
            }
        }
        Ui.activate(Ui.Mode.TR);
    }
    public static void main(String[] args) throws Exception {
        SwingUtilities.invokeAndWait(()->{Ui.activate(Ui.Mode.TR);colors();pace();travel();digits();choice();touch();clearance();insets();});once();
        System.out.println("Look · contrast, roles, curve, wave, travel with a second goal, rolling digits, one arrival, a choice, a press and the insets passed");
    }
}
