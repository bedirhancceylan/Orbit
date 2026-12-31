package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** Reads every word that the 48 cards paint, in both languages, with examples, as a new
 * card and with long names of a person: nothing is cut in the middle of a letter, nothing
 * lies on something else, nothing leaves the card. */
public final class CardWordsTest {
    private static final double SCALE=1.5;
    record Look(String key,String state,List<WordRecorder.Word> words,List<Rectangle2D> plates,List<Rectangle2D> rows,Dimension size,int residue){
        double left(){return words.stream().mapToDouble(w->w.ink().getMinX()/SCALE).min().orElse(99);}
        double right(){return words.stream().mapToDouble(w->size.width-w.ink().getMaxX()/SCALE).min().orElse(99);}
        double top(){return words.stream().mapToDouble(w->w.ink().getMinY()/SCALE).min().orElse(99);}
        double bottom(){return words.stream().mapToDouble(w->size.height-w.ink().getMaxY()/SCALE).min().orElse(99);}
        /** A button that says itself that its words begin at the left. */
        boolean row(Rectangle2D plate){
            return rows.stream().anyMatch(r->r.contains(plate.getCenterX(),plate.getCenterY())&&Math.abs(r.getWidth()-plate.getWidth())<4*SCALE);
        }
        int smallest(){return words.stream().mapToInt(w->w.font().getSize()).min().orElse(99);}
        List<String> faults(){
            var found=new ArrayList<String>();
            for(int i=0;i<words.size();i++){
                var w=words.get(i);
                if(w.cut())found.add("cut "+w.text());
                // Swing itself writes three dots where a text of a label or a button is too long.
                if(w.text().endsWith("..."))found.add("dots "+w.text());
                if(w.text().endsWith("…")&&!state.endsWith("used")&&!List.of("Ölçülüyor…","Measuring…").contains(w.text()))found.add("shortened "+w.text());
                for(int j=0;j<i;j++){
                    var other=words.get(j);var both=w.ink().createIntersection(other.ink());
                    if(both.getWidth()>2&&both.getHeight()>2&&!w.text().equals(other.text()))found.add(other.text()+" under "+w.text());
                }
            }
            for(var plate:plates){
                double w=plate.getWidth()/SCALE,h=plate.getHeight()/SCALE;
                if(h<24||h>46||w<40||w>300)continue;
                var inside=words.stream().filter(word->plate.contains(word.ink().getCenterX(),word.ink().getCenterY())).toList();
                if(inside.size()!=1)continue;
                var word=inside.get(0).ink();
                double before=(word.getMinX()-plate.getMinX())/SCALE,after=(plate.getMaxX()-word.getMaxX())/SCALE;
                // Fields and the rows of a list begin at the left, numbers in a field end at the right.
                if(before>14&&after>14&&Math.abs(before-after)>4&&!row(plate))found.add("not in the middle of its button %s %.1f %.1f".formatted(inside.get(0).text(),before,after));
                if(before<2.5||after<2.5)found.add("too long for its button "+inside.get(0).text());
            }
            if(left()<13||right()<13)found.add("near a side %.1f %.1f".formatted(left(),right()));
            if(top()<11||bottom()<11)found.add("near the top or bottom %.1f %.1f".formatted(top(),bottom()));
            if(smallest()<11)found.add("small "+smallest());
            if(residue>0)found.add(residue+" pixels outside the round corners");
            return found;
        }
    }
    private static void items(Properties data,String... rows){
        for(int i=0;i<rows.length;i++)data.setProperty("item."+i,rows[i]);
        data.setProperty("item.size",""+rows.length);
    }
    /** What somebody has after a year, with the longest names that are still usual. */
    static Properties used(String key){
        var data=new Properties();boolean en=Ui.en();
        String subject=en?"Introduction to Differential Equations and Linear Algebra":"Diferansiyel Denklemlere ve Lineer Cebire Giriş",
            place=en?"Kahramanmaraş, Mediterranean Region · Türkiye":"Kahramanmaraş, Akdeniz Bölgesi · Türkiye";
        switch(Ink.base(key)){
            case "timer","pomodoro","stopwatch"->data.setProperty("time.label",subject);
            case "tasks"->items(data,"0"+subject,"1"+(en?"Return the library books":"Kütüphane kitaplarını iade et"),"0"+subject+" 2","0"+(en?"Call":"Ara"),"0"+subject+" 3");
            case "reading"->items(data,"https://www.a-very-long-university-library.example.org/collections/2026/december/reading-list-of-the-week.html","https://example.com","kayıt değil","https://example.org/a","https://example.org/b","https://example.org/c");
            case "apps"->items(data,"C:\\Program Files\\Integrated Development Environment 2026\\bin\\integrated-development-environment64.exe","C:\\Windows\\notepad.exe","C:\\a.exe","C:\\b.exe","C:\\c.exe","C:\\d.exe");
            case "files"->items(data,"C:\\Users\\ada\\"+subject+" - "+(en?"final version":"son hali")+" (3).docx","C:\\x.txt","C:\\y","C:\\z.pdf","C:\\w.png","C:\\v.png");
            case "note","words"->data.setProperty("text",(subject+" 🙂\n").repeat(20));
            case "countdown"->{data.setProperty("label",subject);data.setProperty("target","31.12.2036 23:59");}
            case "world"->{data.setProperty("zone0","America/Argentina/Buenos_Aires");data.setProperty("zone1","America/North_Dakota/New_Salem");data.setProperty("zone2","Antarctica/DumontDUrville");}
            case "weather"->{
                data.setProperty("city",place);data.setProperty("temp","-12,4°");data.setProperty("humidity","Nem  %100");data.setProperty("wind","Rüzgâr  104 km/sa");
                data.setProperty("hours",ForecastStrip.pack(ForecastStrip.examples()));data.setProperty("date","Alındı  29.12.2026 14:05");
                data.setProperty("received",""+Example.NOW.toInstant().toEpochMilli());data.setProperty("lat","37.6");data.setProperty("lon","36.9");
            }
            case "rates"->{
                data.setProperty("TRY","1.044,2013");data.setProperty("USD","1,0812");data.setProperty("GBP","0,8512");
                data.setProperty("date","2026-12-29");data.setProperty("received",""+Example.NOW.toInstant().toEpochMilli());
            }
            case "budget"->{
                String month="m."+java.time.YearMonth.now(Tools.time)+".";
                String[] rows={"100000000 "+subject,"12.5 ","99999.99 "+(en?"Rent":"Kira"),"1 a","2 b","3 c"};
                for(int i=0;i<rows.length;i++)data.setProperty(month+i,rows[i]);data.setProperty(month+"size",""+rows.length);
            }
            case "water"->{data.setProperty("day",java.time.LocalDate.now(Tools.time).toString());data.setProperty("cups","38");data.setProperty("goal","40");}
            case "progress"->data.setProperty("period","3");
            case "units"->data.setProperty("unit","7");
            default->{}
        }
        return data;
    }
    static Look look(String key,String state,JComponent surface){
        var size=Cards.size(key);surface.setSize(size);Cards.layout(surface);Cards.layout(surface);
        int w=(int)(size.width*SCALE),h=(int)(size.height*SCALE);
        var image=new BufferedImage(w,h,BufferedImage.TYPE_INT_ARGB);var g=image.createGraphics();
        Cards.quality(g);g.scale(SCALE,SCALE);g.clipRect(0,0,size.width,size.height);
        var pen=new WordRecorder(g);surface.printAll(pen);
        var edge=new RoundRectangle2D.Double(-1.5,-1.5,w+3,h+3,70*SCALE+3,70*SCALE+3);
        int residue=0;
        for(int y=0;y<h;y++)for(int x=0;x<w;x++)if(!edge.contains(x+.5,y+.5)&&(image.getRGB(x,y)>>>24)>2)residue++;
        g.dispose();
        var rows=new ArrayList<Rectangle2D>();rows(surface,surface,rows);
        return new Look(key,state,pen.words,pen.plates,rows,size,residue);
    }
    private static void rows(Container part,JComponent surface,List<Rectangle2D> found){
        for(var child:part.getComponents()){
            if(child instanceof AbstractButton b&&(b.getHorizontalAlignment()==SwingConstants.LEFT||b.getHorizontalAlignment()==SwingConstants.LEADING)){
                var r=SwingUtilities.convertRectangle(part,b.getBounds(),surface);
                found.add(new Rectangle2D.Double(r.x*SCALE,r.y*SCALE,r.width*SCALE,r.height*SCALE));
            }
            if(child instanceof Container c)rows(c,surface,found);
        }
    }
    private static void at(java.time.LocalDate day){
        var zone=java.time.ZoneId.systemDefault();Tools.time=java.time.Clock.fixed(day.atTime(22,8,48).atZone(zone).toInstant(),zone);
    }
    /** The day of a year whose name is the longest one in the present language. */
    private static java.time.LocalDate longest(){
        var metrics=new CardStyle.Words("").getFontMetrics(CardStyle.font(Font.PLAIN,13));var first=java.time.LocalDate.of(2027,1,1);
        return first.datesUntil(first.plusYears(1)).max(Comparator.comparingInt(day->metrics.stringWidth(Ui.date(day)))).orElseThrow();
    }
    /** Not the real clock, or the test would depend on the second and the day it runs. */
    static List<Look> all(){
        var looks=new ArrayList<Look>();
        for(Ui.Mode mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            var ordinary=java.time.LocalDate.of(2026,12,29);var longest=longest();
            for(String key:Ink.catalog)for(String state:new String[]{"example","new","longest","used"}){
                at(state.equals("longest")?longest:ordinary);
                var data=state.equals("used")?used(key):new Properties();
                if(state.equals("used")&&data.isEmpty())continue;
                JComponent surface=state.equals("example")?Example.surface(key):new Cards.Surface(Cards.create(key,data,()->{},false),0);
                looks.add(look(key,(mode==Ui.Mode.TR?"tr ":"en ")+state,surface));
                Cards.dispose(key,(JComponent)surface.getComponent(0));
            }
        }
        Tools.time=java.time.Clock.systemDefaultZone();return looks;
    }
    private static boolean blamed(JComponent part,String fault){
        var card=new JPanel(null);card.setOpaque(false);part.setBounds(100,60,60,30);card.add(part);
        return look("note","new",new Cards.Surface(card,0)).faults().stream().anyMatch(f->f.startsWith(fault));
    }
    /** The reader itself has to see what it promises to see. */
    private static void reader(){
        var narrow=new CardStyle.Words("Bir başlık buraya sığmıyor");check(blamed(narrow,"dots "),"words that Swing shortens");
        check(blamed(new JComponent(){@Override protected void paintComponent(Graphics g){g.setColor(Color.WHITE);g.drawString("Kartın dışında",400,20);}},"cut "),"words beside the card");
        check(!blamed(new CardStyle.Words("Kısa"),"dots ")&&!blamed(new CardStyle.Words("Kısa"),"cut "),"words with room");
    }
    public static void main(String[] args) throws Exception {
        SwingUtilities.invokeAndWait(()->{
            reader();
            var looks=all();int faults=0;
            for(var look:looks)for(String fault:look.faults()){System.out.println(look.key()+" · "+look.state()+" · "+fault);faults++;}
            if(args.length>0)for(var l:looks)System.out.println("%-13s %-10s %4.0f %4.0f %4.0f %4.0f  smallest %d".formatted(l.key(),l.state(),l.left(),l.top(),l.right(),l.bottom(),l.smallest()));
            int words=looks.stream().mapToInt(l->l.words().size()).sum();
            System.out.println("Words · "+looks.size()+" cards, "+words+" words, "+faults+" faults");
            check(looks.size()>200&&words>1500&&faults==0,"Every word has its place");
        });
    }
}
