package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.awt.datatransfer.StringSelection;
import java.io.*;
import java.math.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.security.MessageDigest;
import java.time.*;
import java.util.*;
import java.util.function.Supplier;
import java.util.stream.IntStream;
import javax.imageio.*;
import javax.imageio.stream.ImageInputStream;
import javax.swing.*;
import static orbit.Tools.*;

final class ToolWork {
    static void build(Card c){
        switch(c.kind){
            case "files"->new FileShelf(c);
            case "tasks"->new TaskList(c,System::currentTimeMillis);
            case "reading","apps"->new LinkList(c);
            case "budget"->new Spending(c,()->YearMonth.now(Tools.time));
            case "note","words"->note(c);
            case "compare"->compare(c);
            case "color"->color(c);
            case "photo"->photo(c);
            case "checksum"->checksum(c);
            case "codec"->codec(c);
            case "epoch"->epoch(c);
            case "calculator"->calculator(c);
            case "units"->units(c);
            default->throw new IllegalArgumentException(c.kind);
        }
    }
    private static boolean copy(Card c,String value){
        if(c.preview||c.closed()||value.isEmpty())return false;
        try{Toolkit.getDefaultToolkit().getSystemClipboard().setContents(new StringSelection(value),null);return true;}
        catch(RuntimeException ex){c.error(Ui.t("Pano şu anda kullanılamıyor."));return false;}
    }
    /** A check that draws itself from its short end, 0 to 1. It starts at a place on the middle line. */
    static void tick(Graphics2D g,double x,double mid,double size,double share){
        if(share<.02)return;
        var path=new Path2D.Double();path.moveTo(x,mid);path.lineTo(x+size*.375,mid+size*.375);path.lineTo(x+size,mid-size*.375);
        float whole=(float)(size*(Math.hypot(.375,.375)+Math.hypot(.625,.75)));
        g.setStroke(share>=1?new BasicStroke(1.5f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND):
            new BasicStroke(1.5f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND,1,new float[]{(float)share*whole,2*whole},0));
        g.draw(path);
    }
    /** The same beside words. It comes with the motion of its owner. */
    record Tick(JComponent owner) implements Icon {
        public int getIconWidth(){return 11;}
        public int getIconHeight(){return 11;}
        public void paintIcon(Component c,Graphics original,int x,int y){
            var g=(Graphics2D)original.create();Cards.quality(g);g.setColor(c.getForeground());tick(g,x+1,y+5.5,8,ResultMotion.of(owner).fraction());g.dispose();
        }
    }
    /** A number in words that rolls to its next value. What the keyboard writes stands there at once, and words without a digit too. */
    static final class Rolling extends CardStyle.Words {
        private final RollingDigits digits=new RollingDigits();
        private final ResultMotion motion=ResultMotion.of(this);
        /** One that is typed follows a field while somebody writes into it. */
        Rolling(int size,Color color,boolean typed){
            putClientProperty("html.disable",true);setFont(font(size));setForeground(color);
            addPropertyChangeListener("text",e->{
                var cause=EventQueue.getCurrentEvent();
                if(typed&&(cause instanceof java.awt.event.KeyEvent||cause instanceof java.awt.event.InputMethodEvent))motion.stop();else motion.start();
            });
        }
        boolean moving(){return motion.running();}
        @Override protected void paintComponent(Graphics original){
            String text=getText();var g=(Graphics2D)original.create();Cards.quality(g);
            double wide=text==null||text.chars().noneMatch(Character::isDigit)?-1:RollingDigits.width(g,getFont(),text);
            if(wide<0||wide>getWidth()-getInsets().right+1){g.dispose();super.paintComponent(original);return;}
            long now=System.nanoTime();digits.set(g,getFont(),text,now,motion.running());
            var metrics=getFontMetrics(getFont());int align=getHorizontalAlignment();
            int room=getWidth()-getInsets().right;double x=align==SwingConstants.CENTER?(room-wide)/2:align==SwingConstants.RIGHT?room-wide:0;
            digits.paint(g,getForeground(),x,(getHeight()+metrics.getAscent()-metrics.getDescent())/2.,now);g.dispose();
        }
    }
    /** Says "Kopyalandı" only when the clipboard has taken the text. */
    private static JButton copyButton(Card c,String title,Supplier<String> value,Runnable after){
        var button=button(title,()->{});Runnable again=()->{button.setIcon(null);button.setText(Ui.t(title));button.setForeground(white);};
        var back=new javax.swing.Timer(1400,e->again.run());back.setRepeats(false);
        // Another text is not the one that was copied.
        button.addPropertyChangeListener("enabled",e->{if(back.isRunning()){back.stop();again.run();}});
        button.addActionListener(e->{
            if(!copy(c,value.get()))return;
            button.setPreferredSize(null);int width=button.getPreferredSize().width;
            button.setText(Ui.t("Kopyalandı"));button.setIcon(new Tick(button));button.setForeground(green);ResultMotion.of(button).start();
            // The button never becomes narrower, so nothing beside it jumps.
            if(button.getPreferredSize().width<width)button.setPreferredSize(new Dimension(width,button.getPreferredSize().height));
            back.restart();after.run();
        });
        return button;
    }
    static int wordCount(String text){
        int count=0;boolean space=true;
        for(int i=0;i<text.length();){
            int point=text.codePointAt(i);i+=Character.charCount(point);
            boolean boundary=Character.isWhitespace(point)||Character.isSpaceChar(point);
            if(space&&!boundary)count++;
            space=boundary;
        }
        return count;
    }
    private static void note(Card c){
        JTextArea input=area(c.preview?Ui.t("Bugün için kısa notlar")+"\n\n"+Ui.t("Proje taslağını tamamla."):c.get("text",""),c.kind.equals("words")?"Kaynak metin":"Notunu yaz");
        input.setFont(CardStyle.font(Font.PLAIN,16));input.setBorder(BorderFactory.createEmptyBorder(11,11,11,11));
        Ui.accessible(input,Tools.originalName(c.kind));
        JLabel status=result("",13,faint);c.add(scroll(input));
        var copy=copyButton(c,"Kopyala",input::getText,()->ResultMotion.of(input).start());
        copy.setEnabled(!input.getText().isEmpty());
        if(c.kind.equals("words"))c.head(Tools.originalName(c.kind),copy);
        else c.top(row(text("Not",16,white),row(status,copy)));
        Runnable update=()->{
            String s=input.getText();copy.setEnabled(!s.isEmpty());
            if(!s.equals(c.get("text",""))){
                if(c.kind.equals("note")){
                    status.setText("");
                    c.onWrite(ok->{
                        status.setForeground(ok?green:coral);
                        status.setText(Ui.t(ok?"Kaydedildi":"Kaydedilemedi"));
                    });
                }
                c.put("text",s);
            }
            if(c.kind.equals("words"))status.setText(counts(s,input.getLineCount()));
        };
        if(c.kind.equals("words")){
            c.foot(status);
            Runnable rule=()->status.setToolTipText(Ui.t("Boşluklar sözcükleri ayırır. Karakter bir Unicode kod noktasıdır, bir emoji birden çok sayılabilir."));
            rule.run();Ui.on(status,rule);
        }
        else Ui.on(c,()->{
            if(!status.getText().isEmpty())status.setText(Ui.t(status.getForeground().equals(green)?"Kaydedildi":"Kaydedilemedi"));
        });
        listen(input,update);if(c.kind.equals("words")){
            update.run();Ui.on(c,()->status.setText(counts(input.getText(),input.getLineCount())));
        }
    }
    static String counts(String s,int lines){
        int words=wordCount(s),length=s.codePointCount(0,s.length());
        if(Ui.en())return words+(words==1?" Word":" Words")+" · "+length+(length==1?" Character":" Characters")+
            " · "+lines+(lines==1?" Line":" Lines");
        return words+" sözcük  ·  "+length+" karakter  ·  "+lines+" satır";
    }
    static String linkText(FontMetrics metrics,String value,int width){
        int slash=value.indexOf('/'),tail=value.lastIndexOf('/');
        if(metrics.stringWidth(value)<=width)return value;
        if(slash<0)return site(metrics,value,width);
        String host=value.substring(0,slash);
        String end=value.substring(tail);
        String prefix=host+(tail==slash?"":"/…");
        if(metrics.stringWidth(prefix+end)<=width)return prefix+end;
        if(metrics.stringWidth(prefix)>width-40)return site(metrics,host,width);
        return prefix+CardStyle.fit(metrics,end,width-metrics.stringWidth(prefix));
    }
    /** The end of an address says whose it is, so a long one loses its beginning. */
    private static String site(FontMetrics metrics,String host,int width){
        String shown=host;
        while(metrics.stringWidth(shown)>width&&host.indexOf('.')>=0){host=host.substring(host.indexOf('.')+1);shown="…"+host;}
        return CardStyle.fit(metrics,shown,width);
    }
    static URI safeURL(String input){
        URI uri=URI.create(input.strip());
        if(!"https".equalsIgnoreCase(uri.getScheme())||uri.getHost()==null||uri.getUserInfo()!=null)throw new IllegalArgumentException();
        return uri;
    }
    private static File pick(Card c,String title,String... kinds){
        if(c.preview)return null;
        var picked=Tools.files(c,title,false,kinds);return picked.length==0?null:picked[0];
    }
    private static void mark(JTextArea field,int from,int to,boolean current){
        var tint=current?new Color(0xb4546e):new Color(0x5e3244);
        try{
            // A line break has no width of its own, so it gets the one of a letter.
            boolean end=to==from+1&&field.getText(from,1).equals("\n");
            field.getHighlighter().addHighlight(from,to,!end?new javax.swing.text.DefaultHighlighter.DefaultHighlightPainter(tint):(g,first,last,room,text)->{
                try{var place=text.modelToView2D(first).getBounds();g.setColor(tint);g.fillRect(place.x,place.y,8,place.height);}
                catch(javax.swing.text.BadLocationException invalid){throw new IllegalStateException(invalid);}
            });
        }catch(javax.swing.text.BadLocationException invalid){throw new IllegalStateException(invalid);}
    }
    private static void show(JTextArea field,int place){
        try{
            var line=field.modelToView2D(Math.min(place,field.getDocument().getLength()));
            if(line!=null)field.scrollRectToVisible(new Rectangle((int)line.getX(),(int)line.getY()-14,40,(int)line.getHeight()+28));
        }catch(javax.swing.text.BadLocationException invalid){throw new IllegalStateException(invalid);}
    }
    private static void compare(Card c){
        JTextArea a=area(c.preview?"func next() { return 24 }":"","İlk metin"),b=area(c.preview?"func next() { return 54 }":"","İkinci metin");
        Ui.accessible(a,"İlk metin");Ui.accessible(b,"İkinci metin");
        for(var t:new JTextArea[]{a,b})t.setFont(CardStyle.mono(14));
        JLabel diff=result("İki metni yapıştır",13,faint);int[] at={0};
        var found=new ArrayList<TextDiff.Change>();var ways=grid(1,2);
        Runnable paint=()->{
            for(var field:new JTextArea[]{a,b})field.getHighlighter().removeAllHighlights();
            for(int i=0;i<found.size();i++){
                var change=found.get(i);mark(a,change.fromA(),change.toA(),i==at[0]);mark(b,change.fromB(),change.toB(),i==at[0]);
            }
            boolean empty=a.getText().isEmpty()&&b.getText().isEmpty();
            ways.setVisible(found.size()>1);diff.setForeground(empty?faint:found.isEmpty()?green:coral);
            if(found.isEmpty()){diff.setText(Ui.t(empty?"İki metni yapıştır":"Metinler aynı"));return;}
            var change=found.get(at[0]);
            diff.setText((found.size()==1?Ui.t("Tek fark"):Ui.t("Fark ")+(at[0]+1)+" / "+found.size())+
                "  ·  "+Ui.t("Satır ")+change.lineA()+"  ·  "+Ui.t("Karakter ")+change.character());
        };
        java.util.function.IntConsumer go=step->{
            if(found.isEmpty())return;
            at[0]=Math.floorMod(at[0]+step,found.size());paint.run();
            show(a,found.get(at[0]).fromA());show(b,found.get(at[0]).fromB());
        };
        ways.add(small("Yukarı","Önceki fark",()->go.accept(-1)));ways.add(small("Aşağı","Sonraki fark",()->go.accept(1)));
        var top=panel(new BorderLayout());top.add(text("Metin karşılaştır",15,white));top.add(ways,BorderLayout.EAST);top.setPreferredSize(new Dimension(240,30));
        c.top(top);c.add(grid(2,1,scroll(a),scroll(b)));c.foot(diff);
        Runnable update=()->{
            found.clear();found.addAll(TextDiff.changes(a.getText(),b.getText()));at[0]=0;paint.run();
        };
        Ui.on(c,paint);listen(a,update);listen(b,update);update.run();
    }
    private static void color(Card c){
        JLabel val=center("",23,white),rgb=center("",14,faint);
        var tint=ResultMotion.of(c);
        Color[] prior={null};
        JPanel swatch=new JPanel(){
            @Override protected void paintComponent(Graphics graphics){
                var g=(Graphics2D)graphics.create();Cards.quality(g);
                g.setColor(getBackground());g.fillRoundRect(1,1,getWidth()-2,getHeight()-2,26,26);
                if(prior[0]!=null&&tint.running()){
                    g.setComposite(AlphaComposite.SrcOver.derive((float)tint.rest()));
                    g.setColor(prior[0]);g.fillRoundRect(1,1,getWidth()-2,getHeight()-2,26,26);
                    g.setComposite(AlphaComposite.SrcOver);
                }
                g.setColor(CardStyle.EDGE);g.drawRoundRect(1,1,getWidth()-2,getHeight()-2,26,26);g.dispose();
            }
        };swatch.setOpaque(false);swatch.setPreferredSize(new Dimension(105,100));
        Runnable update=()->{
            Color color=new Color(c.number("rgb",c.preview?0x7c6cfa:0x699fff));
            val.setText(String.format("#%06X",color.getRGB()&0xffffff));swatch.setBackground(color);
            rgb.setText("RGB  "+color.getRed()+"   "+color.getGreen()+"   "+color.getBlue());
        };
        c.add(swatch,BorderLayout.WEST);c.add(grid(2,1,val,rgb));update.run();
        if(!c.preview)c.foot(grid(1,2,button("Renk seç",()->{
            var code=input(val.getText(),"HEX veya RGB");var map=new Spectrum(swatch.getBackground());
            // White and black have no hue, so a place on the map is never read back from its code.
            boolean[] pointing={false};
            map.picked=color->{pointing[0]=true;code.setText("#%06X".formatted(color.getRGB()&0xffffff));pointing[0]=false;};
            listen(code,()->{Color typed=parseColor(code.getText());if(typed!=null&&!pointing[0])map.show(typed);});
            code.setPreferredSize(new Dimension(118,34));
            var body=panel(new BorderLayout(10,0));var side=panel(new GridBagLayout());side.add(code);body.add(side,BorderLayout.WEST);body.add(map);
            CardSheet.form(c,"Renk seç",body,"#7C6CFA veya 124 108 250","Kullan",code,()->{
                Color color=parseColor(code.getText());if(color==null)return "HEX veya RGB değerini kontrol et.";
                if(!color.equals(swatch.getBackground())){prior[0]=swatch.getBackground();c.put("rgb",""+color.getRGB());update.run();tint.start();}
                return null;
            });
        }),copyButton(c,"HEX kopyala",val::getText,()->{})));
    }
    /** "#7C6CFA", "7cf", "124, 108, 250" or "rgb(124 108 250)". */
    static Color parseColor(String text){
        String value=text.strip().toLowerCase(Locale.ROOT);
        String hex=value.startsWith("#")?value.substring(1):value;
        if(hex.matches("[0-9a-f]{3}"))hex=hex.replaceAll("(.)","$1$1");
        if(hex.matches("[0-9a-f]{6}"))return new Color(Integer.parseInt(hex,16));
        var numbers=value.replaceAll("^rgba?\\(|\\)$","").strip().split("[\\s,;/]+");
        if(numbers.length!=3)return null;
        int[] parts=new int[3];
        for(int i=0;i<3;i++){
            if(!numbers[i].matches("\\d{1,3}"))return null;
            parts[i]=Integer.parseInt(numbers[i]);if(parts[i]>255)return null;
        }
        return new Color(parts[0],parts[1],parts[2]);
    }
    /** All hues from left to right, white above and black below. */
    private static final class Spectrum extends JPanel implements CardGestures.DragRegion {
        java.util.function.Consumer<Color> picked=color->{};
        private double x,y;
        private java.awt.image.BufferedImage map;
        Spectrum(Color start){
            setOpaque(false);show(start);setFocusable(true);setCursor(Cursor.getPredefinedCursor(Cursor.CROSSHAIR_CURSOR));
            Ui.accessible(this,"Renk haritası");
            var mouse=new java.awt.event.MouseAdapter(){
                private void take(java.awt.event.MouseEvent e){
                    requestFocusInWindow();move((e.getX()-1.)/(getWidth()-2),(e.getY()-1.)/(getHeight()-2));
                }
                @Override public void mousePressed(java.awt.event.MouseEvent e){if(SwingUtilities.isLeftMouseButton(e))take(e);}
                @Override public void mouseDragged(java.awt.event.MouseEvent e){if(SwingUtilities.isLeftMouseButton(e))take(e);}
            };
            addMouseListener(mouse);addMouseMotionListener(mouse);
            for(var key:Map.of("LEFT",new double[]{-.01,0},"RIGHT",new double[]{.01,0},"UP",new double[]{0,-.03},"DOWN",new double[]{0,.03}).entrySet())
                registerKeyboardAction(e->move(x+key.getValue()[0],y+key.getValue()[1]),KeyStroke.getKeyStroke(key.getKey()),WHEN_FOCUSED);
        }
        @Override public boolean tracksDrag(Point where){return true;}
        private void move(double toX,double toY){
            x=Math.max(0,Math.min(1,toX));y=Math.max(0,Math.min(1,toY));repaint();picked.accept(at(x,y));
        }
        void show(Color color){
            float[] hsb=Color.RGBtoHSB(color.getRed(),color.getGreen(),color.getBlue(),null);
            x=hsb[0];y=hsb[2]<.999?1-hsb[2]/2:hsb[1]/2;repaint();
        }
        private static Color at(double x,double y){
            return y<=.5?Color.getHSBColor((float)Math.min(x,.9999),(float)(2*y),1):Color.getHSBColor((float)Math.min(x,.9999),1,(float)(2-2*y));
        }
        @Override protected void paintComponent(Graphics original){
            var g=(Graphics2D)original.create();Cards.quality(g);int w=getWidth(),h=getHeight();
            if(map==null||map.getWidth()!=w||map.getHeight()!=h){
                map=new java.awt.image.BufferedImage(w,h,java.awt.image.BufferedImage.TYPE_INT_RGB);
                for(int i=0;i<w;i++)for(int j=0;j<h;j++)map.setRGB(i,j,at(i/(double)w,j/(double)h).getRGB());
            }
            var shape=new RoundRectangle2D.Double(1,1,w-2,h-2,18,18);
            var part=(Graphics2D)g.create();part.clip(shape);part.drawImage(map,0,0,null);part.dispose();
            g.setColor(isFocusOwner()?green:CardStyle.EDGE);g.setStroke(new BasicStroke(isFocusOwner()?2:1));g.draw(shape);
            double px=1+x*(w-2),py=1+y*(h-2);
            g.setStroke(new BasicStroke(3));g.setColor(new Color(0,0,0,150));g.draw(new Ellipse2D.Double(px-7,py-7,14,14));
            g.setStroke(new BasicStroke(1.8f));g.setColor(white);g.draw(new Ellipse2D.Double(px-7,py-7,14,14));g.dispose();
        }
        @Override public Dimension getPreferredSize(){return new Dimension(150,52);}
    }
    private static Image readPhoto(File file) throws IOException{
        try(ImageInputStream stream=ImageIO.createImageInputStream(file)){
            if(stream==null)throw new IOException();
            Iterator<ImageReader> readers=ImageIO.getImageReaders(stream);if(!readers.hasNext())throw new IOException();
            ImageReader r=readers.next();
            try{
                r.setInput(stream,true,true);
                int w=r.getWidth(0),h=r.getHeight(0);if((long)w*h>100_000_000)throw new IOException();
                ImageReadParam params=r.getDefaultReadParam();int step=Math.max(1,(Math.max(w,h)+1599)/1600);
                params.setSourceSubsampling(step,step,0,0);return upright(r.read(0,params),turned(file));
            }finally{r.dispose();}
        }
    }
    /** How the camera was held, 1 to 8 as in the Exif standard. Phones store a portrait lying on its side. */
    static int turned(File file){
        try(var in=new DataInputStream(new BufferedInputStream(new FileInputStream(file)))){
            if(in.readUnsignedShort()!=0xffd8)return 1;
            while(true){
                int marker=in.readUnsignedShort(),length=in.readUnsignedShort()-2;
                if(marker>>8!=0xff||marker==0xffda||length<0)return 1;
                var part=java.nio.ByteBuffer.wrap(in.readNBytes(length));
                if(marker!=0xffe1||length<14||part.getInt(0)!=0x45786966)continue;
                part=part.slice(6,length-6);
                part.order(part.get(0)=='I'?java.nio.ByteOrder.LITTLE_ENDIAN:java.nio.ByteOrder.BIG_ENDIAN);
                int first=part.getInt(4)+2;
                for(int i=0;i<part.getShort(first-2);i++)if(part.getShort(first+12*i)==0x112){
                    int way=part.getShort(first+12*i+8);return way>=1&&way<=8?way:1;
                }
                return 1;
            }
        }catch(IOException|RuntimeException unknown){return 1;}
    }
    static java.awt.image.BufferedImage upright(java.awt.image.BufferedImage image,int way){
        int w=image.getWidth(),h=image.getHeight();
        if(way==1)return image;
        var turn=switch(way){
            case 2->new AffineTransform(-1,0,0,1,w,0);
            case 3->new AffineTransform(-1,0,0,-1,w,h);
            case 4->new AffineTransform(1,0,0,-1,0,h);
            case 5->new AffineTransform(0,1,1,0,0,0);
            case 6->new AffineTransform(0,1,-1,0,h,0);
            case 7->new AffineTransform(0,-1,-1,0,h,w);
            default->new AffineTransform(0,-1,1,0,0,w);
        };
        var whole=new java.awt.image.BufferedImage(way>4?h:w,way>4?w:h,java.awt.image.BufferedImage.TYPE_INT_RGB);
        var g=whole.createGraphics();g.drawImage(image,turn,null);g.dispose();return whole;
    }
    // Original vector artwork for the empty state. No sample image ever enters the user's photo store.
    static void landscape(Graphics2D g,int w,int h){
        g.setPaint(new LinearGradientPaint(0,0,0,h,new float[]{0,.38f,.62f,1},
            new Color[]{new Color(0x1e2251),new Color(0xc15d88),new Color(0xffbb88),new Color(0x282143)}));
        g.fillRect(0,0,w,h);
        for(int i=0;i<90;i++){
            double x=(i*.618%1)*w,y=(i*.6749%1)*h*.35,r=.5+(i%5)*.22;
            g.setColor(new Color(255,245,222,65+(i%7)*20));g.fill(new Ellipse2D.Double(x,y,r,r));
        }
        double sunX=w*.65,sunY=h*.42,r=h*.126;
        g.setPaint(new RadialGradientPaint((float)sunX,(float)sunY,(float)r*2.8f,new float[]{0,1},
            new Color[]{new Color(255,187,102,196),new Color(248,98,40,0)}));g.fillRect(0,0,w,h);
        g.setPaint(new GradientPaint(0,(float)(sunY-r),new Color(0xfff6c9),0,(float)(sunY+r),new Color(0xffbf6a)));
        g.fill(new Ellipse2D.Double(sunX-r,sunY-r,r*2,r*2));
        for(int layer=0;layer<4;layer++){
            Path2D ridge=new Path2D.Double();ridge.moveTo(0,h);
            for(int x=0;x<=w;x++){
                double v=x/(double)w,q=layer*3.31;
                double y=.48+layer*.084+.074*Math.sin(v*5.8+q)+.043*Math.sin(v*13+q)+.015*Math.cos(52*v+q);
                double texture=.004*Math.sin(x*.6)+.006*Math.sin(x*.11+q);
                if(layer>=2)texture-=.026*Math.pow(.5+.5*Math.sin(x*1.723),3);
                ridge.lineTo(x,(y+texture)*h);
            }
            ridge.lineTo(w,h);ridge.closePath();
            g.setColor(new Color(new int[]{0xab536d,0x69395f,0x37284d,0x191d34}[layer]));g.fill(ridge);
        }
        g.setPaint(new GradientPaint(0,h*.82f,new Color(0x453353),0,h,new Color(0x1a1d37)));
        g.fill(new Rectangle2D.Double(0,h*.82,w,h*.2));
        g.setColor(new Color(255,174,121,105));
        for(int i=0;i<48;i++){
            double y=h*(.823+i*.0036),x=sunX+Math.sin(i*7.8)*(5+i*.29),span=(6+Math.cos(i*3.45)*3)*(1.8+i*.026);
            g.draw(new Line2D.Double(x-span,y,x+span,y));
        }
    }
    static Rectangle photoBounds(int w,int h,int a,int b,boolean fill){
        double sx=(double)w/a,sy=(double)h/b,scale=fill?Math.max(sx,sy):Math.min(sx,sy);
        int x=Math.max(1,(int)Math.round(scale*a)),y=Math.max(1,(int)Math.round(scale*b));
        return new Rectangle((w-x)/2,(h-y)/2,x,y);
    }
    private static void photo(Card c){
        Image[] img={null};var reveal=ResultMotion.of(c);JLabel msg=text("Fotoğraf",15,white);
        var canvas=art((g,w,h)->{
            Image image=img[0];g.clip(new RoundRectangle2D.Double(0,0,w,h,25,25));
            if(image==null){
                if(c.preview)landscape(g,w,h);
                else{
                    g.setColor(ink);g.fillRoundRect(0,0,w,h,25,25);
                    g.setColor(faint);g.setStroke(new BasicStroke(2,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                    g.drawRoundRect(w/2-30,h/2-24,60,48,12,12);
                    g.drawOval(w/2+6,h/2-15,10,10);
                    g.drawPolyline(new int[]{w/2-28,w/2-9,w/2+5,w/2+15,w/2+27},new int[]{h/2+12,h/2-6,h/2+9,h/2,h/2+15},5);
                }
                return;
            }
            int a=image.getWidth(null),b=image.getHeight(null);
            boolean fill=c.get("fit","").equals("fill");
            Rectangle bounds=photoBounds(w,h,a,b,fill);
            g.setRenderingHint(RenderingHints.KEY_INTERPOLATION,RenderingHints.VALUE_INTERPOLATION_BICUBIC);
            if(reveal.running())g.setComposite(AlphaComposite.SrcOver.derive((float)(1-.23*reveal.rest())));
            g.drawImage(image,bounds.x,bounds.y,bounds.width,bounds.height,null);
        });
        c.add(canvas);
        var mode=button("",()->{});mode.setVisible(false);
        Runnable sync=()->{mode.setText(c.get("fit","").equals("fill")?Ui.t("Sığdır"):Ui.t("Doldur"));canvas.repaint();};
        Ui.on(c,sync);mode.addActionListener(e->{c.put("fit",c.get("fit","").equals("fill")?"fit":"fill");sync.run();reveal.start();});
        java.util.function.Consumer<File> load=f->{
            if(c.busy())return;
            msg.setText(Ui.t("Yükleniyor…"));c.async(()->readPhoto(f),image->{
                img[0]=image;c.put("path",f.getAbsolutePath());msg.setText(Ui.t("Fotoğraf"));mode.setVisible(true);sync.run();reveal.start();
            },()->msg.setText(Ui.t("Fotoğraf okunamadı")));
        };
        var choose=button("Seç",()->{if(!c.busy()){File f=pick(c,"Fotoğraf seç","jpg","jpeg","png","gif","bmp");if(f!=null)load.accept(f);}});
        CardStyle.accent(choose,green);c.top(row(msg,row(mode,choose)));
        if(!c.preview&&!c.get("path","").isBlank())load.accept(new File(c.get("path","")));
    }
    static String digest(InputStream input)throws Exception{
        MessageDigest digest=MessageDigest.getInstance("SHA-256");
        byte[] block=new byte[65536];int n;
        while((n=input.read(block))>=0){
            if(Thread.currentThread().isInterrupted())throw new IOException();digest.update(block,0,n);
        }
        return HexFormat.of().formatHex(digest.digest());
    }
    /** A file that changes while it is read would get the digest of a mixture that never existed. */
    static String digest(java.nio.file.Path file)throws Exception{
        Object before=state(file);String result;
        try(InputStream input=Files.newInputStream(file)){result=digest(input);}
        if(!before.equals(state(file)))throw new ConcurrentModificationException();
        return result;
    }
    private static Object state(java.nio.file.Path file)throws IOException{return java.util.List.of(Files.size(file),Files.getLastModifiedTime(file));}
    static final String SAMPLE_HASH="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
    private static void checksum(Card c){
        JTextArea out=area(c.preview?SAMPLE_HASH:"","SHA-256");
        out.setEditable(false);out.setWrapStyleWord(false);out.setFont(CardStyle.mono(13));
        out.getAccessibleContext().setAccessibleName("SHA-256");
        JButton copy=copyButton(c,"Kopyala",out::getText,()->{});copy.setEnabled(c.preview);
        var heading=text("SHA-256 özeti",16,white);
        c.add(scroll(out));c.top(row(heading,copy));
        JButton select=button("Dosya seç",()->{});CardStyle.accent(select,green);
        select.addActionListener(e->{
            if(c.busy()||c.closed())return;
            File f=pick(c,"Dosya seç");if(f==null)return;
            copy.setEnabled(false);select.setEnabled(false);out.setText(Ui.t("Hesaplanıyor…"));
            heading.setText(FileShelf.fitName(heading.getFontMetrics(heading.getFont()),f.getName(),211));
            heading.getAccessibleContext().setAccessibleName(f.getName());heading.setToolTipText(" "+f.getName());
            boolean[] moved={false};
            c.async(()->{
                try{return digest(f.toPath());}catch(ConcurrentModificationException change){moved[0]=true;throw change;}
            },result->{out.setText(result);out.setCaretPosition(0);ResultMotion.of(out).start();select.setEnabled(true);copy.setEnabled(true);},
            ()->{out.setText(Ui.t(moved[0]?"Dosya değişti. Yeniden seç.":"Dosya okunamadı."));select.setEnabled(true);});
        });
        c.foot(select);
    }
    static String encode(String value,boolean url,boolean decode){
        var charset=StandardCharsets.UTF_8;
        if(!decode)return url?URLEncoder.encode(value,charset):Base64.getEncoder().encodeToString(value.getBytes(charset));
        // Long Base64 is often broken into lines.
        byte[] bytes=url?percent(value):Base64.getDecoder().decode(value.replaceAll("\\s+",""));
        // Bytes that are no text are a mistake and never a row of question marks.
        try{return charset.newDecoder().decode(java.nio.ByteBuffer.wrap(bytes)).toString();}
        catch(java.nio.charset.CharacterCodingException invalid){throw new IllegalArgumentException(invalid);}
    }
    private static byte[] percent(String value){
        var bytes=new ByteArrayOutputStream();
        for(int i=0;i<value.length();){
            int point=value.codePointAt(i);
            if(point=='%'){
                if(i+3>value.length())throw new IllegalArgumentException();
                bytes.write(HexFormat.fromHexDigits(value,i+1,i+3));i+=3;
            }else{
                bytes.writeBytes((point=='+'?" ":Character.toString(point)).getBytes(StandardCharsets.UTF_8));i+=Character.charCount(point);
            }
        }
        return bytes.toByteArray();
    }
    private static void codec(Card c){
        JTextArea input=area(c.preview?"Orbit":"","Kaynak metin"),output=area(c.preview?encode("Orbit",false,false):"","Sonuç");
        output.setEditable(false);
        Ui.accessible(input,"Kaynak metin");
        Ui.accessible(output,"Sonuç");
        for(var t:new JTextArea[]{input,output})t.setFont(CardStyle.mono(14));
        JButton copy=copyButton(c,"Sonucu kopyala",output::getText,()->{});copy.setEnabled(c.preview);
        c.head("Base64 ve URL",copy);
        listen(input,()->{output.setText("");copy.setEnabled(false);});
        JPanel ops=grid(2,2);
        for(boolean url:new boolean[]{false,true})for(boolean decode:new boolean[]{false,true}){
            String caption=(url?"URL":"Base64")+(decode?" çöz":" kodla");
            ops.add(button(caption,()->{
                try{
                    output.setText(encode(input.getText(),url,decode));output.setForeground(white);output.setCaretPosition(0);
                    copy.setEnabled(!output.getText().isEmpty());if(copy.isEnabled())ResultMotion.of(output).start();
                }catch(IllegalArgumentException e){output.setText(Ui.t("Geçersiz kodlama"));output.setForeground(coral);copy.setEnabled(false);}
            }));
        }
        c.add(grid(3,1,scroll(input),ops,scroll(output)));
    }
    static Instant epochInstant(String value){
        long v=Long.parseLong(value);
        return value.replace("-","").length()>10?Instant.ofEpochMilli(v):Instant.ofEpochSecond(v);
    }
    private static void epoch(Card c){
        JTextField input=input(""+(c.preview?Example.NOW.toEpochSecond():Instant.now(Tools.time).getEpochSecond()),"Unix zamanı");JLabel out=result("",17,white);out.setHorizontalAlignment(SwingConstants.CENTER);
        JLabel unit=text("",13,faint),place=center("",12,faint);
        // The offset belongs to the moment that is shown, in many places it is another one in summer.
        Instant[] moment={Instant.now(Tools.time)};
        var editing=new java.time.format.DateTimeFormatter[]{Ui.input(false)};
        Runnable update=()->{
            try{
                String s=input.getText().strip();if(s.isEmpty())editing[0]=Ui.input(false);
                if(s.matches("-?[0-9]+")){
                    Instant i=moment[0]=epochInstant(s);unit.setText(s.replace("-","").length()>10?"ms":"s");
                    out.setText(Ui.input(true).format(i.atZone(c.preview?Example.NOW.getZone():ZoneId.systemDefault())));
                }else{
                    var at=LocalDateTime.parse(s,editing[0]).atZone(ZoneId.systemDefault());moment[0]=at.toInstant();
                    unit.setText("");out.setText(at.toEpochSecond()+" s");
                }
            }catch(RuntimeException e){unit.setText("");out.setText(Ui.t("Saniye, ms veya ")+editing[0].format(LocalDateTime.of(2027,12,31,18,0)));}
            place.setText(Zones.here(c.preview?Example.NOW.getZone():ZoneId.systemDefault(),moment[0]));
        };
        input.setFont(CardStyle.font(Font.PLAIN,18));input.setHorizontalAlignment(SwingConstants.CENTER);
        Ui.on(c,update);listen(input,update);update.run();c.add(grid(2,1,row(input,unit),out));
        c.head("Unix zamanı",button("Şimdi",()->input.setText(""+Instant.now(Tools.time).getEpochSecond())));
        c.foot(place);
    }
    static String decimal(double value){
        if(!Double.isFinite(value))throw new IllegalArgumentException();
        return Expressions.display(BigDecimal.valueOf(value),Ui.format());
    }
    static double evaluate(String raw){return Expressions.evaluate(raw,tr).doubleValue();}
    private static void calculator(Card c){
        JTextField field=input(c.preview?"128 + 24":"","İşlem");field.setFont(font(22));field.setHorizontalAlignment(SwingConstants.RIGHT);
        // The result is the one number of the card. It stands over the last digit that was written.
        var result=new Rolling(15,faint,true);result.setHorizontalAlignment(SwingConstants.RIGHT);
        Locale[] editing={Ui.format()};
        Runnable preview=()->{
            String raw=field.getText();
            if(raw.isBlank()){editing[0]=Ui.format();result.setFont(font(15));result.setToolTipText(null);result.setText(Ui.t("Hesap makinesi"));result.setForeground(faint);return;}
            try{
                String computed="= "+Expressions.display(Expressions.evaluate(raw,editing[0]),Ui.format());
                int size=CardLook.Role.FIGURE.size;while(size>13&&field.getFontMetrics(font(size)).stringWidth(computed)>CardLook.ROOM-8)size--;
                result.setFont(font(size));result.setText(computed);result.setToolTipText(computed);
                result.setForeground(white);
            }catch(IllegalArgumentException ex){
                result.setToolTipText(null);
                // An expression that only waits for its next number is no mistake. The last result steps back until then.
                if(raw.strip().matches(".*[-+−×÷*/(]")&&result.getText().startsWith("= ")){result.setForeground(faint);return;}
                result.setFont(font(15));result.setText(Ui.t("İşlemi kontrol et"));result.setForeground(coral);
            }
        };
        JButton eq=button("=",()->{
            try{
                BigDecimal value=Expressions.evaluate(field.getText(),editing[0]);
                editing[0]=Ui.format();
                field.setText(Expressions.display(value,editing[0]));
            }catch(IllegalArgumentException e){result.setToolTipText(null);result.setFont(font(15));result.setText(Ui.t("İşlemi kontrol et"));result.setForeground(coral);}
        });
        JPanel top=panel(new BorderLayout(0,6));result.setPreferredSize(new Dimension(CardLook.ROOM,34));result.setBorder(BorderFactory.createEmptyBorder(0,0,0,8));top.add(result,BorderLayout.NORTH);top.add(field);c.top(top);
        field.addActionListener(e->eq.doClick(0));
        Ui.on(c,preview);listen(field,preview);preview.run();
        JPanel keys=grid(5,4);
        for(String key:"C ( ) ÷ 7 8 9 × 4 5 6 − 1 2 3 + % 0 , =".split(" ")){
            if(key.equals("=")){eq.setFont(font(18));eq.setBackground(green);eq.setForeground(CardStyle.ON);keys.add(eq);continue;}
            JButton keyBtn=button(key,()->{
                if(key.equals("C"))field.setText("");
                else field.replaceSelection(key.equals(",")?
                    String.valueOf(java.text.DecimalFormatSymbols.getInstance(editing[0]).getDecimalSeparator()):key);
                field.requestFocusInWindow();
            });
            if(key.equals(",")){
                Runnable decimal=()->keyBtn.setText(String.valueOf(java.text.DecimalFormatSymbols.getInstance(editing[0]).getDecimalSeparator()));
                decimal.run();Ui.on(c,decimal);listen(field,()->SwingUtilities.invokeLater(decimal));
            }
            keyBtn.setFont(font(18));keys.add(keyBtn);
        }
        c.add(keys);
    }
    private static final String[] pairs={"km / mil","cm / inç","kg / lb","°C / °F","L / gal (ABD)","km/sa / m/sn","m² / ft²","GiB / MiB"};
    private static final String[] families={"Uzunluk","Uzunluk","Ağırlık","Sıcaklık","Hacim","Hız","Alan","Veri"};
    private static final double[] factors={1/1.609344,1/2.54,1/.45359237,1.8,1/3.785411784,1/3.6,1/.09290304,1024};
    static double convert(double v,int unit,boolean reverse){
        double offset=unit==3?32:0;return reverse?(v-offset)/factors[unit]:v*factors[unit]+offset;
    }
    /** Two arrows that turn half around when the direction changes. */
    private record Turn(JComponent owner) implements Icon {
        public int getIconWidth(){return 22;}
        public int getIconHeight(){return 22;}
        public void paintIcon(Component c,Graphics original,int x,int y){
            var g=(Graphics2D)original.create();g.translate(x+11,y+11);g.rotate(Math.PI*ResultMotion.of(owner).fraction());
            g.translate(-11,-11);new Glyph("Değiştir",22).paintIcon(c,g,0,0);g.dispose();
        }
    }
    private static void units(Card c){
        Locale[] editing={Ui.format()};
        int[] unit={c.preview?3:Math.floorMod(c.number("unit",0),pairs.length)};boolean[] reverse={false};
        JLabel out=result("",17,green),source=text("",13,faint);JTextField in=input(c.preview?"100":"1","Sayı");
        Runnable update=()->{
            if(in.getText().isBlank())editing[0]=Ui.format();
            String[] names=Ui.t(pairs[unit[0]]).split(" / ");source.setText(names[reverse[0]?1:0]);
            try{
                double converted=convert(Expressions.number(in.getText(),editing[0]).doubleValue(),unit[0],reverse[0]);
                String suffix=" "+names[reverse[0]?0:1];
                String full=decimal(converted)+suffix,shown=full;
                out.setToolTipText(full);out.getAccessibleContext().setAccessibleName(full);
                int size=18;
                while(size>13&&out.getFontMetrics(font(size)).stringWidth(shown)>110)size--;
                for(int digits=10;digits>=3&&out.getFontMetrics(font(size)).stringWidth(shown)>110;digits--){
                    var value=BigDecimal.valueOf(converted).round(new MathContext(digits));
                    shown="≈ "+Expressions.display(value,Ui.format())+suffix;
                }
                out.setFont(font(size));out.setText(shown);
            }catch(IllegalArgumentException ex){out.setText(Ui.t("Sayı gir"));out.setToolTipText(null);out.getAccessibleContext().setAccessibleName(Ui.t("Sayı gir"));}
        };
        c.head("Birim çevirici",button("Birim seç",()->{
            CardSheet.choose(c,"Birim seç",IntStream.range(0,pairs.length).mapToObj(i->new CardSheet.Choice(Ui.t(pairs[i]),Ui.t(families[i]))).toList(),unit[0],picked->{
                unit[0]=picked;reverse[0]=false;c.put("unit",""+picked);update.run();
            });
        }));
        in.setHorizontalAlignment(SwingConstants.RIGHT);in.setFont(font(18));
        var swap=button("",()->{});swap.setIcon(new Turn(swap));swap.setIconTextGap(0);
        swap.addActionListener(e->{reverse[0]=!reverse[0];update.run();ResultMotion.of(swap).start();});
        Ui.tip(swap,"Yönü değiştir");
        swap.setPreferredSize(new Dimension(42,36));
        var pair=panel(new BorderLayout(7,0));pair.add(swap,BorderLayout.CENTER);
        var from=row(in,source);from.setPreferredSize(new Dimension(108,42));pair.add(from,BorderLayout.WEST);
        out.setHorizontalAlignment(SwingConstants.CENTER);out.setPreferredSize(new Dimension(112,42));
        pair.add(out,BorderLayout.EAST);var line=panel(new GridBagLayout());line.add(pair);c.add(line);
        Ui.on(c,update);listen(in,update);update.run();
    }
}
