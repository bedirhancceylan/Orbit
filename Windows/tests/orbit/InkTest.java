package orbit;

import java.awt.Color;
import java.awt.Point;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.*;
import javax.swing.*;

public final class InkTest {
    private static void check(boolean value,String what){if(!value)throw new AssertionError(what);}
    private static final class Host implements Gallery.Host {
        public void addCard(String key,Point where){}
        public void ghost(String key,Point where,BufferedImage image){}
        public void cancel(){} public void favorite(String key){} public void arrange(){}
        public void undo(){} public void silence(){} public void icons(boolean value){}
        public void autoShift(boolean value){} public void hideCatalog(){} public void exit(){}
    }
    /** What the name says comes before what is only known about a card. Nothing is lost and no step is shuffled. */
    private static void search(Board board){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var gallery=new Gallery(board,new Host());
            for(String typed:List.of("saat","SAAT","clock")){
                var found=gallery.results("Tümü",Gallery.normalized(typed));
                check(found.subList(0,5).equals(List.of("clock","digital","flip","word","world")),typed+" in "+mode+" "+found);
                if(!typed.equals("clock"))check(found.size()==12&&found.subList(5,12).equals(List.of("ink.pomodoro","ink.timer","timer","pomodoro","stopwatch","countdown","progress")),"the rest as in the catalogue "+found);
            }
            for(var wanted:Map.of("muzik","ink.music","MÜZİK","ink.music","islemci","cpu","İŞLEMCİ","cpu","gorev","ink.tasks","donen","cube","bel","ram","calis","rhythm","limits","ink.limits","unix","epoch").entrySet())
                check(gallery.results("Tümü",Gallery.normalized(wanted.getKey())).get(0).equals(wanted.getValue()),wanted+" in "+mode+" "+gallery.results("Tümü",Gallery.normalized(wanted.getKey())));
            check(gallery.results("Tümü","bel").subList(0,2).equals(List.of("ram","ink.cpu")),"the beginning of a name before a word in it "+gallery.results("Tümü","bel"));
            for(String key:Ink.catalog)for(String title:List.of(Ink.originalTitle(key),Ui.english(Ink.originalTitle(key)))){
                check(Ink.originalTitle(gallery.results("Tümü",Gallery.normalized(title)).get(0)).equals(Ink.originalTitle(key)),"its own name finds "+key);
                for(String word:Gallery.normalized(title).split("[^a-z0-9]+")){
                    String typed=word.substring(0,Math.min(4,word.length()));int step=0,place=-1;
                    for(String one:gallery.results("Tümü",typed)){
                        var names=List.of(Gallery.normalized(Ink.originalTitle(one)),Gallery.normalized(Ui.english(Ink.originalTitle(one))));
                        // A whole name and another name of a card may come before its other steps.
                        if(names.contains(typed)||Ink.base(one).equals(typed))continue;
                        int now=names.stream().anyMatch(name->name.startsWith(typed))?1:names.stream().anyMatch(name->name.matches(".*[^a-z0-9]"+typed+".*"))?2:3,at=Ink.catalog.indexOf(one);
                        check(now>step||now==step&&at>place,typed+" in "+mode+" "+gallery.results("Tümü",typed));step=now;place=at;
                    }
                }
            }
            // Cards on the desktop stay in their own order.
            board.items.add(Ink.item("timer",new Point(0,0)));board.items.add(Ink.item("clock",new Point(300,0)));
            check(gallery.results("Masaüstünde","saat").equals(List.of("timer","clock")),"the desktop keeps its order");board.items.clear();
        }
        Ui.activate(Ui.Mode.TR);
    }
    private static int light(int rgb){return (rgb>>16&255)+(rgb>>8&255)+(rgb&255);}
    /** The edge of the label passes through pixels that are partly covered. A clip would step from one to the next. */
    private static void label(){
        var cover=new BufferedImage(64,64,BufferedImage.TYPE_INT_RGB);var paint=cover.createGraphics();paint.setColor(new Color(0xffd9a0));paint.fillRect(0,0,64,64);paint.dispose();
        for(double scale:new double[]{1,1.25,1.5,2})for(var art:new BufferedImage[]{null,cover})for(double angle:new double[]{0,.4}){
            var image=new BufferedImage((int)(150*scale),(int)(160*scale),BufferedImage.TYPE_INT_RGB);
            var g=image.createGraphics();Cards.quality(g);g.scale(scale,scale);Ink.vinyl(g,art,angle,1);g.dispose();
            int hard=0,rows=0;
            for(int y=(int)Math.ceil((Ink.DISC_Y-22)*scale);y<(Ink.DISC_Y-9)*scale;y++,rows++){
                double edge=Ink.DISC_X+Math.sqrt(Ink.LABEL_R*Ink.LABEL_R-Math.pow((y+.5)/scale-Ink.DISC_Y,2));int from=(int)((edge-3)*scale),to=(int)((edge+1)*scale);
                int inside=light(image.getRGB(from,y)),step=0;
                for(int x=from;x<to;x++)step=Math.max(step,light(image.getRGB(x,y))-light(image.getRGB(x+1,y)));
                // The grooves outside are dark grey.
                if(step>.97*(inside-170))hard++;
            }
            check(hard<rows/2,"the label at "+scale+(art==null?"":" with a cover")+": "+hard+" of "+rows+" rows end in one step");
        }
    }
    private static void catalog(Board board){
        Gallery gallery=new Gallery(board,new Host());
        check(gallery.grid.getComponentCount()==6,"first view");
        check(gallery.results("Seçki","").equals(Ink.picks),"selection order");
        check(Cards.list.size()==42 && new HashSet<>(Ink.catalog).size()==48,"legacy identities");
        check(gallery.results("Seçki","study focus").containsAll(List.of("pomodoro","ink.pomodoro")),"translated search");
        check(gallery.results("Seçki","study rhythm").contains("rhythm"),"study rhythm search");
        check(gallery.results("Ders","").contains("rhythm"),"weekly study in Ders");
        check(gallery.results("Tümü","").contains("rhythm"),"weekly study in full catalogue");
        for(String key:List.of("budget","stars","moon","cube")) {
            String group=Cards.category(key);
            check(gallery.results(group,"").contains(key),"formerly secondary "+key);
            check(gallery.results("Tümü","").contains(key),"full "+key);
            check(gallery.results("Seçki",Gallery.normalized(Cards.name(key))).contains(key),"search "+key);
            board.stars.add(key);
            check(gallery.results("Favoriler","").contains(key),"favorite "+key);
        }
        for(String filter:gallery.filters.keySet()){
            if(filter.equals("Masaüstünde") || filter.equals("Favoriler"))continue;
            check(!gallery.results(filter,"").isEmpty(),"empty section "+filter);
        }
        for(String key:Ink.picks) {
            String kind=Ink.base(key);
            Properties source=new Properties();
            JComponent view=Cards.create(key,source,()->{throw new AssertionError("preview write");},true);
            check(Ink.active(view) && source.isEmpty(),"isolated "+key);
            Cards.dispose(key,view);
            check(Cards.size(kind).equals(Cards.size(key)),"same footprint "+key);
            Board.Item item=Ink.item(key,new Point(123,97));
            item.locked=true;
            board.items.add(item);
            board.stars.add(key);
            board.stars.add(kind);
            check(gallery.results("Masaüstünde","").contains(key),"installed "+key);
            check(gallery.results("Favoriler","").containsAll(List.of(kind,key)),"distinct stars "+key);
            var card=Cards.create(kind,item.content,()->{},false);
            check(Ink.active(card),"restored "+key);
            if(kind.equals("tasks"))check(item.content.getProperty("item.size")==null,"no sample tasks");
            if(kind.equals("music"))check(card instanceof MediaCard,"media controls");
            Ink.apply(card,false);
            check(!Ink.active(card),"classic "+key);
            Cards.dispose(kind,card);
        }
        check(gallery.sleeping()&&gallery.moving()==0,"hidden gallery");
        var sample=(JComponent)Example.surface("ink.music").getComponent(0);
        try{
            Example.motion(sample,"ink.music",1);
            check(Ink.demoTime(sample)>0,"active preview");
            Example.motion(sample,"ink.music",0);
            check(Ink.demoTime(sample)==0,"idle");
            board.reduceMotion=Ink.reduced=true;
            Example.motion(sample,"ink.music",1);
            check(Ink.demoTime(sample)==0,"reduced");
        }finally{Cards.dispose("ink.music",sample);}
    }
    public static void main(String[] args)throws Exception {
        Path root=Files.createTempDirectory("ink-board-");
        try {
            Properties baseline;
            try(Board board=new Board(root)) {
                SwingUtilities.invokeAndWait(()->{label();search(board);catalog(board);});
                baseline=board.snapshot();board.save(baseline);
            }
            for(int i=0;i<2;i++)try(Board board=new Board(root)){
                check(board.reduceMotion && board.items.size()==6,"reload");
                check(board.items.stream().map(Ink::id).toList().equals(Ink.picks),"faces");
                check(board.items.stream().allMatch(item->item.locked),"locks");
                check(baseline.equals(board.snapshot()),"round-trip "+i);
                board.save(board.snapshot());
            }
        } finally {
            try(var files=Files.list(root)){for(var file:files.toList())Files.delete(file);}
            Files.delete(root);
        }
        System.out.println("Ink · 6 live faces, 39 originals, 1 peer tile, 1 weekly study tile, 4 previously secondary now visible, visibility, separate stars, two reloads, a smooth label and a search that puts names first passed");
    }
}
