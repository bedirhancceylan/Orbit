package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;
import javax.imageio.ImageIO;
import javax.swing.*;

/** Offscreen proof of real catalogue cells, fixed local input. APNG is a
 * deterministic replay, not a Windows compositor performance measurement. */
public final class CatalogProof {
    private static BufferedImage snapshot(JComponent panel){
        var image=new BufferedImage(panel.getWidth(),panel.getHeight(),BufferedImage.TYPE_INT_RGB);
        var g=image.createGraphics();Cards.quality(g);panel.printAll(g);g.dispose();return image;
    }
    private static void show(Gallery gallery,JComponent panel,String section,int width){
        gallery.active=section;gallery.refresh();
        panel.setSize(width,width==840?525:794);Cards.layout(panel);Cards.layout(panel);
    }
    private static void export(Path target,Board board)throws Exception{
        var app=new Orbit(board);var panel=app.content();var gallery=app.gallery;
        var lines=new ArrayList<String>();lines.add("index\tgroup\tcount\tkeys");
        int index=0;
        for(var group:gallery.filters.keySet()){
            int id=++index;
            for(int width:new int[]{1160,840}){
                show(gallery,panel,group,width);
                var scroller=gallery.catalog.getViewport();
                int range=Math.max(0,scroller.getViewSize().height-scroller.getExtentSize().height);
                if(width==1160)lines.add(id+"\t"+group+"\t"+gallery.displayed().size()+"\t"+
                    String.join(",",gallery.displayed().stream().map(Gallery.Target::key).toList()));
                for(int n=0;n<3;n++){
                    scroller.setViewPosition(new Point(0,n*range/2));
                    ImageIO.write(snapshot(panel),"PNG",target.resolve(String.format(Locale.ROOT,
                        "%02d-%d-%s.png",id,width,new String[]{"first","mid","end"}[n])).toFile());
                }
            }
        }
        Files.write(target.resolve("inventory.tsv"),lines);
        for(int page=0;page<4;page++){
            var sheet=new BufferedImage(1136,998,BufferedImage.TYPE_INT_RGB);var g=sheet.createGraphics();Cards.quality(g);
            g.setColor(Cards.bg);g.fillRect(0,0,sheet.getWidth(),sheet.getHeight());
            for(int i=0;i<12;i++){
                int n=page*12+i;if(n>=Ink.catalog.size())break;
                String key=Ink.catalog.get(n);int x=18+(i%3)*374,y=18+(i/3)*245;
                var surface=Example.surface(key);var ink=(Graphics2D)g.create(x,y,352,185);
                surface.printAll(ink);ink.dispose();Cards.dispose(key,(JComponent)surface.getComponent(0));
                g.setColor(CardStyle.FG);g.setFont(CardStyle.font(Font.BOLD,15));
                g.drawString(Ink.title(key),x+5,y+211);
            }
            g.dispose();ImageIO.write(sheet,"PNG",target.resolve("sheet-"+(page+1)+".png").toFile());
        }
        show(gallery,panel,"Tümü",1160);
        gallery.catalog.getViewport().setViewPosition(new Point());
        long start=System.nanoTime()/1_000_000L;
        lines.clear();lines.add("timeMs\tbodies");
        int[] stamps={0,180,700,8000};
        int count=0;
        for(int ms=0;ms<=8000;ms+=10){
            if(ms%20!=0)continue;
            gallery.step(start+ms);
            if(ms==stamps[count]){
                ImageIO.write(snapshot(panel),"PNG",target.resolve("at-"+ms+".png").toFile());count++;
            }
            lines.add(ms+"\t"+gallery.moving());
        }
        Files.write(target.resolve("animation.tsv"),lines);
        show(gallery,panel,"Seçki",840);
        gallery.catalog.getViewport().setViewPosition(new Point());
        start=System.nanoTime()/1_000_000L;
        try(var out=new DataOutputStream(new BufferedOutputStream(Files.newOutputStream(target.resolve("catalog.apng"))))){
            final int fps=25,frames=fps*8;
            int seq=0;
            for(int i=0;i<frames;i++){
                gallery.step(start+i*1000/fps);
                byte[] png=png(snapshot(panel));
                if(i==0){
                    out.write(png,0,33);
                    chunk(out,"acTL",ByteBuffer.allocate(8).putInt(frames).putInt(0).array());
                }
                byte[] ctl=ByteBuffer.allocate(26).putInt(seq++).putInt(panel.getWidth()).putInt(panel.getHeight())
                    .putInt(0).putInt(0).putShort((short)1).putShort((short)fps).putShort((short)0).array();
                chunk(out,"fcTL",ctl);
                var data=ByteBuffer.wrap(png);data.position(33);
                while(data.remaining()>11){
                    int length=data.getInt(),type=data.getInt();
                    if(type==0x49444154){
                        if(i==0)out.write(png,data.position()-8,length+12);
                        else chunk(out,"fdAT",ByteBuffer.allocate(length+4).putInt(seq++).put(png,data.position(),length).array());
                    }
                    data.position(data.position()+length+4);
                }
            }
            chunk(out,"IEND",new byte[0]);
        }
        gallery.foreground(false);
    }
    private static byte[] png(BufferedImage image)throws Exception{
        var bytes=new ByteArrayOutputStream();ImageIO.write(image,"PNG",bytes);return bytes.toByteArray();
    }
    private static void chunk(DataOutputStream out,String type,byte[] data)throws IOException{
        byte[] tag=type.getBytes(StandardCharsets.US_ASCII);
        var crc=new CRC32();crc.update(tag);crc.update(data);
        out.writeInt(data.length);out.write(tag);out.write(data);out.writeInt((int)crc.getValue());
    }
    public static void main(String[] args)throws Exception{
        if(args.length>1)SwingUtilities.invokeAndWait(()->Ui.activate(Ui.Mode.valueOf(args[1])));
        var root=Files.createTempDirectory("catalog-proof-");
        var target=Files.createDirectories(Path.of(args[0]));
        try(Board board=new Board(root)){
            CatalogTest.sample(board);
            SwingUtilities.invokeAndWait(()->{
                try{export(target,board);}catch(Exception failure){throw new RuntimeException(failure);}
            });
        }finally{
            try(var files=Files.walk(root)){for(var f:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(f);}
        }
    }
}
