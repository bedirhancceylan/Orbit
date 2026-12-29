package orbit;

import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Graphics2D;
import java.awt.LinearGradientPaint;
import java.awt.RadialGradientPaint;
import java.awt.RenderingHints;
import java.awt.Shape;
import java.awt.geom.AffineTransform;
import java.awt.geom.Area;
import java.awt.geom.Ellipse2D;
import java.awt.geom.Path2D;
import java.awt.image.BufferedImage;
import java.awt.image.DataBufferInt;

/** Orbit's 1024-unit mark. Same y-up coordinates and sRGB stops as OrbitMark.swift. */
final class OrbitMark {
    private OrbitMark() {}

    static BufferedImage icon(int w) {
        if (w < 1) throw new IllegalArgumentException("Icon width must be positive");
        boolean small = w <= 64;
        // At 16 px the gap around the satellite is less than one pixel wide.
        int samples = small ? 8 : w <= 256 ? 4 : 1;
        int side = w * samples;
        BufferedImage surface = new BufferedImage(side, side, BufferedImage.TYPE_INT_ARGB_PRE);
        Graphics2D g = surface.createGraphics();
        try {
            g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
            g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL, RenderingHints.VALUE_STROKE_PURE);
            g.translate(0, side);
            g.scale(side / 1024.0, -side / 1024.0);
            drawPlate(g, small);
            g.translate(512, 512);
            if (small) g.scale(1.08, 1.08);
            g.rotate(0.69);
            drawOrbit(g, small);
        } finally {
            g.dispose();
        }
        return resolve(surface, w, samples);
    }

    private static Color tint(int rgb, double opacity) {
        return new Color(rgb | ((int) Math.round(255 * opacity) << 24), true);
    }

    private static float[] stops(int count) {
        float[] stops = new float[count];
        for (int i = 0; i < count; ++i) stops[i] = (float) i / (count - 1);
        return stops;
    }

    private static void blend(Graphics2D g, Shape mask, float x, float y, float u, float v, Color... colors) {
        g.setPaint(new LinearGradientPaint(x, y, u, v, stops(colors.length), colors));
        g.fill(mask);
    }

    private static void spot(Graphics2D g, Shape mask, float x, float y, float radius, Color... colors) {
        g.setPaint(new RadialGradientPaint(x, y, radius, stops(colors.length), colors));
        g.fill(mask);
    }

    private static Shape oval(double x, double y, double a, double b) {
        return new Ellipse2D.Double(x - a, y - b, 2 * a, 2 * b);
    }

    private static void drawPlate(Graphics2D g, boolean small) {
        double edge = small ? 66 : 100;
        double scale = (1024 - 2 * edge) / 824;
        AffineTransform transform = AffineTransform.getTranslateInstance(edge, edge);
        transform.scale(scale, scale);
        Path2D.Double corner = new Path2D.Double();
        corner.moveTo(571, 0);
        corner.curveTo(767, 0, 824, 57, 824, 253);
        Path2D.Double plate = new Path2D.Double();
        plate.moveTo(512, edge);
        for (int i = 0; i < 4; ++i) {
            plate.append(corner.getPathIterator(transform), true);
            transform.translate(824, 0);
            transform.quadrantRotate(1);
        }
        plate.closePath();
        blend(g, plate, 478, 930, 570, 132,
                new Color(0x24283d), new Color(0x0b0d19), new Color(0x181634));
        spot(g, plate, 320, 238, 425, tint(0x3635ed, 0.33), tint(0x111122, 0));
        spot(g, plate, 774, 771, 330, tint(0x3efcdf, 0.14), tint(0x111122, 0));

        Area rim = new Area(new BasicStroke(small ? 17 : 9).createStrokedShape(plate));
        rim.intersect(new Area(plate));
        blend(g, rim, 512, 905, 512, 100,
                tint(0xffffff, 0.46), tint(0xffffff, 0.08), tint(0xadc6ff, 0.28));
    }

    private static void drawOrbit(Graphics2D g, boolean small) {
        Area ring = new Area(oval(0, 0, 363, 254));
        ring.subtract(new Area(oval(small ? 0 : 14, 0, small ? 201 : 219, small ? 97 : 123)));
        int gap = small ? 143 : 127;
        ring.subtract(new Area(oval(305, 0, gap, gap)));
        blend(g, ring, -235, -232, 145, 249,
                new Color(0xb15cff), new Color(0x525aff), new Color(0x1faaff), new Color(0x6bffdb));
        spot(g, ring, -256, 51, 278, tint(0x1c1c87, 0.65), tint(0x5542dc, 0));

        if (!small) {
            Path2D.Double fold = new Path2D.Double();
            fold.moveTo(-363, 0);
            fold.curveTo(-333, 111, -206, 144, -55, 113);
            fold.lineTo(246, 0);
            fold.lineTo(452, -20);
            fold.lineTo(452, 304);
            fold.lineTo(-420, 310);
            fold.closePath();
            Area crest = new Area(fold);
            crest.intersect(ring);
            blend(g, crest, 160, 196, -340, 46,
                    new Color(0xd4fff9), new Color(0x3ae3da), new Color(0x5594ff));
        }
        int dot = small ? 92 : 80;
        spot(g, oval(305, 0, dot, dot), 293, 40, 121,
                new Color(0xf5ffb8), new Color(0xc5ff55), new Color(0x89f45e));
    }

    // Average premultiplied samples before converting to the straight ARGB used by Cards.
    // This preserves the transparent plate edge on both dark and light desktops.
    private static BufferedImage resolve(BufferedImage surface, int size, int samples) {
        int[] data = ((DataBufferInt) surface.getRaster().getDataBuffer()).getData();
        BufferedImage image = new BufferedImage(size, size, BufferedImage.TYPE_INT_ARGB);
        int[] output = ((DataBufferInt) image.getRaster().getDataBuffer()).getData();
        int pitch = surface.getWidth(), count = samples * samples;
        for (int y = 0; y < size; ++y) {
            for (int x = 0; x < size; ++x) {
                int a = 0, r = 0, g = 0, b = 0;
                for (int j = 0; j < samples; ++j) {
                    int offset = (y * samples + j) * pitch + x * samples;
                    for (int i = 0; i < samples; ++i) {
                        int pixel = data[offset + i];
                        a += pixel >>> 24;
                        r += (pixel >>> 16) & 255;
                        g += (pixel >>> 8) & 255;
                        b += pixel & 255;
                    }
                }
                int alpha = (a + count / 2) / count;
                if (alpha == 0) continue;
                output[y * size + x] = (alpha << 24)
                        | (((r * 255 + a / 2) / a) << 16)
                        | (((g * 255 + a / 2) / a) << 8)
                        | ((b * 255 + a / 2) / a);
            }
        }
        return image;
    }
}
