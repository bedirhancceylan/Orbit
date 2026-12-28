package orbit;

import java.awt.Dimension;
import java.awt.Point;
import java.awt.Rectangle;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.TreeSet;
import java.util.HashMap;

/** Cached legal positions of a single widget or rigid group in AWT screen units. */
public final class FreePlacement {
    private static final int GAP = 6;
    private record Event(long x, long from, long to, int delta) {}
    private record Run(long top, long bottom) {}
    private record Strip(long left, long right, List<Run> runs) {
        long nearestY(long y) {
            int lo = 0, hi = runs.size();
            while (lo < hi) {
                int mid = (lo + hi) >>> 1;
                if (runs.get(mid).bottom < y) lo = mid + 1;
                else hi = mid;
            }
            if (lo == runs.size()) return runs.get(lo - 1).bottom;
            long next = runs.get(lo).top;
            if (next <= y) return y;
            if (lo == 0) return next;
            long previous = runs.get(lo - 1).bottom;
            return y - previous <= next - y ? previous : next;
        }
    }
    private final List<Strip> strips = new ArrayList<>();

    /** Members are relative to the top left of the group. Empty means a solid frame. */
    public FreePlacement(Rectangle area, Dimension size, List<Rectangle> obstacles, List<Rectangle> members) {
        if (area.isEmpty() || size.width <= 0 || size.height <= 0
                || area.width < size.width || area.height < size.height) return;
        long left = area.x, top = area.y;
        long endX = Math.min(Integer.MAX_VALUE, left + area.width - size.width) + 1;
        long endY = Math.min(Integer.MAX_VALUE, top + area.height - size.height) + 1;
        Rectangle extent = new Rectangle(size);
        List<Rectangle> parts = members.isEmpty() ? List.of(extent) : members;
        for (Rectangle part : parts) if (part.isEmpty() || !extent.contains(part)) return;

        // A padded obstacle forbids translations in an open interval per axis.
        // Half-open integer events retain positions with exactly six units of clearance.
        List<Event> events = new ArrayList<>();
        var edges = new TreeSet<Long>();
        edges.add(top);
        edges.add(endY);
        for (Rectangle box : obstacles) {
            if (box.isEmpty()) continue;
            for (Rectangle part : parts) {
                long x0 = Math.max(left, (long) box.x - GAP - part.x - part.width + 1);
                long x1 = Math.min(endX, (long) box.x + box.width + GAP - part.x);
                long y0 = Math.max(top, (long) box.y - GAP - part.y - part.height + 1);
                long y1 = Math.min(endY, (long) box.y + box.height + GAP - part.y);
                if (x0 >= x1 || y0 >= y1) continue;
                if (x0 == left && x1 == endX && y0 == top && y1 == endY) return;
                events.add(new Event(x0, y0, y1, 1));
                events.add(new Event(x1, y0, y1, -1));
                edges.add(y0);
                edges.add(y1);
            }
        }

        // Between successive horizontal events the same vertical runs are free.
        // Compressed edges keep the scan independent of physical display resolution.
        events.sort(Comparator.comparingLong(Event::x));
        events.add(new Event(endX, top, endY, 0));
        var index = new HashMap<Long, Integer>();
        long[] ys = new long[edges.size()];
        int i = 0;
        for (Long edge : edges) {
            index.put(edge, i);
            ys[i++] = edge;
        }
        int[] changes = new int[ys.length];
        long start = left;
        for (Event event : events) {
            if (start < event.x) {
                List<Run> runs = new ArrayList<>();
                int depth = 0;
                long first = top;
                for (int j = 0; j < ys.length; j++) {
                    int next = depth + changes[j];
                    if (depth == 0 && next > 0 && first < ys[j]) runs.add(new Run(first, ys[j] - 1));
                    if (depth > 0 && next == 0) first = ys[j];
                    depth = next;
                }
                if (first < endY) runs.add(new Run(first, endY - 1));
                if (!runs.isEmpty()) {
                    int last = strips.size() - 1;
                    if (last >= 0 && strips.get(last).right + 1 == start && strips.get(last).runs.equals(runs)) {
                        start = strips.remove(last).left;
                    }
                    strips.add(new Strip(start, event.x - 1, runs));
                }
                start = event.x;
            }
            changes[index.get(event.from)] += event.delta;
            changes[index.get(event.to)] -= event.delta;
        }
    }

    /** Minimum Euclidean movement. Ties prefer left, then top. Null means no fit. */
    public Point nearest(Point proposed) {
        double best = Double.POSITIVE_INFINITY;
        int bestX = 0, bestY = 0;
        for (Strip strip : strips) {
            long x = Math.max(strip.left, Math.min(proposed.x, strip.right));
            double dx = x - proposed.x;
            if (dx * dx >= best) continue;
            long y = strip.nearestY(proposed.y);
            double dy = y - proposed.y;
            double cost = dx * dx + dy * dy;
            if (cost < best) {
                best = cost;
                bestX = (int) x;
                bestY = (int) y;
                if (cost == 0) break;
            }
        }
        return Double.isFinite(best) ? new Point(bestX, bestY) : null;
    }
}
