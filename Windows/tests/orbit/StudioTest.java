package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.nio.*;
import java.nio.file.*;
import java.util.List;
import java.util.*;
import javax.imageio.ImageIO;
import javax.swing.*;

/** Native, 125%, 150% and 2x snapshots. All values are in-memory examples. */
public final class StudioTest {
    private static int checks;
    private static void check(boolean value,String reason){if(!value)throw new AssertionError(reason);checks++;}
    private static BufferedImage render(JComponent card,double scale){
        BufferedImage im=new BufferedImage((int)Math.ceil(card.getWidth()*scale),(int)Math.ceil(card.getHeight()*scale),BufferedImage.TYPE_INT_ARGB);
        Graphics2D g=im.createGraphics();
        try{Cards.quality(g);g.scale(scale,scale);card.printAll(g);}finally{g.dispose();}
        return im;
    }
    private static boolean same(BufferedImage a,BufferedImage b){
        if(a.getWidth()!=b.getWidth()||a.getHeight()!=b.getHeight())return false;
        int w=a.getWidth(),h=a.getHeight();
        return Arrays.equals(a.getRGB(0,0,w,h,null,0,w),b.getRGB(0,0,w,h,null,0,w));
    }
    private static void corners(BufferedImage im,int edge,String key){
        for(int x:new int[]{0,im.getWidth()-edge})for(int y:new int[]{0,im.getHeight()-edge})
            for(int i=0;i<edge;i++)for(int j=0;j<edge;j++)
                check((im.getRGB(x+i,y+j)>>>24)==0,"corner "+key);
    }
    private static void cards(){
        for(String key:Ink.catalog){
            Cards.Surface card=Cards.sample(key);
            try{
                for(double scale:new double[]{1,1.25,1.5,2}){
                    card.selected=scale==1.5;
                    var im=render(card,scale);corners(im,4,key);
                    check((im.getRGB(im.getWidth()/2,im.getHeight()/2)>>>24)>150,"missing surface "+key);
                }
            }finally{Cards.dispose(key,(JComponent)card.getComponent(0));}
        }
        var faces=new HashSet<ByteBuffer>();
        for(String kind:Ink.catalog){
            var card=Example.surface(kind);var sample=(JComponent)card.getComponent(0);
            try{
                var still=render(card,1);
                // The catalogue, the drag image and the desktop show one card.
                check(same(still,Cards.preview(kind)),"second drawing "+kind);
                check(card.getSize().equals(Cards.size(kind)),"footprint "+kind);
                check(card.getWidth()==WidgetSize.WIDTH&&Arrays.stream(WidgetSize.values()).anyMatch(size->size.height==card.getHeight()),"one of two sizes "+kind);
                var pixels=ByteBuffer.wrap(new byte[still.getWidth()*still.getHeight()*4]);
                for(int c:still.getRGB(0,0,still.getWidth(),still.getHeight(),null,0,still.getWidth()))pixels.putInt(c);
                check(faces.add(ByteBuffer.wrap(pixels.array())),"borrowed design "+kind);
                Example.motion(sample,kind,.9);var next=render(card,1);
                int moved=0;
                for(int y=0;y<next.getHeight();y++)for(int x=0;x<next.getWidth();x++)if(next.getRGB(x,y)!=still.getRGB(x,y))moved++;
                check(Example.moves(kind)?moved>24:moved==0,"preview motion "+kind);
                Ink.reduced=true;
                try{
                    Example.motion(sample,kind,.9);var reduced=render(card,1);
                    check(same(still,reduced),"reduced "+kind);
                }finally{Ink.reduced=false;}
            }finally{Cards.dispose(kind,sample);}
        }
    }
    private static void gallery(Board b){
        var app=new Orbit(b);var gallery=app.gallery;var pane=app.content();var baseline=b.snapshot();
        for(int width:new int[]{840,983,1160,1536,1920}){
            pane.setSize(width,width==840?525:794);
            for(String section:gallery.filters.keySet()){
                gallery.active=section;gallery.refresh();Cards.layout(pane);Cards.layout(pane);
                var grid=gallery.grid;int items=grid.getComponentCount();
                check(items>0,"empty view "+section);
                if(section.equals("Tümü"))check(items==Ink.catalog.size()&&grid.sections.size()==7,"grouped");
                if(section.equals("Seçki"))check(items==Ink.picks.size(),"picks");
                int limit=grid.getPreferredSize().height;
                for(int i=0;i<items;i++){
                    var now=grid.getComponent(i).getBounds();
                    check(now.width>210&&now.height>100&&now.y>=0&&now.x>=0&&now.x+now.width<=grid.getWidth()&&now.y+now.height<=limit,"outside shelf "+section+width+now);
                    for(int j=0;j<i;j++)check(!now.intersects(grid.getComponent(j).getBounds()),"overlap "+section);
                }
                if(section.equals("Seçki")||section.equals("Tümü"))render(pane,1.25);
            }
        }
        gallery.active="Seçki";gallery.refresh();gallery.query.setText("zamanlayici");
        check(gallery.grid.getComponentCount()==2,"Turkish normalized aliases");
        gallery.query.setText("timer");check(gallery.grid.getComponentCount()==2,"legacy search");
        gallery.query.setText("hiçbir şey yok");check(gallery.grid.getComponentCount()==1,"empty state");
        gallery.query.setText("");check(gallery.grid.getComponentCount()==6,"search cleared");
        check(baseline.equals(b.snapshot()),"preview data leaked");
    }
    private static void icons()throws Exception{
        byte[] data=Orbit.iconBytes();var index=ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN);
        int[] sizes={16,20,24,32,40,48,64,128,256};
        check(index.getShort()==0&&index.getShort()==1&&index.getShort()==sizes.length,"ICO header");
        for(int size:sizes){
            check((index.get()&255)==size%256&&(index.get()&255)==size%256,"ICO size "+size);
            index.position(index.position()+6);int length=index.getInt(),offset=index.getInt();
            var icon=ImageIO.read(new ByteArrayInputStream(data,offset,length));
            check(icon!=null&&icon.getWidth()==size&&icon.getHeight()==size,"PNG size");
            check((icon.getRGB(0,0)>>>24)==0&&(icon.getRGB(size/2,size/2)>>>24)>245,"icon matte");
        }
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("orbit-studio-");
        try(Board b=new Board(root)){
            SwingUtilities.invokeAndWait(()->{cards();gallery(b);});icons();
        }finally{Files.deleteIfExists(root.resolve("orbit.lock"));Files.delete(root);}
        System.out.println("Studio · 48 faces × 4 scales, 48 shared catalogue and desktop faces, 5 widths, 9 ICO entries passed");
    }
}
