package orbit;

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
    private static void catalog(Board board){
        Gallery gallery=new Gallery(board,new Host());
        check(gallery.grid.getComponentCount()==6,"first view");
        check(gallery.results("Seçki","").equals(Ink.picks),"selection order");
        check(Cards.list.size()==41 && new HashSet<>(Ink.catalog).size()==47,"legacy identities");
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
                SwingUtilities.invokeAndWait(()->catalog(board));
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
        System.out.println("Ink · 6 live faces, 39 originals, 1 peer tile, 1 weekly study tile, 4 previously secondary now visible, visibility, separate stars, two reloads passed");
    }
}
