package orbit;

import java.awt.AWTEvent;
import java.awt.Component;
import java.awt.EventQueue;
import java.awt.Point;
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

    /** The first click may open a page, close one or move the rows up. The second one was
     * meant for what stood there before and must not press what stands there now. */
    private boolean stray(MouseEvent e) {
        var source=e.getComponent();
        var hit=SwingUtilities.getDeepestComponentAt(source,e.getX(),e.getY());
        if(hit==null)hit=source;
        var at=new Point(e.getXOnScreen(),e.getYOnScreen());
        boolean card=hit instanceof Cards.Surface||SwingUtilities.getAncestorOfClass(Cards.Surface.class,hit)!=null;
        if(card&&target!=null&&target!=hit&&e.getWhen()-released<CALM&&at.distance(place)<=STEADY)return true;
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
