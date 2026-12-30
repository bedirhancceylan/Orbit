package orbit;

import java.awt.*;
import java.awt.event.MouseEvent;
import java.awt.image.BufferedImage;
import java.nio.file.Files;
import java.util.List;
import java.util.Properties;
import javax.swing.*;
import static java.awt.event.MouseEvent.*;

/** Exercises Swing event dispatch without a window, pointer injection or user data. */
public final class GestureTest {
    private static void check(boolean ok,String message){
        if(!ok)throw new AssertionError(message);
    }
    private static MouseEvent event(Component c,int id,int modifiers,int x){
        if(id==MOUSE_PRESSED||id==MOUSE_DRAGGED)modifiers|=BUTTON1_DOWN_MASK;
        return new MouseEvent(c,id,1,modifiers,60,60,x,85,1,false,id==MOUSE_DRAGGED?NOBUTTON:BUTTON1);
    }
    private static void click(SelectionQueue queue,Component c,int modifiers){
        queue.dispatchEvent(event(c,MOUSE_PRESSED,modifiers,60));
        // A user can release Ctrl/Shift before releasing the mouse.
        queue.dispatchEvent(event(c,MOUSE_RELEASED,0,60));
        queue.dispatchEvent(event(c,MOUSE_CLICKED,0,60));
    }
    private static void widgets(){
        Properties data=new Properties();
        JComponent timer=TimeCards.create("timer",data,()->{},false);
        timer.setSize(352,176);
        JButton button=new JButton("Action");button.setSize(160,110);
        JButton outside=new JButton("Catalog");outside.setSize(160,110);
        int[] selected={0},actions={0};
        button.addActionListener(e->actions[0]++);
        outside.addActionListener(e->actions[0]++);
        SelectionQueue queue=new SelectionQueue(source->{
            if(source==outside)return false;
            selected[0]++;
            return true;
        });
        for(int modifier:new int[]{CTRL_DOWN_MASK,SHIFT_DOWN_MASK}){
            click(queue,timer,modifier);
            click(queue,button,modifier);
        }
        check(selected[0]==4&&actions[0]==0&&data.isEmpty(),"Selection activated a control");
        click(queue,outside,CTRL_DOWN_MASK);
        click(queue,button,0);
        check(actions[0]==2,"Ordinary buttons or non-widget controls blocked");
        queue.dispatchEvent(event(timer,MOUSE_PRESSED,0,60));
        queue.dragged();
        queue.dispatchEvent(event(timer,MOUSE_RELEASED,0,90));
        queue.dispatchEvent(event(timer,MOUSE_CLICKED,0,90));
        check(data.isEmpty(),"Drag triggered a second click");
        click(queue,timer,0);
        check("running".equals(data.getProperty("time.state")),"Timer click did not recover");
        check(!TimeCards.silence(timer)&&"running".equals(data.getProperty("time.state")),"Mute stopped a timer");
        TimeCards.dispose(timer);
    }
    private static void controls(){
        JPanel card=new JPanel(null);card.setSize(352,176);
        JSlider slider=new JSlider();slider.setBounds(25,40,180,40);card.add(slider);
        JScrollBar scrollbar=new JScrollBar();scrollbar.setBounds(305,0,20,175);card.add(scrollbar);
        scrollbar.doLayout();
        for(int modifiers:new int[]{0,ALT_DOWN_MASK,SHIFT_DOWN_MASK,CTRL_DOWN_MASK}){
            check(CardGestures.owns(event(card,MOUSE_PRESSED,modifiers,60)),"Nested slider not protected");
            check(CardGestures.owns(event(slider,MOUSE_PRESSED,modifiers,60)),"Slider not protected");
        }
        for(Component child:scrollbar.getComponents()){
            check(CardGestures.owns(event(child,MOUSE_PRESSED,0,0)),"Scrollbar child not protected");
        }
        for(Component c:new Component[]{new JTextField(),new JSpinner(),new JList<>(),new JComboBox<>(),scrollbar})
            check(CardGestures.owns(event(c,MOUSE_PRESSED,0,60)),"Control not protected");
        check(!CardGestures.owns(event(new JButton(),MOUSE_PRESSED,0,60)),"Ctrl/Shift selection precedes ordinary buttons");
        check(CardGestures.blocksMove(event(new JButton(),MOUSE_PRESSED,0,60)),"A button press must not move the widget");
        check(!CardGestures.owns(new MouseEvent(card,MOUSE_PRESSED,1,0,12,5,1,false,BUTTON1)),"Background should allow dragging");
        var queue=new SelectionQueue(c->{throw new AssertionError("Control triggered group selection");});
        click(queue,card,CTRL_DOWN_MASK);
    }
    private static final class Host implements Gallery.Host {
        int added,ghosts,muted;
        boolean protectedIcons=true,automatic;
        public void addCard(String kind,Point p){added++;}
        public void ghost(String kind,Point p,BufferedImage image){ghosts++;}
        public void silence(){muted++;}
        public void favorite(String kind){}
        public void cancel(){}
        public void arrange(){}
        public void undo(){}
        public void icons(boolean on){protectedIcons=on;}
        public void autoShift(boolean on){automatic=on;}
        public void hideCatalog(){}
        public void exit(){}
    }
    private static JButton button(Container parent,String text){
        for(Component child:parent.getComponents()){
            if(child instanceof JButton b&&text.equals(b.getText()))return b;
            if(child instanceof Container sub){
                var button=button(sub,text);
                if(button!=null)return button;
            }
        }
        return null;
    }
    private static void catalog(Board board){
        var host=new Host();
        var gallery=new Gallery(board,host);
        var cover=((JPanel)gallery.grid.getComponent(0)).getComponent(0);
        cover.dispatchEvent(event(cover,MOUSE_PRESSED,0,60));
        cover.dispatchEvent(event(cover,MOUSE_DRAGGED,0,90));
        check(gallery.hasPointer()&&host.ghosts==1,"Drag did not begin");
        gallery.cancelPointer();
        cover.dispatchEvent(event(cover,MOUSE_DRAGGED,0,105));
        cover.dispatchEvent(event(cover,MOUSE_RELEASED,0,105));
        check(host.ghosts==1&&host.added==0,"Cancelled drag restarted");
        cover.dispatchEvent(event(cover,MOUSE_PRESSED,0,60));
        cover.dispatchEvent(event(cover,MOUSE_DRAGGED,0,100));
        cover.dispatchEvent(event(cover,MOUSE_RELEASED,0,100));
        check(host.ghosts==2&&host.added==1&&!gallery.hasPointer(),"Next drag failed");
        button(gallery,"Alarmları sustur").doClick(0);
        check(host.muted==1,"Silence command unavailable");
        var placement=(JMenu)button(gallery,"Ayarlar").getComponentPopupMenu().getComponent(0);
        check("Yerleşim".equals(placement.getText()),"Missing placement section");
        var protect=(JCheckBoxMenuItem)placement.getItem(0);
        var automatic=(JCheckBoxMenuItem)placement.getItem(1);
        check(protect.isSelected()&&!automatic.isSelected(),"Unexpected default placement options");
        automatic.doClick(0);
        check(host.protectedIcons&&host.automatic,"Automatic adjustment changed manual protection");
        protect.doClick(0);
        check(!host.protectedIcons&&host.automatic,"Manual protection changed automatic adjustment");
    }
    public static void main(String[] args)throws Exception{
        var one=new Rectangle(0,0,900,600);
        var two=new Rectangle(-1200,-100,1200,750);
        var point=new Point(-400,150);
        check(WindowsDesktop.screen(point,List.of(one,two)).equals(two),"Wrong monitor");
        check(WindowsDesktop.screen(point,List.of(one)).equals(one),"Removed monitor");
        var dir=Files.createTempDirectory("orbit-gesture-");
        try(Board board=new Board(dir)){
            SwingUtilities.invokeAndWait(()->{widgets();controls();catalog(board);});
        } finally {
            Files.deleteIfExists(dir.resolve("orbit.lock"));
            Files.deleteIfExists(dir);
        }
        System.out.println("Gestures: slider ownership, selection, buttons, timer, drag cancellation, mute, screen removal passed");
    }
}
