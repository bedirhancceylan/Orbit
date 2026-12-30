package orbit;

import java.awt.Component;
import java.awt.Point;
import java.awt.event.MouseEvent;
import javax.swing.*;
import javax.swing.text.JTextComponent;

/** Decide who owns a drag at mouse-down. The owner keeps the whole gesture,
 * including motion outside a thumb, its track or the widget itself. */
final class CardGestures {
    private CardGestures() {}
    interface DragRegion { boolean tracksDrag(Point local); }
    interface PressRegion { boolean tracksPress(Point local); }

    static boolean owns(MouseEvent e){return owns(e,false);}
    // Ctrl/Shift selection has priority over a button action, never over a text
    // selection or an existing drag. Plain presses on actions cannot move the card.
    static boolean blocksMove(MouseEvent e){return owns(e,true);}
    private static boolean owns(MouseEvent e,boolean moving) {
        Component source = e.getComponent();
        if (source == null) return false;
        // Native presses can target a window. Swing can also retarget the
        // press to a slider's thumb or an arrow button inside a scrollbar.
        Component hit = SwingUtilities.getDeepestComponentAt(source, e.getX(), e.getY());
        for (Component c = hit == null ? source : hit; c != null; c = c.getParent()) {
            if(moving&&(c instanceof AbstractButton||c instanceof PressRegion region&&region.tracksPress(
                    SwingUtilities.convertPoint(source,e.getPoint(),c))))return true;
            if (c instanceof JSlider || c instanceof JScrollBar || c instanceof JTextComponent
                    || c instanceof JSpinner || c instanceof JComboBox || c instanceof JList
                    || c instanceof JTable || c instanceof JTree) return true;
            if (c instanceof DragRegion region && region.tracksDrag(
                    SwingUtilities.convertPoint(source, e.getPoint(), c))) return true;
        }
        return false;
    }
}
