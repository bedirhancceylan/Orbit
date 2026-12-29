package orbit;

import java.awt.Dimension;
import java.awt.Point;
import java.awt.Rectangle;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Random;

/** Standalone tests. No Windows session, third-party framework or Explorer access needed. */
public final class GeometryTest {
    private static void equal(Object expected, Object actual) {
        if (!Objects.equals(expected, actual)) throw new AssertionError("Expected " + expected + ", got " + actual);
    }

    public static void main(String[] args) throws IOException {
        single();
        grouped();
        monitors();
        iconProtection();
        exhaustive();
        System.out.println("Geometry tests passed (1,280 exhaustive requests plus boundaries, gaps and mixed DPI).");
    }

    private static void iconProtection() {
        Rectangle screen = new Rectangle(0, 0, 900, 600);
        Dimension size = new Dimension(100, 70);
        Rectangle folder = new Rectangle(760, 80, 80, 100);
        Rectangle second = new Rectangle(765, 400, 75, 90);
        List<Rectangle> first = DesktopIcons.protectedAreas(List.of(folder, second));
        equal(List.of(new Rectangle(750, 70, 100, 120), new Rectangle(755, 390, 95, 110)), first);
        var before = new FreePlacement(screen, size, first, List.of());
        equal(new Point(800, 240), before.nearest(new Point(800, 240))); // free gap at the right edge
        Point desired = new Point(362, 250);
        equal(desired, before.nearest(desired));
        folder.setLocation(430, 230);
        equal(new Rectangle(750, 70, 100, 120), first.get(0));
        var after = new FreePlacement(screen, size, DesktopIcons.protectedAreas(List.of(folder, second)), List.of());
        equal(new Point(314, 250), after.nearest(desired)); // 100-wide widget + 16 clearance
        equal(new Point(800, 80), after.nearest(new Point(800, 80)));
        equal(new Point(0, 0), after.nearest(new Point(0, 0)));
        var scans = new WindowsDesktop.IconRefresh();
        equal(true, scans.begin(0, false));
        for (int i = 1; i < 100; i++) equal(false, scans.begin(i * 1000000L, false));
        equal(false, scans.finish());
        equal(false, scans.begin(600000000L, false));
        equal(true, scans.begin(1500000000L, false));
        equal(false, scans.begin(3000000000L, false));
        equal(false, scans.begin(3300000000L, true));
        equal(true, scans.finish()); // one outstanding retry
        equal(true, scans.begin(3400000000L, true));
        equal(false, scans.finish());
    }

    private static void single() {
        var area = new Rectangle(0, 0, 600, 400);
        var size = new Dimension(100, 50);
        var box = new Rectangle(200, 180, 64, 94);
        var map = new FreePlacement(area, size, List.of(box, box), List.of());
        equal(new Point(94, 180), map.nearest(new Point(122, 180)));
        equal(new Point(270, 190), map.nearest(new Point(254, 190)));
        equal(new Point(150, 124), map.nearest(new Point(150, 130)));
        equal(new Point(150, 280), map.nearest(new Point(150, 256)));
        equal(new Point(94, 180), map.nearest(new Point(94, 180)));
        equal(new Point(500, 350), map.nearest(new Point(560, 400)));
        equal(null, new FreePlacement(area, size, List.of(area), List.of()).nearest(new Point()));
        equal(null, new FreePlacement(area, new Dimension(601, 100), List.of(), List.of()).nearest(new Point()));
        var tie = new Rectangle(200, 0, 100, 400);
        equal(new Point(94, 50), new FreePlacement(area, size, List.of(tie), List.of()).nearest(new Point(200, 50)));
    }

