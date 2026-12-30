package orbit;

import java.awt.*;
import java.awt.event.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** All identity, list and activation checks run without windows, accounts or network. */
public final class CatalogTest {
    static class Host implements Gallery.Host {
        String added,starred;
        UUID shown;
        public void addCard(String key,Point p){added=key;}
        public void ghost(String key,Point p,java.awt.image.BufferedImage image){}
        public void cancel(){}
        public void favorite(String key){starred=key;}
        public void showCard(UUID item){shown=item;}
        public void arrange(){} public void undo(){} public void silence(){}
        public void icons(boolean flag){}public void autoShift(boolean flag){}
        public void hideCatalog(){}public void exit(){}
    }
    static void sample(Board board){
        board.stars.addAll(List.of("timer","ink.tasks","moon","photo"));
        for(String key:List.of("timer","timer","ink.tasks","photo")){
            Board.Item item=Ink.item(key,new Point(100+board.items.size()*355,130));
            item.content.setProperty("time.label","private-label");item.content.setProperty("item.0","private-row");
            board.items.add(item);
        }
    }
    private static void keyboard(JComponent item){
        var stroke=KeyStroke.getKeyStroke("ENTER");
        var action=item.getActionForKeyStroke(stroke);
        check(action!=null,"Enter");action.actionPerformed(new ActionEvent(item,1,""));
    }
    private static void checkLayout(Gallery app,Container root){
        Cards.layout(root);Cards.layout(root);
        var shown=app.displayed();
        check(new HashSet<>(shown).size()==shown.size(),"duplicate key inside filter");
        check(app.grid.getComponentCount()==shown.size(),"one card per result");
        for(int i=0;i<shown.size();i++){
            JPanel tile=(JPanel)app.grid.getComponent(i);JComponent poster=(JComponent)tile.getComponent(0);
            check(poster.getWidth()>224&&poster.getHeight()>118,"card minimum");
            var card=Cards.size(shown.get(i).key());
            double full=poster.getWidth()*(double)card.height/card.width;
            int room=app.catalog.getViewport().getExtentSize().height-69;
            check(Math.abs(poster.getHeight()-Math.min(full,Math.max(119,room)))<1.1,"gallery ratio of the card");
            check(poster.getAccessibleContext().getAccessibleChildrenCount()==0,"preview is one object");
            var label=ToolsTest.find(tile,JLabel.class,null);
            check(label!=null&&label.getWidth()>=label.getFontMetrics(label.getFont()).stringWidth(label.getText()),
                shown.get(i).key()+" label too wide in "+root.getWidth());
        }
    }
    private static void gallery(Board board){
        var host=new Host();
        var app=new Gallery(board,host);var initial=board.snapshot();
        Set<String> all=new HashSet<>();
        for(int width:new int[]{840,1160}){
            app.setSize(width,width==840?525:794);
            for(String filter:app.filters.keySet()){
                app.active=filter;app.refresh();
                checkLayout(app,app);
                List<Gallery.Target> shown=app.displayed();
                if(filter.equals("Tümü"))check(shown.size()==47,"all records");
                if(filter.equals("Masaüstünde"))check(shown.size()==4&&shown.get(0).key().equals(shown.get(1).key()),"duplicate desktop instances");
                if(!List.of("Seçki","Tümü","Masaüstünde","Favoriler").contains(filter))
                    for(var face:shown)all.add(face.key());
            }
        }
        check(all.equals(Set.copyOf(Ink.catalog)),"every design visible by category");
        app.active="Favoriler";app.refresh();app.query.setText("Base64");
        check(app.displayed().size()==1,"search all from favorites");
        app.query.setText("");check(app.displayed().size()==4,"favorites restored");
        app.active="Masaüstünde";app.refresh();app.query.setText("Base64");
        check(app.displayed().isEmpty(),"no templates in desktop search");
        app.query.setText("");checkLayout(app,app);
        for(int i=0;i<4;i++){
            JPanel tile=(JPanel)app.grid.getComponent(i);
            keyboard((JComponent)tile.getComponent(0));check(host.shown.equals(board.items.get(i).id),"correct instance");
            check(host.added==null,"never duplicate");
        }
        app.active="Tümü";app.refresh();app.query.setText("timer");checkLayout(app,app);
        JPanel tile=(JPanel)app.grid.getComponent(0);
        keyboard((JComponent)tile.getComponent(0));check(app.inDetail()&&host.added==null,"preview only");
        app.back();check(!app.inDetail()&&app.query.getText().equals("timer"),"restore query");
        var buttons=new ArrayList<JButton>();collect(tile,buttons);
        check(buttons.size()==2,"two independent actions");
        buttons.get(0).doClick(0);check(host.starred!=null&&host.added==null,"star only");
        buttons.get(1).doClick(0);check(host.starred.equals(host.added),"exact design");
        for(int i=0;i<10;i++){app.active=i%2==0?"Ders":"Günlük";app.refresh();}
        app.query.setText("");checkLayout(app,app);
        check(app.sleeping()&&app.moving()==0,"background gallery sleeps");
        check(board.snapshot().equals(initial),"no preview writes");
    }
    private static void collect(Container root,List<JButton> output){
        for(var c:root.getComponents())if(c instanceof JButton b)output.add(b);else if(c instanceof Container p)collect(p,output);
    }
    private static void narrow(Board board){
        var app=new Orbit(board);var panel=app.content();var menu=app.gallery;
        // Shorter windows stand in for the taller controls of other systems.
        for(int height:new int[]{525,505,480})for(String section:menu.filters.keySet()){
            panel.setSize(840,height);
            menu.active=section;menu.refresh();checkLayout(menu,panel);
            if(!menu.displayed().isEmpty()){
                var first=menu.grid.getComponent(0).getBounds();
                check(first.width<=400&&first.y+first.height<=menu.catalog.getViewport().getExtentSize().height,
                    section+" must fit a complete card including label and controls");
            }
        }
    }
    private static void focusVisible(JComponent target,FocusEvent.Cause cause){
        var event=new FocusEvent(target,FocusEvent.FOCUS_GAINED,false,null,cause);
        for(var listener:target.getFocusListeners())listener.focusGained(event);
        var viewport=(JViewport)SwingUtilities.getAncestorOfClass(JViewport.class,target);
        Rectangle bounds=SwingUtilities.convertRectangle(target.getParent(),target.getBounds(),viewport.getView());
        check(viewport.getViewRect().contains(bounds),"focus outside viewport: "+target.getAccessibleContext().getAccessibleName());
    }
    private static void keyboardVisibility(Board board){
        var app=new Orbit(board);var panel=app.content();var menu=app.gallery;
        var original=board.snapshot();
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            menu.active="Tümü";menu.refresh();
            for(int width:new int[]{1160,840}){
                panel.setSize(width,width==840?525:794);checkLayout(menu,panel);
                var stops=new ArrayList<JComponent>();
                for(Component child:menu.grid.getComponents()){
                    var tile=(JPanel)child;
                    stops.add((JComponent)tile.getComponent(0));
                    var actions=new ArrayList<JButton>();collect(tile,actions);
                    stops.addAll(actions);
                }
                check(stops.size()==47*3,"47 complete groups of keyboard targets");
                stops.addAll(menu.filters.values());
                for(var stop:stops)focusVisible(stop,FocusEvent.Cause.TRAVERSAL_FORWARD);
                Collections.reverse(stops);
                for(var stop:stops)focusVisible(stop,FocusEvent.Cause.TRAVERSAL_BACKWARD);
            }
        }
        check(board.snapshot().equals(original),"focus never changes a record");
        Ui.activate(Ui.Mode.TR);
    }
    private static void schedule(){
        var sequence=new DeckPulse();
        var cards=java.util.stream.IntStream.range(0,12).boxed().toList();
        sequence.visible(cards,-1,0,false);
        var seen=new HashSet<Integer>();
        for(long now=0;now<4500;now+=16){
            sequence.update(now);
            for(var index:cards)if(sequence.value(index,now)>0)seen.add(index);
            check(sequence.count()<=3,"three simultaneous bodies");
        }
        check(seen.size()==12,"all visible cards took a turn");
        check(sequence.count()==0&&sequence.update(4510)==0&&sequence.update(64000)==0,"idle is stopped");
        sequence.visible(List.of(21,22),-1,65011,true);sequence.update(65130);
        check(sequence.count()==0,"scroll settle");
        sequence.update(65131);check(sequence.count()==1,"resume");
        sequence.visible(List.of(21,22),22,65140,false);sequence.update(65310);
        check(sequence.count()==2&&sequence.value(22,65310)>0,"user priority");
        sequence.stop();check(sequence.update(70000)==0&&sequence.count()==0,"no hidden repeats");
    }
    public static void main(String[] args)throws Exception{
        schedule();
        SwingUtilities.invokeAndWait(()->{
            for(String key:Ink.catalog){
                var surface=Example.surface(key);
                check(((java.awt.geom.RoundRectangle2D)surface.outline(0)).getArcWidth()==70,"card arc "+key);
                Cards.dispose(key,(JComponent)surface.getComponent(0));
            }
        });
        var root=Files.createTempDirectory("catalog-test-");
        try(Board board=new Board(root)){
            sample(board);
            SwingUtilities.invokeAndWait(()->{gallery(board);narrow(board);keyboardVisibility(board);});
        }finally{
            try(var files=Files.walk(root)){for(var f:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(f);}
        }
        System.out.println("Catalog · all 47 by category, real cards, double instances, search, focus and stagger passed");
    }
}
