package orbit;

import java.awt.AWTEvent;
import java.awt.Component;
import java.awt.EventQueue;
import java.awt.Point;
import java.awt.Window;
import java.awt.event.MouseEvent;
import java.util.function.Predicate;
import javax.swing.SwingUtilities;

/** Select before Swing dispatches a press to a widget. Consuming the press in
 * an AWTEventListener alone still fires buttons and leaves a separate click. */
final class SelectionQueue extends EventQueue {
    /** How long the second half of a double click can be on its way, and how far it can wander. */
    private static final int CALM=400,STEADY=16;
    private final Predicate<Component> select;
    private boolean selecting, dragged, late;
    private Component target;
    private Point place;
    private long released;

    SelectionQueue(Predicate<Component> select) { this.select=select; }
    void dragged() { dragged=true; }
    void uninstall() { pop(); }

    private static Component top(Component part){
        while(!(part instanceof Window)&&part.getParent()!=null)part=part.getParent();
        return part;
    }
    /** Whether the first press would still meet the same part. A window that lies over its place by now hides it. */
    private boolean stands(MouseEvent e,Point at){
        var window=top(e.getComponent());
        var spot=SwingUtilities.convertPoint(e.getComponent(),e.getX()+place.x-at.x,e.getY()+place.y-at.y,window);
        if(!window.contains(spot)){
            if(!target.isShowing())return false;
            window=top(target);spot=new Point(place);SwingUtilities.convertPointFromScreen(spot,window);
        }
        return SwingUtilities.getDeepestComponentAt(window,spot.x,spot.y)==target;
    }
    /** The first click may open a page, close one or move the rows up. The second one was
     * meant for what stood there before and must not press what stands there now. Where
     * nothing has changed it is a quick press on the part beside it. */
    private boolean stray(MouseEvent e) {
        var source=e.getComponent();
        var hit=SwingUtilities.getDeepestComponentAt(source,e.getX(),e.getY());
        if(hit==null)hit=source;
        var at=new Point(e.getXOnScreen(),e.getYOnScreen());
        boolean card=hit instanceof Cards.Surface||SwingUtilities.getAncestorOfClass(Cards.Surface.class,hit)!=null;
        if(card&&target!=null&&target!=hit&&e.getWhen()-released<CALM&&at.distance(place)<=STEADY&&!stands(e,at))return true;
        target=hit;place=at;released=e.getWhen();
        return false;
    }
    @Override protected void dispatchEvent(AWTEvent event) {
        if(event instanceof MouseEvent e){
            if(e.getID()==MouseEvent.MOUSE_PRESSED && SwingUtilities.isLeftMouseButton(e)){
                dragged=false;
                late=stray(e);
                selecting=!late && (e.isControlDown() || e.isShiftDown()) && !CardGestures.owns(e) && select.test(e.getComponent());
                if(selecting)return;
            }
            if(SwingUtilities.isLeftMouseButton(e) && late && (e.getID()==MouseEvent.MOUSE_PRESSED || e.getID()==MouseEvent.MOUSE_DRAGGED
                    || e.getID()==MouseEvent.MOUSE_RELEASED || e.getID()==MouseEvent.MOUSE_CLICKED))return;
            if(e.getID()==MouseEvent.MOUSE_RELEASED && SwingUtilities.isLeftMouseButton(e))released=e.getWhen();
            if(e.getID()==MouseEvent.MOUSE_DRAGGED && selecting)return;
            if(e.getID()==MouseEvent.MOUSE_RELEASED && selecting && SwingUtilities.isLeftMouseButton(e))return;
            if(e.getID()==MouseEvent.MOUSE_CLICKED && (selecting || dragged) && SwingUtilities.isLeftMouseButton(e))return;
        }
        super.dispatchEvent(event);
    }
}