    private static void grouped() {
        var area = new Rectangle(-600, -400, 600, 400);
        var size = new Dimension(300, 50);
        var parts = List.of(new Rectangle(0, 0, 100, 50), new Rectangle(200, 0, 100, 50));
        var map = new FreePlacement(area, size, List.of(new Rectangle(-394, -300, 88, 50)), parts);
        for (int x : new int[]{ -520, -500, -480 }) {
            equal(new Point(-500, -300), map.nearest(new Point(x, -300)));
        }
        equal(new Point(-300, -50), map.nearest(new Point()));
        equal(null, new FreePlacement(area, new Dimension(100, 50), List.of(), parts).nearest(new Point()));
        equal(null, new FreePlacement(area, size, List.of(area), parts).nearest(new Point()));
    }

    private static void monitors() throws IOException {
        if (!System.getProperty("os.name", "").startsWith("Windows")) equal(List.of(), DesktopIcons.read());
        var displays = List.of(
                new DesktopIcons.Display(new Rectangle(-1920, -240, 1280, 720), 1.5, 1.5),
                new DesktopIcons.Display(new Rectangle(0, 0, 1920, 1080), 1, 1),
                new DesktopIcons.Display(new Rectangle(1920, 0, 1536, 864), 1.25, 1.25));
        equal(List.of(), DesktopIcons.parse("END\r\n", displays));
        equal(List.of(new Rectangle(-1919, -238, 18, 18), new Rectangle(8, 8, 20, 30),
                new Rectangle(1936, 32, 32, 48)),
                DesktopIcons.parse("-1918 -237 -1892 -211\r\n8 8 28 38\r\n1940 40 1980 100\r\nEND\r\n", displays));
        equal(List.of(new Rectangle(1900, 50, 20, 50), new Rectangle(1920, 40, 8, 40)),
                DesktopIcons.parse("1900 50 1930 100\nEND", displays));
        for (String invalid : List.of("", "1 2 3 4", "1 2 3\nEND", "7 2 3 4\nEND", "a b c d\nEND",
                "5000 100 5050 180\nEND", "1 2 3 4\n5000 100 5050 180\nEND")) {
            try {
                DesktopIcons.parse(invalid, displays);
                throw new AssertionError("Accepted incomplete or corrupt bounds");
            } catch (IOException expected) { /* Reject the entire scan. */ }
        }
    }

    private static void exhaustive() {
        var random = new Random(716);
        var area = new Rectangle(-17, -15, 47, 38);
        for (int i = 0; i < 160; i++) {
            var size = new Dimension(10 + random.nextInt(10), 8 + random.nextInt(7));
            var parts = new ArrayList<Rectangle>();
            if (i % 2 != 0) {
                parts.add(new Rectangle(0, 0, 4, 4));
                parts.add(new Rectangle(size.width - 4, size.height - 4, 4, 4));
            }
            var boxes = new ArrayList<Rectangle>();
            for (int j = 0; j < i % 9; j++) {
                boxes.add(new Rectangle(random.nextInt(54) - 20, random.nextInt(44) - 18,
                        random.nextInt(10) + 1, random.nextInt(10) + 1));
            }
            var map = new FreePlacement(area, size, boxes, parts);
            if (parts.isEmpty()) parts.add(new Rectangle(size));
            for (Rectangle r : boxes) r.grow(6, 6);
            List<Point> allowed = new ArrayList<>();
            for (int x = area.x; x <= area.x + area.width - size.width; x++) {
                nextOrigin: for (int y = area.y; y <= area.y + area.height - size.height; y++) {
                    for (Rectangle part : parts) {
                        Rectangle frame = new Rectangle(part);
                        frame.translate(x, y);
                        for (Rectangle box : boxes) if (frame.intersects(box)) continue nextOrigin;
                    }
                    allowed.add(new Point(x, y));
                }
            }
            for (int trial = 0; trial < 8; trial++) {
                Point cursor = new Point(random.nextInt(64) - 26, random.nextInt(58) - 28);
                Point best = null;
                for (Point p : allowed) if (best == null || p.distanceSq(cursor) < best.distanceSq(cursor)) best = p;
                equal(best, map.nearest(cursor));
            }
        }
    }
}
