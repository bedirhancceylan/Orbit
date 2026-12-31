package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import javax.imageio.ImageIO;

/** Which signs can the font of the cards draw on this Windows, and what would fill the gaps? */
public final class Letters {
    static Set<Integer> constants(Path classes) throws Exception {
        var all = new TreeSet<Integer>();
        try (var files = Files.walk(classes)) {
            for (Path file : files.filter(f -> f.toString().endsWith(".class") && !f.toString().contains("Sheet") && !f.toString().contains("Letters")).toList())
                try (var in = new DataInputStream(new BufferedInputStream(Files.newInputStream(file)))) {
                    in.readInt(); in.readInt();
                    int n = in.readUnsignedShort();
                    for (int i = 1; i < n; i++) switch (in.readUnsignedByte()) {
                        case 1 -> in.readUTF().codePoints().filter(c -> c > 0x7e).forEach(all::add);
                        case 3, 4, 9, 10, 11, 12, 17, 18 -> in.readInt();
                        case 5, 6 -> { in.readLong(); i++; }
                        case 7, 8, 16, 19, 20 -> in.readUnsignedShort();
                        case 15 -> { in.readUnsignedByte(); in.readUnsignedShort(); }
                        default -> throw new IOException("constant pool");
                    }
                }
        }
        return all;
    }
    static Font composite(Font font) {
        try {
            var type = Class.forName("sun.font.FontUtilities");
            return (Font) type.getMethod("getCompositeFontUIResource", Font.class).invoke(null, font);
        } catch (ReflectiveOperationException | RuntimeException problem) { System.out.println("no composite: " + problem); return font; }
    }
    public static void main(String[] args) throws Exception {
        var out = Files.createDirectories(Path.of(args[1]));
        Font plain = CardStyle.font(Font.PLAIN, 14), bold = CardStyle.font(Font.BOLD, 14);
        System.out.println(System.getProperty("java.version") + " · " + plain.getFontName() + " · " + bold.getFontName());
        for (int c : constants(Path.of(args[0])))
            if (!plain.canDisplay(c) || !bold.canDisplay(c)) System.out.printf("MISSING U+%04X %s%n", c, Character.getName(c));
        String[] texts = {"Ders notu 🙂 📚 ✓ ⇄ ↺ ↗", "夜に駆ける · YOASOBI", "사랑 · 汉语 · हिन्दी", "Привет · Καλημέρα · سلام · שלום", "👩‍💻 🇹🇷 ❤️ é ñ ğ"};
        Font[] fonts = {plain, new Font(Font.DIALOG, Font.PLAIN, 14), composite(plain), composite(bold)};
        String[] names = {"Segoe UI", "Dialog", "Segoe UI + Dialog", "Segoe UI bold + Dialog"};
        var image = new BufferedImage(1200, 90 + 80 * texts.length * 2, BufferedImage.TYPE_INT_RGB);
        var g = image.createGraphics(); Cards.quality(g); g.scale(2, 2); g.setColor(Cards.bg); g.fillRect(0, 0, 9999, 9999);
        int y = 20;
        for (String text : texts) {
            for (int f = 0; f < fonts.length; f++) {
                System.out.println(names[f] + " · " + text + " · first missing " + fonts[f].canDisplayUpTo(text));
                g.setFont(new Font(Font.DIALOG, Font.PLAIN, 9)); g.setColor(CardStyle.SUB); g.drawString(names[f], 10, y);
                g.setFont(fonts[f]); g.setColor(CardStyle.FG); g.drawString(text, 140, y); y += 19;
            }
            y += 6;
        }
        g.dispose(); ImageIO.write(image, "PNG", out.resolve("letters.png").toFile());
        for (String family : GraphicsEnvironment.getLocalGraphicsEnvironment().getAvailableFontFamilyNames())
            if (family.startsWith("Segoe")) System.out.println("family " + family);
    }
}
