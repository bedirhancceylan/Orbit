package orbit;

import javax.imageio.ImageIO;
import javax.swing.*;
import java.io.*;
import java.awt.event.MouseEvent;
import java.awt.image.BufferedImage;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.BooleanSupplier;
import static java.awt.event.MouseEvent.*;

/** In-memory fixtures only. Never opens a media session or plays any media. */
public final class MediaTest {
    private static int checks;
    private static void check(boolean ok) {if (!ok) throw new AssertionError("Media check "+checks);checks++;}
    static String b64(String value) {return Base64.getEncoder().encodeToString(value.getBytes(StandardCharsets.UTF_8));}
    static MouseEvent event(MediaCard card,int type,int x,int y) {
        return new MouseEvent(card,type,1,type==MOUSE_DRAGGED?BUTTON1_DOWN_MASK:0,x,y,1,false,type==MOUSE_DRAGGED?NOBUTTON:BUTTON1);
    }
    static void scrub(MediaCard.Snapshot track) throws Exception {
        var commands=new LinkedBlockingQueue<String>();
        var media=new MediaCard[1];
        MediaCard.Channel channel=new MediaCard.Channel(){
            public MediaCard.Snapshot query(String cmd,MediaCard.Snapshot previous){
                if(!cmd.equals("0"))commands.add(cmd);
                return track;
            }
            public void close(){}
        };
        SwingUtilities.invokeAndWait(()->{
            MediaCard card=new MediaCard(false,()->channel);media[0]=card;card.setSize(320,168);
            card.dispatchEvent(event(card,MOUSE_CLICKED,220,116));
        });
        MediaCard card=media[0];
        try {
            var ready=new AtomicBoolean();
            long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(5);
            while(!ready.get() && System.nanoTime()<deadline){
                Thread.sleep(10);
                SwingUtilities.invokeAndWait(()->ready.set(CardGestures.owns(event(card,MOUSE_PRESSED,152,85))));
            }
            check(ready.get());
            SwingUtilities.invokeAndWait(()->{
                check(!CardGestures.owns(event(card,MOUSE_PRESSED,230,130)));
                check(CardGestures.blocksMove(event(card,MOUSE_PRESSED,230,130)));
                check(!CardGestures.owns(event(card,MOUSE_PRESSED,55,70)));
                card.dispatchEvent(event(card,MOUSE_PRESSED,152,85));
                for(int i=160;i<300;i++)card.dispatchEvent(event(card,MOUSE_DRAGGED,i,120));
                BufferedImage image=new BufferedImage(320,168,BufferedImage.TYPE_INT_ARGB);
                var g=image.createGraphics();card.paint(g);g.dispose();
                check(image.getRGB(290,MediaCard.LINE)==CardLook.ACCENT.getRGB());
                check(commands.isEmpty());
                check(card.cancelScrub());
                card.dispatchEvent(event(card,MOUSE_RELEASED,290,85));
                check(commands.isEmpty());
                card.dispatchEvent(event(card,MOUSE_PRESSED,162,85));
                card.dispatchEvent(event(card,MOUSE_DRAGGED,400,110));
                card.dispatchEvent(event(card,MOUSE_RELEASED,370,130));
                card.dispatchEvent(event(card,MOUSE_CLICKED,240,130));
                // A second gesture may finish before the first worker response.
                card.dispatchEvent(event(card,MOUSE_PRESSED,240,85));
                card.dispatchEvent(event(card,MOUSE_RELEASED,240,85));
                card.dispatchEvent(event(card,MOUSE_CLICKED,240,85));
            });
            check("4 1000000".equals(commands.poll(3,TimeUnit.SECONDS)));
            check(("4 "+MediaCard.fraction(240)).equals(commands.poll(3,TimeUnit.SECONDS)));
            check(commands.isEmpty());
        } finally { SwingUtilities.invokeAndWait(()->MediaCard.dispose(card)); }
    }
    /** The next song turns the cover over once, and a record that plays asks for no more pictures than it needs. */
    static void songs(MediaCard.Snapshot one) throws Exception {
        var two=new MediaCard.Snapshot("Two","B",0,one.length(),true,true,true,true,true,true,null,one.generation()+1);
        var playing=new MediaCard.Snapshot(one.title(),one.artist(),one.position(),one.length(),true,true,true,true,true,true,one.art(),one.generation());
        int[] painted={0};boolean[] next={false};var card=new MediaCard[1];var motion=new CardMotion[1];
        SwingUtilities.invokeAndWait(()->{
            card[0]=new MediaCard(false,()->new MediaCard.Channel(){
                public MediaCard.Snapshot query(String cmd,MediaCard.Snapshot previous){if(cmd.equals("3"))next[0]=true;return next[0]?two:playing;}
                public void close(){}
            }){
                @Override public boolean isShowing(){return true;}
                @Override public void repaint(){painted[0]++;}
                @Override public void repaint(int x,int y,int w,int h){painted[0]++;}
            };
            Ink.apply(card[0],true);card[0].setSize(320,168);motion[0]=CardMotion.of(card[0]);card[0].dispatchEvent(event(card[0],MOUSE_CLICKED,220,120));
        });
        try {
            until(()->card[0].getAccessibleContext().getAccessibleName().startsWith(one.title()));
            SwingUtilities.invokeAndWait(()->{check(motion[0].frame(true).happened("song")==1);painted[0]=0;});
            Thread.sleep(1000);
            SwingUtilities.invokeAndWait(()->{
                if(painted[0]>34)throw new AssertionError("a record asked for "+painted[0]+" pictures in a second");
                card[0].dispatchEvent(event(card[0],MOUSE_CLICKED,278,137));
            });
            until(()->card[0].getAccessibleContext().getAccessibleName().startsWith("Two"));
            SwingUtilities.invokeAndWait(()->check(motion[0].frame(true).happened("song")<1));
            Thread.sleep(700);
            SwingUtilities.invokeAndWait(()->check(motion[0].frame(true).happened("song")==1));
        } finally { SwingUtilities.invokeAndWait(()->MediaCard.dispose(card[0])); }
        check(Ink.arm(false,.5)<Ink.arm(true,0) && Ink.arm(true,0)<Ink.arm(true,1) && Ink.arm(true,2)==Ink.arm(true,1));
    }
    private static void until(BooleanSupplier ready) throws Exception {
        var done=new AtomicBoolean();long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(5);
        while(!done.get() && System.nanoTime()<deadline){Thread.sleep(10);SwingUtilities.invokeAndWait(()->done.set(ready.getAsBoolean()));}
        check(done.get());
    }
    public static void main(String[] args) throws Exception {
        byte[] pix;
        try (var stream=new ByteArrayOutputStream()) {
            var img=new BufferedImage(16,16,BufferedImage.TYPE_INT_RGB);
            img.setRGB(5,5,0xff778899);
            ImageIO.write(img,"png",stream);
            pix=stream.toByteArray();
        }
        String meta="ok|"+b64("Öğe | 42")+"|"+b64("Kayıt")+"|1200|91500|1|1|1|0|1|1|";
        var first=MediaCard.parse(meta+Base64.getEncoder().encodeToString(pix),null);
        check(first.title().equals("Öğe | 42"));
        check(first.artist().equals("Kayıt"));
        check(first.art()!=null && first.art().getRGB(5,5)==0xff778899);
        check(first.enabled(4) && first.enabled(1) && first.enabled(2) && !first.enabled(3));
        check(first.playing() && first.accepted() && first.position()==1200 && first.length()==91500);
        check(MediaCard.parse(meta+"-",first).art()==first.art());
        var switched=MediaCard.parse(meta+"-|2",first);
        check(switched.art()==null);
        MediaCard.Channel replacement=new MediaCard.Channel(){
            public MediaCard.Snapshot query(String command,MediaCard.Snapshot previous){
                check(command.equals("0"));return switched;
            }
            public void close(){}
        };
        check(MediaCard.checked(replacement,"4 500000",first)==switched);
        check(MediaCard.checked(replacement,"2",first)==switched);
        check(MediaCard.parse(meta.replace(b64("Öğe | 42"),b64("Başka"))+"-",first).art()==null);
        check(MediaCard.parse("idle",first)==null);
        check(MediaCard.parse(meta+"?",first).art()==null);
        var disabled=MediaCard.parse("ok|||-54|0|0|0|0|0|1|0|",null);
        check(!disabled.enabled(4) && !disabled.accepted() && disabled.position()==0 && disabled.art()==null);
        check(MediaCard.action(180,130)==1 && MediaCard.action(240,130)==2 && MediaCard.action(300,130)==3);
        check(MediaCard.action(152,83)==4 && MediaCard.action(201,46)==0);
        check(MediaCard.fraction(147)==0 && MediaCard.fraction(330)==1000000 && Math.abs(MediaCard.fraction(226)-500000)<3000);
        check(MediaCard.mmss(91500).equals("1:31"));
        for(long position:new long[]{0,1,61_000,61_004,61_999,179_999,180_400,181_000})
            check(Math.min(180,position/1000)*1000+MediaCard.remaining(position,180_400)==180_000);
        check(MediaCard.readLine(new ByteArrayInputStream("idle\r\n".getBytes(StandardCharsets.US_ASCII))).equals("idle"));
        for (String invalid:new String[]{"","error","ok|",meta.replace("1200","NaN"),meta.replace("1|1","0|2")}) {
            try {MediaCard.parse(invalid,null);throw new AssertionError();} catch(IOException expected) {checks++;}
        }
        try {MediaCard.readLine(new ByteArrayInputStream(new byte[MediaCard.MAX_LINE+2]));throw new AssertionError();}
        catch(IOException expected) {checks++;}
        SwingUtilities.invokeAndWait(()->{
            for(boolean preview:new boolean[]{true,false}) {
                Properties data=new Properties();
                JComponent card=MediaCard.create(data,()->{throw new AssertionError();},preview);
                card.setSize(320,168);
                var image=new BufferedImage(320,168,BufferedImage.TYPE_INT_ARGB);
                var g=image.createGraphics();
                card.paint(g);g.dispose();
                check(data.isEmpty() && image.getRGB(100,100)!=0);
                MediaCard.dispose(card);
            }
        });
        scrub(first);
        songs(first);
        System.out.println("MediaTest · "+checks+" checks passed");
    }
}
