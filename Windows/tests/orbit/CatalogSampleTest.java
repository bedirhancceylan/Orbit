package orbit;

import java.awt.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import javax.swing.*;

import static orbit.ToolsTest.check;

public final class CatalogSampleTest {
    private static List<String> search(Gallery g,String name){
        g.query.setText(name);
        return g.displayed().stream().map(Gallery.Target::key).toList();
    }
    private static void query(Gallery g){
        for(String term:List.of("CPU ve bellek","CPU and memory")){
            var rows=search(g,term);
            check(rows.equals(List.of("ink.cpu")),term+" = "+rows);
        }
        var ram=search(g,"RAM");
        check(!ram.isEmpty()&&ram.get(0).equals("ink.cpu")&&ram.contains("ram")&&!ram.contains("cpu"),"RAM = "+ram);
        for(String term:List.of("İşlemci yükü","CPU load")){
            var rows=search(g,term);check(!rows.isEmpty()&&rows.get(0).equals("cpu"),term+" = "+rows);
        }
        check(Set.copyOf(search(g,"CPU")).containsAll(List.of("ink.cpu","cpu")),"both CPU designs");
    }
    private static boolean summary(Container root,String label){
        for(Component x:root.getComponents()){
            if(x instanceof JLabel l&&label.equals(l.getText()))return true;
            if(x instanceof Container c&&summary(c,label))return true;
        }
        return false;
    }
    private static void tasks(String key){
        var surface=Cards.sample(key);var view=(Tools.Card)surface.getComponent(0);
        try{
            check(view.number("item.size",0)==3,"detail count "+key+" = "+view.get("item.size",""));
            check(summary(view,"1 / 3"+Ui.t(" tamamlandı")),"one of three complete");
            check(view.get("item.0","").equals("1"+Ui.t("Ders programını güncelle")),"first checked");
            check(view.get("item.1","").equals("0"+Ui.t("Haftalık özeti hazırla")),"second open");
            check(view.get("item.2","").equals("0"+Ui.t("Kitapları iade et")),"third open");
        }finally{Cards.dispose(key,view);}
        var empty=new Properties();
        var live=Cards.create(key,empty,()->{},false);
        try{check(empty.keySet().stream().noneMatch(k->k.toString().startsWith("item.")),"no example in real task list");}
        finally{Cards.dispose(key,live);}
    }
    public static void main(String[] args)throws Exception{
        Path dir=Files.createTempDirectory("catalog-sample-");
        try(Board board=new Board(dir)){
            SwingUtilities.invokeAndWait(()->{
                var host=new CatalogTest.Host();var g=new Gallery(board,host);
                var initial=board.snapshot();
                for(Ui.Mode mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
                    Ui.activate(mode);
                    if(args.length==0||args[0].equals("tasks"))for(String key:List.of("tasks","ink.tasks"))tasks(key);
                    if(args.length==0||args[0].equals("cpu"))query(g);
                }
                check(initial.equals(board.snapshot())&&host.added==null,"no mutations");
            });
            System.out.println("Catalog sample · 1 of 3 tasks on both faces, empty live cards, TR/EN CPU and RAM search passed");
        }finally{
            try(var files=Files.walk(dir)){for(var path:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(path);}
        }
    }
}
