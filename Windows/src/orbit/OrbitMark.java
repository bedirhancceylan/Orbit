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
import java.awt.geom.Point2D;
import java.awt.image.BufferedImage;

/** Orbit's 1024-unit mark. Same y-up coordinates and sRGB stops as OrbitMark.swift. */
final class OrbitMark {
    private OrbitMark() {}

    static BufferedImage icon(int w) {
        if (w < 1) throw new IllegalArgumentException("Icon width must be positive");
        boolean small = w <= 64;
        BufferedImage surface = new BufferedImage(w, w, BufferedImage.TYPE_INT_ARGB);
        Graphics2D g = surface.createGraphics();
        try {
            g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
            g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL, RenderingHints.VALUE_STROKE_PURE);
            g.translate(0, w);
            g.scale(w / 1024.0, -w / 1024.0);
            drawPlate(g, small);
            g.translate(512, 512);
            if (small) g.scale(1.06, 1.06);
            g.rotate(0.54);
            drawOrbit(g, small);
        } finally {
            g.dispose();
        }
        return surface;
    }

    private static Color tint(int rgb, double opacity) {
        return new Color(rgb | ((int) Math.round(255 * opacity) << 24), true);
    }

    private static float[] stops(int count) {
        float[] stops = new float[count];
        for (int i = 0; i < count; ++i) stops[i] = (float) i / (count - 1);
        return stops;
    }

    // The Java2D gradient paints sample pixel origins. Match the centre
    // used by the reference drawing, leaving all path coordinates untouched.
    private static Point2D.Float sampleOffset(Graphics2D g) {
        AffineTransform t = g.getTransform();
        // Map a (-0.5, -0.5) device-pixel translation back to the gradient's user space.
        double k = -0.5 / t.getDeterminant();
        return new Point2D.Float((float)(k * (t.getScaleY() - t.getShearX())),
                                 (float)(k * (t.getScaleX() - t.getShearY())));
    }

    private static void blend(Graphics2D g, Shape mask, float x, float y, float u, float v, Color... colors) {
        Point2D.Float d = sampleOffset(g);
        g.setPaint(new LinearGradientPaint(x + d.x, y + d.y, u + d.x, v + d.y, stops(colors.length), colors));
        g.fill(mask);
    }

    private static void spot(Graphics2D g, Shape mask, float x, float y, float radius, Color... colors) {
        Point2D.Float d = sampleOffset(g);
        g.setPaint(new RadialGradientPaint(x + d.x, y + d.y, radius, stops(colors.length), colors));
        g.fill(mask);
    }

    private static Shape sun(double radius) {
        return new Ellipse2D.Double(261 - radius, 5 - radius, 2 * radius, 2 * radius);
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
        blend(g, plate, 485, 960, 510, 80,
                new Color(0x292431), new Color(0x14131b), new Color(0x211721));
        spot(g, plate, 306, 275, 415, tint(0xff5500, 0.18), tint(0xff5300, 0));
        spot(g, plate, 754, 720, 285, tint(0xffb432, 0.15), tint(0xffb432, 0));

        Area rim = new Area(new BasicStroke(small ? 16 : 8).createStrokedShape(plate));
        rim.intersect(new Area(plate));
        blend(g, rim, 512, 905, 512, 100,
                tint(0xffffff, 0.42), tint(0xffdbb9, 0.04), tint(0xffad80, 0.23));
    }

    private static void drawOrbit(Graphics2D g, boolean small) {
        Path2D.Double band = new Path2D.Double(Path2D.WIND_EVEN_ODD);
        band.moveTo(267, 128);
        band.curveTo(80, 399, -342, 284, -342, -18);
        band.curveTo(-342, -339, 99, -387, 278, -121);
        band.curveTo(211, -116, 156, -88, 108, -38);
        band.curveTo(13, -179, -185, -151, -185, -20);
        band.curveTo(-185, 121, 1, 162, 105, 47);
        band.curveTo(147, 92, 202, 126, 267, 128);
        band.closePath();
        blend(g, band, -130, -252, 100, 247,
                new Color(0xff4900), new Color(0xff8b0b), new Color(0xffdc31), new Color(0xffef86));
        spot(g, band, -206, -1, 232, tint(0xc12c00, 0.83), tint(0xef3800, 0));

        Path2D.Double fold = new Path2D.Double(Path2D.WIND_EVEN_ODD);
        fold.moveTo(-342, -18);
        fold.curveTo(-322, 110, -127, 132, -55, 118);
        fold.lineTo(111, 0);
        fold.lineTo(369, 0);
        fold.lineTo(369, 340);
        fold.lineTo(-370, 340);
        fold.closePath();
        Area crest = new Area(fold);
        crest.intersect(new Area(band));
        blend(g, crest, -328, 18, 118, 243,
                new Color(0xff6908), new Color(0xffbc0a), new Color(0xffeb52));

        spot(g, sun(small ? 100 : 94), 251, 56, 136,
                new Color(0xffffac), new Color(0xffdf24), new Color(0xff9d08));
    }
}
