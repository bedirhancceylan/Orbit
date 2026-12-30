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
import javax.imageio.*;
import javax.imageio.stream.ImageInputStream;
import javax.swing.*;
import static orbit.Tools.*;

final class ToolWork {
    static void build(Card c){
        switch(c.kind){
            case "files"->new FileShelf(c);
            case "tasks"->new TaskList(c,System::currentTimeMillis);
            case "reading","apps"->list(c);
            case "budget"->new Spending(c,YearMonth::now);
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
        JLabel status=result("",13,blue);c.add(scroll(input));
        var copy=button("Kopyala",()->{if(copy(c,input.getText()))ResultMotion.of(input).start();});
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
        if(c.kind.equals("words"))c.foot(status);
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
        if(slash<0||metrics.stringWidth(value)<=width)return CardStyle.fit(metrics,value,width);
        String host=value.substring(0,slash);
        String end=value.substring(tail);
        String prefix=host+(tail==slash?"":"/…");
        if(metrics.stringWidth(prefix+end)<=width)return prefix+end;
        if(metrics.stringWidth(prefix)>width-40)return CardStyle.fit(metrics,host,width);
        return prefix+CardStyle.fit(metrics,end,width-metrics.stringWidth(prefix));
    }
    static URI safeURL(String input){
        URI uri=URI.create(input.strip());
        if(!"https".equalsIgnoreCase(uri.getScheme())||uri.getHost()==null||uri.getUserInfo()!=null)throw new IllegalArgumentException();
        return uri;
    }
    private static JComponent confirmText(String path){
        JTextArea field=new JTextArea(path,3,32);field.setEditable(false);field.setLineWrap(true);return new JScrollPane(field);
    }
    private static File pick(Card c,boolean folders){
        if(c.preview)return null;
        JFileChooser chooser=new JFileChooser();
        if(folders)chooser.setFileSelectionMode(JFileChooser.FILES_AND_DIRECTORIES);
        return chooser.showOpenDialog(c)==JFileChooser.APPROVE_OPTION?chooser.getSelectedFile():null;
    }
    private static void list(Card c){
        boolean reading=c.kind.equals("reading");
        JLabel title=text("",15,white),status=text("",13,blue);JPanel body=panel(null);body.setLayout(new BoxLayout(body,BoxLayout.Y_AXIS));
        c.add(scroll(body));c.foot(status);
        JTextField draft=input("","https://");
        Ui.accessible(draft,"Bağlantı");
        class Entries{
            String prefix(){return "item.";}
            int count(){return Math.max(0,Math.min(500,c.number(prefix()+"size",0)));}
            void remove(int i){
                String k=prefix();int n=count();if(i>=n||c.preview||c.closed())return;
                for(int j=i;j<n-1;j++)c.data.setProperty(k+j,c.get(k+(j+1),""));
                c.data.remove(k+(n-1));c.put(k+"size",""+(n-1));refresh();
            }
            void add(){
                if(c.preview||c.closed())return;
                if(count()>=500){c.error(Ui.t("Listede en fazla 500 kayıt olabilir."));return;}
                String value;
                if(reading){
                    value=draft.getText();
                    if(value.isBlank()||value.length()>2048){
                        draft.requestFocusInWindow();
                        status.setText(value.isBlank()?(Ui.t("HTTPS bağlantısı yapıştır.")):Ui.t("Metin çok uzun."));return;
                    }
                    if(value==null||value.isBlank())return;
                    value=value.strip();
                    try{
                        value=safeURL(value).toASCIIString();
                    }catch(IllegalArgumentException ex){
                        status.setText(Ui.t("Geçerli bir HTTPS bağlantısı gir."));draft.requestFocusInWindow();
                        return;
                    }
                }else{
                    File f=pick(c,false);if(f==null)return;
                    if(!f.getName().toLowerCase(Locale.ROOT).endsWith(".exe")){c.error(Ui.t("Bir Windows uygulaması (.exe) seç."));return;}
                    value=f.getAbsolutePath();
                }
                int i=count();c.data.setProperty(prefix()+i,value);c.put(prefix()+"size",""+(i+1));
                draft.setText("");refresh();
                if(reading){
                    draft.requestFocusInWindow();
                    c.onWrite(ok->{
                        if(!ok){status.setText(Ui.t("Kaydedilemedi"));return;}
                        if(2*i<body.getComponentCount()&&body.getComponent(2*i) instanceof JPanel line
                                &&line.getComponent(0) instanceof JButton item)ResultMotion.of(item).start();
                    });
                }
            }
            void open(int index,String item){
                if(c.preview||c.closed())return;
                if(!reading&&JOptionPane.showConfirmDialog(c,confirmText(item),Ui.t("Bu konum açılsın mı?"),JOptionPane.YES_NO_OPTION)!=JOptionPane.YES_OPTION)return;
                c.async(()->{if(reading)Desktop.getDesktop().browse(safeURL(item));else Desktop.getDesktop().open(new File(item));return true;},
                        x->{},()->c.error(Ui.t("Açılamadı. Bağlantı veya dosya konumunu kontrol et.")));
            }
            void refresh(){
                body.removeAll();title.setText(Tools.name(c.kind));
                int n=count();String k=prefix();
                for(int i=0;i<n;i++){
                    int index=i;String item=c.get(k+i,"");if(item.isEmpty())continue;
                    String display=item;
                    try{
                        if(reading)display=safeURL(item).getHost()+safeURL(item).getPath();
                        else display=new File(item).getName();
                    }catch(IllegalArgumentException ex){display=Ui.t("Kayıt okunamadı");}
                    JButton open=button("",()->{if(k.equals(prefix()))open(index,item);else refresh();});
                    open.putClientProperty("html.disable",true);open.putClientProperty("orbit.reading",reading);open.setHorizontalAlignment(SwingConstants.LEFT);
                    open.setIcon(new Glyph(reading?"Bağlantı":"Uygulamalar",17));open.setIconTextGap(7);
                    var metrics=open.getFontMetrics(open.getFont());
                    if(reading)open.setText(linkText(metrics,display,224));
                    else{
                        String name=FileShelf.fitName(metrics,display,224);
                        File parent=new File(item).getParentFile();
                        if(parent!=null&&!parent.getName().isBlank()){
                            String suffix="   ·   "+parent.getName();
                            if(metrics.stringWidth(name+suffix)<=224)name+=suffix;
                        }
                        open.setText(name);
                    }
                    open.getAccessibleContext().setAccessibleName(display);
                    open.setToolTipText(" "+item.strip());open.getAccessibleContext().setAccessibleDescription(item);
                    JComponent label=open;
                    label.setPreferredSize(new Dimension(214,38));label.setMinimumSize(new Dimension(0,30));
                    JButton remove=button("×",()->{if(k.equals(prefix()))remove(index);else refresh();});remove.setForeground(coral);
                    remove.setToolTipText(Ui.t("Listeden kaldır"));remove.getAccessibleContext().setAccessibleName(Ui.t("Listeden kaldır"));JPanel line=row(label,remove);line.setMaximumSize(new Dimension(Integer.MAX_VALUE,39));
                    line.setAlignmentX(0);body.add(line);body.add(Box.createVerticalStrut(6));
                }
                if(n==0){
                    body.add(Box.createVerticalStrut(50));
                    JLabel hint=text(reading?Ui.t("Okumak istediğin bağlantıları ekle"):
                        Ui.t("Sık kullandığın uygulamaları seç"),15,faint);
                    hint.setAlignmentX(0);body.add(hint);
                }
                status.setText(n+Ui.t(" kayıt"));
                body.revalidate();body.repaint();
            }
        }
        Entries entries=new Entries();
        if(c.preview){
            String[] examples=switch(c.kind){
                case "apps"->new String[]{"notepad.exe","calc.exe","mspaint.exe"};
                case "reading"->new String[]{"https://example.org/tasarim","https://example.com/makale","https://example.org/mimari"};
                default->new String[]{"120 Ulaşım","85 Kahve","240 Kitap"};
            };
            for(int i=0;i<examples.length;i++)c.data.setProperty(entries.prefix()+i,examples[i]);
            c.data.setProperty(entries.prefix()+"size",""+examples.length);
        }
        if(reading){
            var head=panel(new BorderLayout(0,9));
            head.add(title,BorderLayout.NORTH);
            draft.addActionListener(e->entries.add());Ui.tip(draft,"HTTPS bağlantısı yapıştır");
            head.add(row(draft,button("+ Ekle",entries::add)));
            c.top(head);
        }else c.top(row(title,button("+ Ekle",entries::add)));
        Ui.on(c,entries::refresh);entries.refresh();
    }
    record Difference(int offset,int line,int character){}
    static Difference firstDifference(String x,String y){
        int offset=0,line=1,character=1;
        while(offset<Math.min(x.length(),y.length())){
            int point=x.codePointAt(offset);
            if(point!=y.codePointAt(offset))break;
            if(point=='\n')line++;
            offset+=Character.charCount(point);character++;
        }
        return x.length()==offset&&y.length()==offset?null:new Difference(offset,line,character);
    }
    private static void mark(JTextArea field,String value,Difference diff){
        var highlights=field.getHighlighter();highlights.removeAllHighlights();
        if(diff==null||diff.offset>=value.length())return;
        try{
            int end=diff.offset+Character.charCount(value.codePointAt(diff.offset));
            highlights.addHighlight(diff.offset,end,new javax.swing.text.DefaultHighlighter.DefaultHighlightPainter(new Color(0x93465b)));
        }catch(javax.swing.text.BadLocationException invalid){throw new IllegalStateException(invalid);}
    }
    private static void compare(Card c){
        JTextArea a=area(c.preview?"func next() { return 24 }":"","İlk metin"),b=area(c.preview?"func next() { return 54 }":"","İkinci metin");
        Ui.accessible(a,"İlk metin");Ui.accessible(b,"İkinci metin");
        for(var t:new JTextArea[]{a,b})t.setFont(new Font(Font.MONOSPACED,Font.PLAIN,14));
        JLabel diff=result("İki metni yapıştır",13,faint);
        c.head("Metin karşılaştır",null);c.add(grid(2,1,scroll(a),scroll(b)));c.foot(diff);
        Runnable update=()->{
            String x=a.getText(),y=b.getText();
            Difference d=firstDifference(x,y);mark(a,x,d);mark(b,y,d);
            diff.setForeground(d==null?green:coral);
            diff.setText(d==null?(x.isEmpty()?Ui.t("İki metni yapıştır"):Ui.t("Metinler aynı")):
                Ui.t("İlk fark   ·   Satır ")+d.line+Ui.t("   ·   Karakter ")+d.character);
        };
        Ui.on(c,update);listen(a,update);listen(b,update);if(c.preview)update.run();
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
            if(c.preview)return;Color color=JColorChooser.showDialog(c,Ui.t("Renk seç"),swatch.getBackground());
            if(color!=null&&!color.equals(swatch.getBackground())){prior[0]=swatch.getBackground();c.put("rgb",""+color.getRGB());update.run();tint.start();}
        }),button("HEX kopyala",()->copy(c,val.getText()))));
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
                params.setSourceSubsampling(step,step,0,0);return r.read(0,params);
            }finally{r.dispose();}
        }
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
        var choose=button("Seç",()->{if(!c.busy()){File f=pick(c,false);if(f!=null)load.accept(f);}});
        CardStyle.accent(choose,blue);c.top(row(msg,row(mode,choose)));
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
    static final String SAMPLE_HASH="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
    private static void checksum(Card c){
        JTextArea out=area(c.preview?SAMPLE_HASH:"","SHA-256");
        out.setEditable(false);out.setWrapStyleWord(false);out.setFont(new Font(Font.MONOSPACED,Font.PLAIN,14));
        out.getAccessibleContext().setAccessibleName("SHA-256");
        JButton copy=button("Kopyala",()->copy(c,out.getText()));copy.setEnabled(c.preview);
        var heading=text("SHA-256 özeti",16,white);
        c.add(scroll(out));c.top(row(heading,copy));
        JButton select=button("Dosya seç",()->{});CardStyle.accent(select,blue);
        select.addActionListener(e->{
            if(c.busy()||c.closed())return;
            File f=pick(c,false);if(f==null)return;
            copy.setEnabled(false);select.setEnabled(false);out.setText(Ui.t("Hesaplanıyor…"));
            heading.setText(FileShelf.fitName(heading.getFontMetrics(heading.getFont()),f.getName(),211));
            heading.getAccessibleContext().setAccessibleName(f.getName());heading.setToolTipText(" "+f.getName());
            c.async(()->{
                try(InputStream input=Files.newInputStream(f.toPath())){return digest(input);}
            },result->{out.setText(result);out.setCaretPosition(0);ResultMotion.of(out).start();select.setEnabled(true);copy.setEnabled(true);},
            ()->{out.setText(Ui.t("Dosya okunamadı."));select.setEnabled(true);});
        });
        c.foot(select);
    }
    static String encode(String value,boolean url,boolean decode){
        var charset=StandardCharsets.UTF_8;
        if(url)return decode?URLDecoder.decode(value,charset):URLEncoder.encode(value,charset);
        return decode?new String(Base64.getDecoder().decode(value.strip()),charset):Base64.getEncoder().encodeToString(value.getBytes(charset));
    }
    private static void codec(Card c){
        JTextArea input=area(c.preview?"Orbit":"","Kaynak metin"),output=area(c.preview?encode("Orbit",false,false):"","Sonuç");
        output.setEditable(false);
        Ui.accessible(input,"Kaynak metin");
        Ui.accessible(output,"Sonuç");
        for(var t:new JTextArea[]{input,output})t.setFont(new Font(Font.MONOSPACED,Font.PLAIN,14));
        JButton copy=button("Sonucu kopyala",()->copy(c,output.getText()));copy.setEnabled(c.preview);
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
        JTextField input=input(""+(c.preview?Example.NOW.toEpochSecond():Instant.now().getEpochSecond()),"Unix zamanı");JLabel out=result("",17,blue);out.setHorizontalAlignment(SwingConstants.CENTER);
        JLabel unit=text("",13,faint);
        var editing=new java.time.format.DateTimeFormatter[]{Ui.input(false)};
        Runnable update=()->{
            try{
                String s=input.getText().strip();if(s.isEmpty())editing[0]=Ui.input(false);
                if(s.matches("-?[0-9]+")){
                    Instant i=epochInstant(s);unit.setText(s.replace("-","").length()>10?"ms":"s");
                    out.setText(Ui.input(true).format(i.atZone(c.preview?Example.NOW.getZone():ZoneId.systemDefault())));
                }else{unit.setText("");out.setText(LocalDateTime.parse(s,editing[0]).atZone(ZoneId.systemDefault()).toEpochSecond()+" s");}
            }catch(RuntimeException e){unit.setText("");out.setText(Ui.t("Saniye, ms veya ")+editing[0].format(LocalDateTime.of(2027,12,31,18,0)));}
        };
        input.setFont(CardStyle.font(Font.PLAIN,18));input.setHorizontalAlignment(SwingConstants.CENTER);
        Ui.on(c,update);listen(input,update);update.run();c.add(grid(2,1,row(input,unit),out));
        c.head("Unix zamanı",button("Şimdi",()->input.setText(""+Instant.now().getEpochSecond())));
        c.foot(center((c.preview?Example.NOW.getZone():ZoneId.systemDefault()).getId(),12,faint));
    }
    static String decimal(double value){
        if(!Double.isFinite(value))throw new IllegalArgumentException();
        return Expressions.display(BigDecimal.valueOf(value),Ui.format());
    }
    static double evaluate(String raw){return Expressions.evaluate(raw,tr).doubleValue();}
    private static void calculator(Card c){
        JTextField field=input(c.preview?"128 + 24":"","İşlem");field.setFont(font(22));field.setHorizontalAlignment(SwingConstants.RIGHT);
        JLabel result=result("Hesap makinesi",18,faint);
        Locale[] editing={Ui.format()};
        Runnable preview=()->{
            String raw=field.getText();
            if(raw.isBlank()){editing[0]=Ui.format();result.setFont(font(18));result.setToolTipText(null);result.setText(Ui.t("Hesap makinesi"));result.setForeground(faint);return;}
            try{
                String computed="= "+Expressions.display(Expressions.evaluate(raw,editing[0]),Ui.format());
                int size=25;while(size>13&&field.getFontMetrics(font(size)).stringWidth(computed)>310)size--;
                result.setFont(font(size));result.setText(computed);result.setToolTipText(computed);
                result.setForeground(green);
            }catch(IllegalArgumentException ex){result.setToolTipText(null);result.setText(Ui.t("İşlemi kontrol et"));result.setForeground(coral);}
        };
        JButton eq=button("=",()->{
            try{
                BigDecimal value=Expressions.evaluate(field.getText(),editing[0]);
                editing[0]=Ui.format();
                field.setText(Expressions.display(value,editing[0]));ResultMotion.of(result).start();
            }catch(IllegalArgumentException e){result.setToolTipText(null);result.setText(Ui.t("İşlemi kontrol et"));result.setForeground(coral);}
        });
        JPanel top=panel(new BorderLayout(0,6));result.setPreferredSize(new Dimension(310,31));top.add(result,BorderLayout.NORTH);top.add(field);c.top(top);
        field.addActionListener(e->eq.doClick(0));
        Ui.on(c,preview);listen(field,preview);preview.run();
        JPanel keys=grid(5,4);
        for(String key:"C ( ) ÷ 7 8 9 × 4 5 6 − 1 2 3 + % 0 , =".split(" ")){
            if(key.equals("=")){eq.setBackground(green);eq.setForeground(CardStyle.ON);keys.add(eq);continue;}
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
    private static final double[] factors={1/1.609344,1/2.54,1/.45359237,1.8,1/3.785411784,1/3.6,1/.09290304,1024};
    static double convert(double v,int unit,boolean reverse){
        double offset=unit==3?32:0;return reverse?(v-offset)/factors[unit]:v*factors[unit]+offset;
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
                while(size>13&&out.getFontMetrics(font(size)).stringWidth(shown)>128)size--;
                for(int digits=10;digits>=3&&out.getFontMetrics(font(size)).stringWidth(shown)>128;digits--){
                    var value=BigDecimal.valueOf(converted).round(new MathContext(digits));
                    shown="≈ "+Expressions.display(value,Ui.format())+suffix;
                }
                out.setFont(font(size));out.setText(shown);
            }catch(IllegalArgumentException ex){out.setText(Ui.t("Sayı gir"));out.setToolTipText(null);out.getAccessibleContext().setAccessibleName(Ui.t("Sayı gir"));}
        };
        c.head("Birim çevirici",button("Birim seç",()->{
            if(c.preview)return;
            String[] names=Arrays.stream(pairs).map(Ui::t).toArray(String[]::new);
            String option=(String)JOptionPane.showInputDialog(c,Ui.t("Birimler"),Ui.t("Dönüşüm"),JOptionPane.PLAIN_MESSAGE,null,names,names[unit[0]]);
            if(option!=null){unit[0]=Arrays.asList(names).indexOf(option);c.put("unit",""+unit[0]);update.run();}
        }));
        in.setHorizontalAlignment(SwingConstants.RIGHT);in.setFont(font(18));
        var swap=button("⇄",()->{reverse[0]=!reverse[0];update.run();});
        swap.setFont(font(20));Ui.accessible(swap,"Yönü değiştir");
        swap.setPreferredSize(new Dimension(42,36));
        var pair=panel(new BorderLayout(7,0));pair.add(swap,BorderLayout.CENTER);
        var from=row(in,source);from.setPreferredSize(new Dimension(126,42));pair.add(from,BorderLayout.WEST);
        out.setHorizontalAlignment(SwingConstants.CENTER);out.setPreferredSize(new Dimension(130,42));
        pair.add(out,BorderLayout.EAST);var line=panel(new GridBagLayout());line.add(pair);c.add(line);
        Ui.on(c,update);listen(in,update);update.run();
    }
}
