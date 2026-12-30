package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.util.*;
import javax.swing.*;
import static orbit.ToolsTest.check;

public final class PreviewDataTest {
    private static double channel(int v){
        double c=v/255.;
        return c<=.04045?c/12.92:Math.pow((c+.055)/1.055,2.4);
    }
    private static void contrast(){
        for(Color tint:new Color[]{CardStyle.MINT,CardStyle.BLUE})for(int percent:new int[]{0,42,50,58,68,100}){
            var view=Ink.quota(new JPanel(),"",percent,"",false,tint);view.setSize(152,142);
            var image=new BufferedImage(152,142,BufferedImage.TYPE_INT_RGB);
            var g=image.createGraphics();view.printAll(g);g.dispose();
            for(int y=44;y<=66;y++)for(int x:new int[]{36,116}){
                Color c=new Color(image.getRGB(x,y));
                double luminance=.2126*channel(c.getRed())+.7152*channel(c.getGreen())+.0722*channel(c.getBlue());
                check(1.05/(.05+luminance)>4.5,"quota label contrast");
            }
        }
    }
    private static void tasks(){
        for(String key:new String[]{"ink.tasks","tasks"}){
            var view=Poster.surface(key);
            var img=new BufferedImage(352,185,BufferedImage.TYPE_INT_RGB);
            var g=img.createGraphics();view.printAll(g);g.dispose();
            // The right edge is the delete target on the placed card. No
            // inert play buttons there, or any other pretend controls.
            for(int yy:new int[]{103,145})for(int y=yy-9;y<=yy+9;y++)for(int x=302;x<=320;x++)
                check(img.getRGB(x,y)==img.getRGB(311,61),"inert task preview");
            check(view.getComponent(0) instanceof Poster,"no live action in task poster");
            Cards.dispose(key,(JComponent)view.getComponent(0));
            var data=new Properties();data.setProperty("item.size","2");
            data.setProperty("item.0","1A");data.setProperty("item.1","0B");
            var live=Cards.create(key,data,()->{},false);
            var button=findAction(live);
            check(button!=null&&button.isFocusable()&&button.getAccessibleContext().getAccessibleName().equals(Ui.t("Odaklan")),"real focus action");
            Cards.dispose(key,live);
        }
    }
    private static JButton findAction(Container root){
        for(Component child:root.getComponents()){
            if(child instanceof JButton b&&b.isVisible()&&Ui.t("Odaklan").equals(b.getText()))return b;
            if(child instanceof Container p){var found=findAction(p);if(found!=null)return found;}
        }
        return null;
    }
    public static void main(String[] args)throws Exception{
        for(int i=0;i<=300;i++){
            double part=i/300.;
            check(Math.abs(Ink.dialTick(part)*6-Math.toDegrees(Ink.dialAngle(part)))<=3.00001,"dial tick");
        }
        ToolsTest.near(Math.toDegrees(Ink.dialAngle(202./300)),242.4);
        double[] samples=ToolVisual.history(true,.38);
        check(Arrays.stream(samples).filter(t->t>=0).count()==32&&samples[39]==.38&&samples[7]<0,"sparse CPU");
        check(Arrays.stream(ToolVisual.history(false,.38)).allMatch(t->t<0),"empty live CPU");
        var weather=ForecastStrip.examples().get(5);
        check(weather.time().getHour()==13&&weather.temperature()==18&&weather.probability()==29,"single weather point");
        check(Math.floor(ToolTime.progress(Poster.NOW,0)*1000)==587,"shared clock");
        SwingUtilities.invokeAndWait(()->{
            contrast();tasks();Ui.activate(Ui.Mode.EN);tasks();
        });
        System.out.println("Posters · dial agreement, fluid contrast, real and inert task actions, sparse CPU, clock and weather passed");
    }
}
