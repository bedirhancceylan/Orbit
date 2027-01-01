package orbit;

import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.*;

public final class WorkToolsTest {
    private static void widgets(){
        var probe=new JLabel();
        var font=probe.getFontMetrics(probe.getFont());
        String shortName=FileShelf.fitName(font,"Öğrenci ".repeat(30)+"📖.pdf",150);
        check(shortName.endsWith("….pdf")&&font.stringWidth(shortName)<=150,"extension");
        var card=Tools.create("codec",new Properties(),()->{},false);
        JTextArea text=find(card,JTextArea.class,null);
        JButton copy=find(card,JButton.class,"Sonucu kopyala");
        text.setText("Ders notları");find(card,JButton.class,"Base64 kodla").doClick(0);
        check(copy.isEnabled(),"valid");
        text.setText("#");check(!copy.isEnabled(),"changed source");
        find(card,JButton.class,"Base64 çöz").doClick(0);check(!copy.isEnabled(),"invalid input");
        Tools.dispose(card);
        card=Tools.create("checksum",new Properties(),()->{},false);
        check(!find(card,JButton.class,"Kopyala").isEnabled(),"no stale checksum");Tools.dispose(card);
    }
    /** Every kind of difference leaves a mark that can be seen in at least one of the two texts. */
    private static void marks(){
        for(String[] pair:new String[][]{{"bir\niki","bir\n\niki"},{"bir\niki","bir\niki\n"},{"\nbir","bir"},{"","\n"},{"a b","a c"},{"a","a b"}}){
            var card=Tools.create("compare",new Properties(),()->{},false);var texts=new ArrayList<JTextArea>();areas(card,texts);
            texts.get(0).setText(pair[0]);texts.get(1).setText(pair[1]);card.setSize(Tools.size("compare"));Cards.layout(card);Cards.layout(card);
            var image=new java.awt.image.BufferedImage(card.getWidth(),card.getHeight(),java.awt.image.BufferedImage.TYPE_INT_ARGB);var g=image.createGraphics();card.printAll(g);g.dispose();
            int seen=0;for(int y=0;y<image.getHeight();y++)for(int x=0;x<image.getWidth();x++)if((image.getRGB(x,y)&0xffffff)==0xb4546e)seen++;
            check(seen>60,"a mark of "+seen+" pixels in "+List.of(pair));Tools.dispose(card);
        }
    }
    /** The place in the words of the person, with the offset of the moment that is shown. */
    private static void epoch(){
        var home=TimeZone.getDefault();TimeZone.setDefault(TimeZone.getTimeZone("Europe/Istanbul"));
        try{
            for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
                Ui.activate(mode);var card=Tools.create("epoch",new Properties(),()->{},false);var foot=(JLabel)((java.awt.BorderLayout)card.getLayout()).getLayoutComponent(java.awt.BorderLayout.SOUTH);
                var field=field(card);check(foot.getText().equals(Ui.en()?"Istanbul  ·  UTC+3":"İstanbul  ·  UTC+3"),"place "+foot.getText());
                field.setText("1451606400");check(foot.getText().endsWith("UTC+2"),"January 2016 "+foot.getText());
                field.setText("?");check(foot.getText().endsWith("UTC+2"),"an unfinished entry keeps the place "+foot.getText());
                field.setText("1467331200000");check(foot.getText().endsWith("UTC+3"),"July 2016 "+foot.getText());
                field.setText(""+Long.MAX_VALUE);check(foot.getText().contains("UTC+3"),"the last moment of all "+foot.getText());Tools.dispose(card);
            }
        }finally{TimeZone.setDefault(home);Ui.activate(Ui.Mode.TR);}
    }
    private static JTextField field(java.awt.Container box){
        for(var part:box.getComponents()){if(part instanceof JTextField field)return field;if(part instanceof java.awt.Container inner){var found=field(inner);if(found!=null)return found;}}
        return null;
    }
    private static void areas(java.awt.Container box,List<JTextArea> found){
        for(var part:box.getComponents()){if(part instanceof JTextArea text)found.add(text);if(part instanceof java.awt.Container inner)areas(inner,found);}
    }
    private static void files()throws Exception{
        var file=java.nio.file.Files.createTempFile("orbit-digest",".bin");
        try{
            java.nio.file.Files.writeString(file,"abc");check(ToolWork.digest(file).equals(ToolWork.SAMPLE_HASH),"a file at rest");
            // Somebody goes on writing while the digest is made.
            try(var channel=java.nio.channels.FileChannel.open(file,java.nio.file.StandardOpenOption.WRITE)){channel.write(java.nio.ByteBuffer.wrap(new byte[1]),120_000_000L);}
            var stop=new java.util.concurrent.atomic.AtomicBoolean();
            var writer=new Thread(()->{while(!stop.get())try{java.nio.file.Files.write(file,new byte[]{1},java.nio.file.StandardOpenOption.APPEND);Thread.sleep(5);}catch(Exception e){return;}});writer.start();
            try{ToolWork.digest(file);throw new AssertionError("a digest of a file that never existed");}catch(ConcurrentModificationException expected){}finally{stop.set(true);writer.join();}
            // Two colours show where every corner of a lying photo goes.
            for(int way=1;way<=8;way++){
                var image=new java.awt.image.BufferedImage(48,32,java.awt.image.BufferedImage.TYPE_INT_RGB);var g=image.createGraphics();g.setColor(java.awt.Color.WHITE);g.fillRect(0,0,16,16);g.dispose();
                var plain=new java.io.ByteArrayOutputStream();javax.imageio.ImageIO.write(image,"jpg",plain);byte[] raw=plain.toByteArray();
                for(boolean little:new boolean[]{false,true}){
                    var head=java.nio.ByteBuffer.allocate(36);head.putShort((short)0xffe1).putShort((short)34).put("Exif\0\0".getBytes(StandardCharsets.US_ASCII)).put((little?"II":"MM").getBytes(StandardCharsets.US_ASCII));
                    head.order(little?java.nio.ByteOrder.LITTLE_ENDIAN:java.nio.ByteOrder.BIG_ENDIAN).putShort((short)42).putInt(8).putShort((short)1).putShort((short)0x112).putShort((short)3).putInt(1).putShort((short)way);
                    var whole=new java.io.ByteArrayOutputStream();whole.write(raw,0,2);whole.writeBytes(head.array());whole.write(raw,2,raw.length-2);java.nio.file.Files.write(file,whole.toByteArray());
                    check(ToolWork.turned(file.toFile())==way,"direction "+way+" "+little);
                }
                var up=ToolWork.upright(image,way);boolean tall=way>4,right=way==2||way==3||way==6||way==7,below=way==3||way==4||way==7||way==8;
                check(up.getWidth()==(tall?32:48)&&up.getHeight()==(tall?48:32)&&(up.getRGB(right?up.getWidth()-3:2,below?up.getHeight()-3:2)&255)>200,"upright "+way);
            }
            java.nio.file.Files.write(file,new byte[]{1,2,3});check(ToolWork.turned(file.toFile())==1,"no photo");
        }finally{java.nio.file.Files.deleteIfExists(file);}
    }
    public static void main(String[] args)throws Exception{
        check(TextDiff.changes("📚\n12","📚\n13").equals(List.of(new TextDiff.Change(2,2,4,5,4,5,2))),"one digit in the second line");
        check(TextDiff.changes("a📚","a📖").equals(List.of(new TextDiff.Change(1,1,1,3,1,3,2))),"an emoji is never cut in half");
        check(TextDiff.changes("x","x").isEmpty(),"equal");
        var moved=TextDiff.changes("bir\niki\nüç\ndört","bir\nyeni\niki\nüç\nbeş");
        check(moved.size()==2&&moved.get(0).lineB()==2&&moved.get(1).lineA()==4&&moved.get(1).lineB()==5,"an inserted line moves the others "+moved);
        check(TextDiff.changes("","a\nb").size()==2&&TextDiff.changes("a\nb\nc","a\nc").size()==1,"missing lines");
        var edits=TextDiff.changes("Bugün hava çok güzel, yarın yağmur yağacak","Bugün hava cok güzel, yarın yagmur yağacak");
        check(edits.equals(List.of(new TextDiff.Change(1,1,11,12,11,12,12),new TextDiff.Change(1,1,30,31,30,31,31))),"two edits in one line are two "+edits);
        check(TextDiff.changes("a\nb","a\n\nb").equals(List.of(new TextDiff.Change(2,2,2,2,2,3,1))),"an empty line has a place to mark "+TextDiff.changes("a\nb","a\n\nb"));
        check(TextDiff.changes("a","a\n").equals(List.of(new TextDiff.Change(1,2,1,1,1,2,1))),"a last line break too "+TextDiff.changes("a","a\n"));
        check(TextDiff.changes("bir","bir\n\n").equals(List.of(new TextDiff.Change(1,2,3,3,3,4,1),new TextDiff.Change(1,3,3,3,4,5,1))),"each of two last line breaks "+TextDiff.changes("bir","bir\n\n"));
        for(int lines:new int[]{1990,2010,5000}){
            var before=new StringBuilder("ilk\n");for(int i=0;i<lines;i++)before.append("satır ").append(i).append('\n');
            String after=before.toString().replace("ilk\n","ilk\nyeni\n").replace("satır "+(lines-5)+"\n","satır x\n");
            check(TextDiff.changes(before.toString(),after).size()==2,lines+" lines "+TextDiff.changes(before.toString(),after).size());
        }
        var random=new Random(7);
        for(int round=0;round<400;round++){
            var a=new StringBuilder();var b=new StringBuilder();
            for(int i=random.nextInt(9);i>=0;i--){a.append("aı📚\n ".charAt(random.nextInt(5)));}
            for(int i=random.nextInt(9);i>=0;i--){b.append("aı\n b".charAt(random.nextInt(5)));}
            String x=a.toString(),y=b.toString();
            for(var change:TextDiff.changes(x,y))
                check(change.fromA()>=0&&change.fromA()<=change.toA()&&change.toA()<=x.length()&&change.fromB()<=change.toB()&&change.toB()<=y.length(),"range "+change);
            var places=new HashSet<List<Integer>>();
            for(var change:TextDiff.changes(x,y))check(places.add(List.of(change.fromA(),change.toA(),change.fromB(),change.toB())),"one place twice "+change+" of "+x+" and "+y);
            // Whatever is outside the marked places is the same in both texts.
            var left=new StringBuilder(x);var right=new StringBuilder(y);var all=new ArrayList<>(TextDiff.changes(x,y));Collections.reverse(all);
            for(var change:all){left.delete(change.fromA(),change.toA());right.delete(change.fromB(),change.toB());check(change.toA()>change.fromA()||change.toB()>change.fromB(),"nothing to see at "+change+" of "+x+" and "+y);}
            check(left.toString().replace("\n","").equals(right.toString().replace("\n","")),"every difference is marked");
        }
        for(boolean url:new boolean[]{true,false})for(String wrong:url?List.of("%","%2","%ZZ","%C3","a%FFb"):List.of("#","/w==","w4PDqMO="))
            try{throw new AssertionError("no text "+wrong+" became "+ToolWork.encode(wrong,url,true));}catch(IllegalArgumentException expected){}
        check(ToolWork.encode("ğ+%C4%9F%2B",true,true).equals("ğ ğ+")&&ToolWork.encode("w4dh\n xJ8=\r\n",false,true).equals("Çağ"),"letters beside signs, and lines");
        files();
        long began=System.nanoTime();String big=("satır\n").repeat(30_000);
        check(TextDiff.changes(big+"a",big+"b").size()==1&&TextDiff.changes("x\n"+big+"a","y\n"+big.replace('s','z')+"b").size()>1000,"long texts");
        check(System.nanoTime()-began<3_000_000_000L,"long texts stay quick");
        check(ToolWork.wordCount("  Bir\t  iki\u00a0üç  ")==3,"words");
        check(ToolWork.epochInstant("1735732800").equals(ToolWork.epochInstant("1735732800000")),"epoch");
        try(var bytes=new ByteArrayInputStream("abc".getBytes(StandardCharsets.UTF_8))){
            check(ToolWork.digest(bytes).equals("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),"standard fixture");
        }
        SwingUtilities.invokeAndWait(()->{widgets();marks();epoch();});
        System.out.println("Work tools · Unicode, local files, stale outputs, epoch units and text markers passed");
    }
}
