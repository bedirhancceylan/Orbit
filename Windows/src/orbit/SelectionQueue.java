package orbit;

import java.awt.AWTEvent;
import java.awt.Component;
import java.awt.EventQueue;
import java.awt.event.MouseEvent;
import java.util.function.Predicate;
import javax.swing.SwingUtilities;

/** Select before Swing dispatches a press to a widget. Consuming the press in
 * an AWTEventListener alone still fires buttons and leaves a separate click. */
final class SelectionQueue extends EventQueue {
    private final Predicate<Component> select;
    private boolean selecting, dragged;

    SelectionQueue(Predicate<Component> select) { this.select=select; }
    void dragged() { dragged=true; }
    void uninstall() { pop(); }

    @Override protected void dispatchEvent(AWTEvent event) {
        if(event instanceof MouseEvent e){
            if(e.getID()==MouseEvent.MOUSE_PRESSED && SwingUtilities.isLeftMouseButton(e)){
                dragged=false;
                selecting=(e.isControlDown() || e.isShiftDown()) && !CardGestures.owns(e) && select.test(e.getComponent());
                if(selecting)return;
            }
            if(e.getID()==MouseEvent.MOUSE_DRAGGED && selecting)return;
            if(e.getID()==MouseEvent.MOUSE_RELEASED && selecting && SwingUtilities.isLeftMouseButton(e))return;
            if(e.getID()==MouseEvent.MOUSE_CLICKED && (selecting || dragged) && SwingUtilities.isLeftMouseButton(e))return;
        }
        super.dispatchEvent(event);
    }
}
