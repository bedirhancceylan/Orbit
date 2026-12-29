package orbit;

import java.awt.*;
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
            case "tasks","reading","apps","files","budget"->list(c);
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
    private static void copy(Card c,String value){
        if(!c.preview)try{Toolkit.getDefaultToolkit().getSystemClipboard().setContents(new StringSelection(value),null);}
        catch(RuntimeException ex){c.error("Pano şu anda kullanılamıyor.");}
    }
    private static void note(Card c){
        JTextArea input=area(c.preview?"Bugün için kısa notlar\n\nProje taslağını tamamla.":c.get("text",""));
        JLabel status=text("",12,blue);c.add(scroll(input));c.head(Tools.name(c.kind),button("Kopyala",()->copy(c,input.getText())));
        Runnable update=()->{
            String s=input.getText();if(!s.equals(c.get("text","")))c.put("text",s);
            if(c.kind.equals("words"))status.setText((s.isBlank()?0:s.strip().split("\\s+").length)+" sözcük  ·  "+s.codePointCount(0,s.length())+" karakter  ·  "+input.getLineCount()+" satır");
        };
        if(c.kind.equals("words"))c.foot(status);
        listen(input,update);if(c.kind.equals("words"))update.run();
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
        boolean task=c.kind.equals("tasks"),budget=c.kind.equals("budget"),reading=c.kind.equals("reading"),apps=c.kind.equals("apps");
        JLabel title=text("",15,white),status=text("",13,blue);JPanel body=panel(null);body.setLayout(new BoxLayout(body,BoxLayout.Y_AXIS));
        c.add(scroll(body));c.foot(status);
        class Entries{
            String prefix(){return budget?"m."+YearMonth.now()+".":"item.";}
            int count(){return Math.max(0,Math.min(500,c.number(prefix()+"size",0)));}
            void remove(int i){
                String k=prefix();int n=count();if(i>=n||c.preview)return;
                for(int j=i;j<n-1;j++)c.data.setProperty(k+j,c.get(k+(j+1),""));
                c.data.remove(k+(n-1));c.put(k+"size",""+(n-1));refresh();
            }
            void add(){
                if(c.preview)return;
                if(count()>=500){c.error("Listede en fazla 500 kayıt olabilir.");return;}
                String value;
                if(task||reading||budget){
                    value=c.ask(task?"Görev":reading?"HTTPS bağlantısı":"Harcama (₺)",reading?"https://":"");
                    if(value==null||value.isBlank())return;
                    value=value.strip();
                    try{
                        if(task)value="0"+value;
                        else if(reading)value=safeURL(value).toASCIIString();
                        else{
                            BigDecimal sum=new BigDecimal(value.replace(',','.'));
                            if(sum.signum()<=0||sum.compareTo(new BigDecimal("100000000"))>0||sum.scale()>2)throw new IllegalArgumentException();
                            String label=c.ask("Açıklama","");if(label==null)return;
                            value=sum.toPlainString()+" "+label.strip();
                        }
                    }catch(IllegalArgumentException ex){c.error(reading?"Geçerli bir HTTPS bağlantısı gir.":"Pozitif bir tutar gir.");return;}
                }else{
                    File f=pick(c,!apps);if(f==null)return;
                    if(apps&&!f.getName().toLowerCase(Locale.ROOT).endsWith(".exe")){c.error("Bir Windows uygulaması (.exe) seç.");return;}
                    value=f.getAbsolutePath();
                }
                int i=count();c.data.setProperty(prefix()+i,value);c.put(prefix()+"size",""+(i+1));refresh();
            }
            void open(int index,String item){
                if(c.preview)return;
                if(task){c.put(prefix()+index,(item.startsWith("1")?"0":"1")+item.substring(1));refresh();return;}
                if(budget)return;
                if(!reading&&JOptionPane.showConfirmDialog(c,confirmText(item),"Bu konum açılsın mı?",JOptionPane.YES_NO_OPTION)!=JOptionPane.YES_OPTION)return;
                c.async(()->{if(reading)Desktop.getDesktop().browse(safeURL(item));else Desktop.getDesktop().open(new File(item));return true;},
                        x->{},()->c.error("Açılamadı. Bağlantı veya dosya konumunu kontrol et."));
            }
            void refresh(){
                body.removeAll();title.setText(Tools.name(c.kind));int completed=0;BigDecimal total=BigDecimal.ZERO;
                int n=count();String k=prefix();
                for(int i=0;i<n;i++){
                    int index=i;String item=c.get(k+i,"");if(item.isEmpty())continue;
                    String display=item;
                    boolean done=task&&item.startsWith("1");if(done)completed++;
                    try{
                        if(task)display=(done?"✓   ":"○   ")+item.substring(1);
                        else if(reading)display=safeURL(item).getHost()+safeURL(item).getPath();
                        else if(budget){String[] fields=item.split(" ",2);BigDecimal price=new BigDecimal(fields[0]);
                            total=total.add(price);display=price.toPlainString()+" ₺     "+(fields.length==2?fields[1]:"");}
                        else display=new File(item).getName();
                    }catch(IllegalArgumentException ex){display="Kayıt okunamadı";}
                    JButton open=button("",()->{if(k.equals(prefix()))open(index,item);else refresh();});
                    open.putClientProperty("html.disable",true);open.setText(display);open.setHorizontalAlignment(SwingConstants.LEFT);
                    if(task && Ink.active(c)){
                        open.setIcon(Ink.notebook(i));
                        open.setBackground(Ink.black);
                    }
                    if(done)open.setForeground(green);
                    JComponent label=budget?text(display,14,white):open;
                    JButton remove=button("×",()->{if(k.equals(prefix()))remove(index);else refresh();});remove.setForeground(coral);
                    remove.setToolTipText("Listeden kaldır");JPanel line=row(label,remove);line.setMaximumSize(new Dimension(Integer.MAX_VALUE,36));
                    line.setAlignmentX(0);body.add(line);body.add(Box.createVerticalStrut(6));
                }
                if(n==0){
                    body.add(Box.createVerticalStrut(72));
                    JLabel hint=text(task?"İlk görevini ekle":budget?"Bu aya bir harcama ekle":reading?"Okumak istediğin bağlantıları ekle":
                        apps?"Sık kullandığın uygulamaları seç":"Dosya veya klasör seç",15,faint);
                    hint.setAlignmentX(0);body.add(hint);
                }
                status.setText(task?completed+" / "+n+" tamamlandı":budget?YearMonth.now()+"   ·   "+total.toPlainString()+" ₺ harcama":
                    "Kayıt sayısı  "+n+"   ·   × yalnızca listeden kaldırır");
                body.revalidate();body.repaint();
            }
        }
        Entries entries=new Entries();
        if(c.preview){
            String[] examples=switch(c.kind){
                case "tasks"->new String[]{"1Ders programını güncelle","0Haftalık özeti hazırla","0Proje toplantısı","0Kitapları iade et"};
                case "apps"->new String[]{"notepad.exe","calc.exe","mspaint.exe"};
                case "files"->new String[]{"Ders notları.pdf","Proje sunumu.pptx","Tasarım.png","Arşiv"};
                case "reading"->new String[]{"https://openjdk.org/","https://open-meteo.com/en/docs","https://www.sabanciuniv.edu/"};
                default->new String[]{"120 Ulaşım","85 Kahve","240 Kitap"};
            };
            for(int i=0;i<examples.length;i++)c.data.setProperty(entries.prefix()+i,examples[i]);
            c.data.setProperty(entries.prefix()+"size",""+examples.length);
        }
        c.top(row(title,button("+ Ekle",entries::add)));entries.refresh();
        if(task)c.addPropertyChangeListener(Ink.flag,e->entries.refresh());
        if(budget){
            YearMonth[] month={YearMonth.now()};
            c.tick(30000,()->{if(!YearMonth.now().equals(month[0])){month[0]=YearMonth.now();entries.refresh();}});
        }
    }
    private static void compare(Card c){
        JTextArea a=area(c.preview?"func next() { return 24 }":""),b=area(c.preview?"func next() { return 25 }":"");JLabel diff=text("İki metni yapıştır",13,faint);
        c.head("Metin karşılaştır",null);c.add(grid(2,1,scroll(a),scroll(b)));c.foot(diff);
        Runnable update=()->{
            String x=a.getText(),y=b.getText();int i=0,line=1;
            while(i<Math.min(x.length(),y.length())&&x.charAt(i)==y.charAt(i)){if(x.charAt(i)=='\n')line++;i++;}
            boolean equal=x.equals(y);diff.setForeground(equal?green:coral);
            diff.setText(equal?"Metinler aynı":"İlk fark   ·   Satır "+line+"   ·   Karakter "+(i+1));
        };
        listen(a,update);listen(b,update);if(c.preview)update.run();
    }
    private static void color(Card c){
        JLabel val=center("",21,white),rgb=center("",14,faint);JPanel swatch=new JPanel();swatch.setPreferredSize(new Dimension(102,100));
        Runnable update=()->{
            Color color=new Color(c.number("rgb",0x699fff));
            val.setText(String.format("#%06X",color.getRGB()&0xffffff));swatch.setBackground(color);
            rgb.setText("RGB  "+color.getRed()+"   "+color.getGreen()+"   "+color.getBlue());
        };
        c.add(swatch,BorderLayout.WEST);c.add(grid(2,1,val,rgb));update.run();
        c.foot(grid(1,2,button("Renk seç",()->{
            if(c.preview)return;Color color=JColorChooser.showDialog(c,"Renk seç",swatch.getBackground());
            if(color!=null){c.put("rgb",""+color.getRGB());update.run();}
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
                ImageReadParam params=r.getDefaultReadParam();int step=Math.max(1,Math.max(w,h)/800);
                params.setSourceSubsampling(step,step,0,0);return r.read(0,params);
            }finally{r.dispose();}
        }
    }
    private static void photo(Card c){
        Image[] img={null};JLabel msg=text("Fotoğraf",15,white);
        c.add(art((g,w,h)->{
            Image image=img[0];
            if(image==null){
                g.setPaint(new GradientPaint(0,0,new Color(71,78,151),0,h,new Color(255,151,130)));
                g.fillRoundRect(0,0,w,h,22,22);g.setColor(new Color(255,227,170));g.fillOval(w/2-35,h/3,70,70);
                g.setColor(new Color(32,37,75));g.fillPolygon(new int[]{0,w/4,w/2,w-44,w,w,0},new int[]{h-64,h/2,h-34,h/2-40,h-60,h,h},7);
                label(g,"Fotoğraf seç",w/2,h-23,13,white);return;
            }
            int a=image.getWidth(null),b=image.getHeight(null);double scale=Math.min((double)w/a,(double)h/b);
            g.setRenderingHint(RenderingHints.KEY_INTERPOLATION,RenderingHints.VALUE_INTERPOLATION_BILINEAR);
            int x=(int)(scale*a),y=(int)(scale*b);g.drawImage(image,(w-x)/2,(h-y)/2,x,y,null);
        }));
        java.util.function.Consumer<File> load=f->{
            msg.setText("Yükleniyor…");c.async(()->readPhoto(f),image->{img[0]=image;c.put("path",f.getAbsolutePath());msg.setText("Fotoğraf");c.repaint();},
                    ()->msg.setText("Fotoğraf okunamadı"));
        };
        c.top(row(msg,button("Seç",()->{File f=pick(c,false);if(f!=null)load.accept(f);})));
        if(!c.preview&&!c.get("path","").isBlank())load.accept(new File(c.get("path","")));
    }
    private static void checksum(Card c){
        JTextArea out=area("SHA-256 · Dosya seç");out.setEditable(false);out.setFont(new Font("Monospaced",Font.PLAIN,13));
        c.add(scroll(out));c.head("Dosya özeti",button("Kopyala",()->copy(c,out.getText())));
        c.foot(button("Dosya seç",()->{
            File f=pick(c,false);if(f==null)return;out.setText("Hesaplanıyor…");
            c.async(()->{
                MessageDigest digest=MessageDigest.getInstance("SHA-256");
                try(InputStream input=Files.newInputStream(f.toPath())){
                    byte[] block=new byte[65536];int n;
                    while((n=input.read(block))>=0){if(Thread.currentThread().isInterrupted())throw new IOException();digest.update(block,0,n);}
                }
                return HexFormat.of().formatHex(digest.digest());
            },out::setText,()->out.setText("Dosya okunamadı."));
        }));
    }
    static String encode(String value,boolean url,boolean decode){
        var charset=StandardCharsets.UTF_8;
        if(url)return decode?URLDecoder.decode(value,charset):URLEncoder.encode(value,charset);
        return decode?new String(Base64.getDecoder().decode(value.strip()),charset):Base64.getEncoder().encodeToString(value.getBytes(charset));
    }
    private static void codec(Card c){
        JTextArea input=area(c.preview?"Orbit":""),output=area(c.preview?encode("Orbit",false,false):"");output.setEditable(false);c.add(grid(2,1,scroll(input),scroll(output)));
        c.head("Base64 ve URL",button("Sonucu kopyala",()->copy(c,output.getText())));
        JPanel ops=grid(2,2);
        for(boolean url:new boolean[]{false,true})for(boolean decode:new boolean[]{false,true}){
            ops.add(button((url?"URL":"Base64")+(decode?" çöz":" kodla"),()->{
                try{output.setText(encode(input.getText(),url,decode));}catch(IllegalArgumentException e){output.setText("Geçersiz kodlama");}
            }));
        }
        c.foot(ops);
    }
    private static void epoch(Card c){
        JTextField input=edit(new JTextField(""+Instant.now().getEpochSecond()));JLabel out=center("",16,blue);
        Runnable update=()->{
            try{
                String s=input.getText().strip();
                if(s.matches("-?[0-9]+")){
                    long v=Long.parseLong(s);Instant i=s.replace("-","").length()>10?Instant.ofEpochMilli(v):Instant.ofEpochSecond(v);
                    out.setText(DateTimeFormatterHolder.format.format(i.atZone(ZoneId.systemDefault())));
                }else out.setText(""+LocalDateTime.parse(s,ToolTime.date).atZone(ZoneId.systemDefault()).toEpochSecond());
            }catch(RuntimeException e){out.setText("Saniye, ms veya gg.aa.yyyy ss:dd");}
        };
        listen(input,update);update.run();c.add(grid(2,1,input,out));
        c.head("Unix zamanı",button("Şimdi",()->input.setText(""+Instant.now().getEpochSecond())));
        c.foot(text("Yerel saat · Yön otomatik seçilir",12,faint));
    }
    private static final class DateTimeFormatterHolder{
        static final java.time.format.DateTimeFormatter format=java.time.format.DateTimeFormatter.ofPattern("dd.MM.uuuu HH:mm:ss",tr);
    }
    static String decimal(double value){
        if(!Double.isFinite(value))throw new IllegalArgumentException();
        BigDecimal n=BigDecimal.valueOf(value).round(new MathContext(12)).stripTrailingZeros();
        return (Math.abs(n.scale())>14?n.toString():n.toPlainString()).replace('.',',');
    }
    static double evaluate(String raw){
        if(raw.length()>160)throw new IllegalArgumentException();
        String s=raw.replace(" ","").replace(',','.').replace('×','*').replace('÷','/').replace('−','-');
        class Parser{
            int i;
            boolean take(char x){if(i<s.length()&&s.charAt(i)==x){i++;return true;}return false;}
            double add(){double a=mul();while(true)if(take('+'))a+=mul();else if(take('-'))a-=mul();else return a;}
            double mul(){double a=unary();while(true)if(take('*'))a*=unary();else if(take('/'))a/=unary();else return a;}
            double unary(){
                if(take('-'))return -unary();if(take('+'))return unary();
                double a;
                if(take('(')){a=add();if(!take(')'))throw new IllegalArgumentException();}
                else{int n=i;while(i<s.length()&&"0123456789.".indexOf(s.charAt(i))>=0)i++;
                    if(take('e')||take('E')){if(!take('+'))take('-');while(i<s.length()&&Character.isDigit(s.charAt(i)))i++;}
                    a=Double.parseDouble(s.substring(n,i));}
                while(take('%'))a/=100;
                return a;
            }
        }
        Parser p=new Parser();double result=p.add();if(p.i!=s.length()||!Double.isFinite(result))throw new IllegalArgumentException();
        return result;
    }
    private static void calculator(Card c){
        JTextField field=edit(new JTextField(c.preview?"128 + 24":""));field.setFont(font(21));field.setHorizontalAlignment(SwingConstants.RIGHT);
        JLabel result=text("Hesap makinesi",14,faint);
        JButton eq=button("=",()->{try{field.setText(decimal(evaluate(field.getText())));result.setText("Sonuç");}
            catch(IllegalArgumentException e){result.setText("İşlemi kontrol et");}});
        field.addActionListener(e->eq.doClick());c.top(result);c.foot(field);
        JPanel keys=grid(5,4);for(String key:"C ( ) ÷ 7 8 9 × 4 5 6 − 1 2 3 + % 0 , =".split(" ")){
            if(key.equals("=")){eq.setForeground(green);keys.add(eq);continue;}
            JButton keyBtn=button(key,()->{if(key.equals("C"))field.setText("");else field.replaceSelection(key);});
            keyBtn.setFont(font(18));if(!Character.isDigit(key.charAt(0)))keyBtn.setForeground(blue);keys.add(keyBtn);
        }
        c.add(keys);
    }
    private static final String[] pairs={"km / mil","cm / inç","kg / lb","°C / °F","L / gal (ABD)","km/sa / m/sn","m² / ft²","GiB / MiB"};
    private static final double[] factors={1/1.609344,1/2.54,1/.45359237,1.8,1/3.785411784,1/3.6,1/.09290304,1024};
    static double convert(double v,int unit,boolean reverse){
        double offset=unit==3?32:0;return reverse?(v-offset)/factors[unit]:v*factors[unit]+offset;
    }
    private static void units(Card c){
        int[] unit={Math.floorMod(c.number("unit",0),pairs.length)};boolean[] reverse={false};
        JLabel out=text("",17,green),source=text("",13,faint);JTextField in=edit(new JTextField("1"));
        Runnable update=()->{
            String[] names=pairs[unit[0]].split(" / ");source.setText(names[reverse[0]?1:0]);
            try{out.setText(decimal(convert(Double.parseDouble(in.getText().replace(',','.')),unit[0],reverse[0]))+" "+names[reverse[0]?0:1]);}
            catch(IllegalArgumentException ex){out.setText("Sayı gir");}
        };
        c.head("Birim çevirici",button("Birim seç",()->{
            if(c.preview)return;
            String option=(String)JOptionPane.showInputDialog(c,"Birimler","Dönüşüm",JOptionPane.PLAIN_MESSAGE,null,pairs,pairs[unit[0]]);
            if(option!=null){unit[0]=Arrays.asList(pairs).indexOf(option);c.put("unit",""+unit[0]);update.run();}
        }));
        c.add(grid(2,1,row(in,source),row(out,button("⇄",()->{reverse[0]=!reverse[0];update.run();}))));
        listen(in,update);update.run();
    }
}
