package orbit;

import java.awt.*;
import java.awt.font.FontRenderContext;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import javax.swing.*;
import javax.swing.text.JTextComponent;
import static orbit.ToolsTest.check;

/** No sign of the program and no name a person writes may turn into an empty box,
 * and every letter is painted where it was measured. */
public final class LettersTest {
    /** Every text a class holds, read from its constant pool. */
    private static Set<Integer> signs(Path file) throws IOException {
        var found=new TreeSet<Integer>();
        try(var in=new DataInputStream(new BufferedInputStream(Files.newInputStream(file)))){
            in.readInt();in.readInt();
            int count=in.readUnsignedShort();
            for(int i=1;i<count;i++)switch(in.readUnsignedByte()){
                case 1->in.readUTF().codePoints().filter(c->c>0x7e).forEach(found::add);
                case 3,4,9,10,11,12,17,18->in.readInt();
                case 5,6->{in.readLong();i++;}
                case 7,8,16,19,20->in.readUnsignedShort();
                case 15->{in.readUnsignedByte();in.readUnsignedShort();}
                default->throw new IOException("Constant pool of "+file);
            }
        }
        return found;
    }
    private static void program(boolean windows) throws Exception {
        var signs=new TreeSet<Integer>();
        Path home=Path.of(CardStyle.class.getProtectionDomain().getCodeSource().getLocation().toURI());
        try(var files=Files.list(home.resolve("orbit"))){
            for(Path file:files.filter(f->f.toString().endsWith(".class")).toList())signs.addAll(signs(file));
        }
        check(signs.contains((int)'ş')&&signs.contains((int)'✓')&&signs.contains((int)'₺'),"The program was read");
        if(!windows)return;
        for(int weight:new int[]{Font.PLAIN,Font.BOLD})for(int sign:signs)
            check(CardStyle.font(weight,14).canDisplay(sign),"No letter for U+%04X %s".formatted(sign,Character.getName(sign)));
    }
    private static void people(){
        for(String name:List.of("Ders notu 🙂 📚","夜に駆ける · YOASOBI","사랑 · 汉语","Привет · Καλημέρα","سلام · שלום","Beyoncé · Sigur Rós"))
            for(Font font:List.of(CardStyle.font(Font.PLAIN,13),CardStyle.font(Font.BOLD,20),CardStyle.mono(14)))
                check(font.canDisplayUpTo(name)<0,"Boxes in "+name);
    }
    private static void caret(JTextComponent field,FontRenderContext exact) throws Exception {
        String text=field.getText();field.setSize(900,60);field.doLayout();
        for(int i=0;i<=text.length();i++){
            double caret=field.modelToView2D(i).getX()-field.getInsets().left,letter=field.getFont().getStringBounds(text,0,i,exact).getWidth();
            check(Math.abs(caret-letter)<1,"The caret stands "+(caret-letter)+" beside letter "+i);
        }
    }
    public static void main(String[] args) throws Exception {
        boolean windows=System.getProperty("os.name","").startsWith("Windows");
        program(windows);
        if(windows)people();
        SwingUtilities.invokeAndWait(()->{
            try{
                String text="Haftalık rapor için kaynakları topla ve taslağı yaz, sonra oku";
                var exact=CardStyle.metrics(new JPanel(),CardStyle.font(Font.PLAIN,14)).getFontRenderContext();
                check(exact.usesFractionalMetrics(),"Exact widths");
                caret(Tools.input(text,"Etiket"),exact);caret(Tools.area(text,"Notunu yaz"),exact);
                for(JComponent words:List.of(Tools.text(text,13,Color.WHITE),Tools.result(text,17,Color.WHITE),Tools.button(text,()->{}))){
                    var inner=words.getInsets();
                    double painted=words.getFont().getStringBounds(text,exact).getWidth();
                    check(Math.abs(words.getPreferredSize().width-inner.left-inner.right-painted)<=1.5,"Room for the words");
                }
                check(!CardStyle.font(Font.BOLD,20).getFontName().equals(CardStyle.font(Font.PLAIN,20).getFontName())&&CardStyle.font(Font.BOLD,20).getSize()==20,"Weight and size");
            }catch(Exception failure){throw new RuntimeException(failure);}
        });
        System.out.println("Letters · signs of the program"+(windows?", names in other alphabets":" (fonts checked on Windows only)")+", caret and room for words passed");
    }
}
