package orbit;

import java.awt.*;
import java.io.File;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.Tools.*;

/** The reading list and the apps. A row opens what it names, a wrong removal can be undone. */
final class LinkList {
    private final Card card;
    private final boolean reading;
    private final Items items;
    private final RowList rows=new RowList(36,5);
    private final JLabel status=text("",12,faint);
    private final JButton undo=button("Geri al",this::restore);
    private final JTextField draft=input("","https://");
    private final FileIcons icons;
    /** The buttons of the rows in sight, each with its address or path. */
    private final Map<JButton,String> shown=new LinkedHashMap<>();
    /** One question to a drive at a time, however long it takes to answer. */
    private boolean looking;

    LinkList(Card card){
        this.card=card;reading=card.kind.equals("reading");items=new Items(card);icons=new FileIcons(card,()->shown.forEach(this::dress));
        if(card.preview)items.sample(reading?new String[]{"https://example.org/tasarim","https://example.com/makale","https://example.org/mimari"}:
            new String[]{"C:\\Apps\\Notepad.exe","C:\\Apps\\Calculator.exe","C:\\Apps\\Paint.exe"});
        var title=text(Tools.originalName(card.kind),reading?15:16,white);
        if(reading){
            Ui.accessible(draft,"Bağlantı");Ui.tip(draft,"HTTPS bağlantısı yapıştır");draft.addActionListener(e->add());
            var head=panel(new BorderLayout(0,9));head.add(title,BorderLayout.NORTH);head.add(row(draft,button("+ Ekle",this::add)));card.top(head);
        }else card.top(row(title,button("+ Ekle",this::add)));
        card.add(rows);card.foot(row(status,undo));
        Ui.on(card,this::refresh);refresh();
    }
    private static String done(String address){return "read."+address;}
    /** The mark of the row that was removed last. It goes and comes back with its row. */
    private String mark;
    private void add(){
        if(card.preview||card.closed())return;
        if(items.full()){say("Listede en fazla 500 kayıt olabilir.",coral);return;}
        if(!reading){choose(null);return;}
        String value=draft.getText().strip();
        if(value.isBlank()||value.length()>2048){
            say(value.isBlank()?"HTTPS bağlantısı yapıştır.":"Metin çok uzun.",coral);draft.requestFocusInWindow();return;
        }
        // An address without its beginning is the usual way to write one.
        if(!value.contains("://"))value="https://"+value;
        try{value=ToolWork.safeURL(value).toASCIIString();}
        catch(IllegalArgumentException ex){say("Geçerli bir HTTPS bağlantısı gir.",coral);draft.requestFocusInWindow();return;}
        int at=items.count();items.add(List.of(value));draft.setText("");refresh();rows.show(Integer.MAX_VALUE);draft.requestFocusInWindow();
        card.onWrite(ok->{
            if(!ok)say("Kaydedilemedi",coral);
            else if(rows.row(at) instanceof JPanel line&&line.getComponent(0) instanceof JComponent item)ResultMotion.of(item).start();
        });
    }
    /** For a new app, or in the place of one that moved to another folder. */
    private void choose(String moved){take(moved,Tools.files(card,"Uygulama seç",moved==null,"exe","lnk"));}
    void take(String moved,File... files){
        if(files.length==0)return;
        var paths=new ArrayList<String>();
        // All of them or none, so nothing is stored that the card does not show.
        for(File file:files){
            String name=file.getName().toLowerCase(Locale.ROOT);
            if(!name.endsWith(".exe")&&!name.endsWith(".lnk")){say("Bir Windows uygulaması veya kısayolu seç.",coral);return;}
            paths.add(file.getAbsolutePath());
        }
        // The list may have changed since the row was clicked. Its number says nothing any more.
        int at=-1;for(int i=0;i<items.count()&&at<0;i++)if(items.get(i).equals(moved))at=i;
        if(at>=0)items.set(at,paths.get(0));
        else if(items.count()+paths.size()>Items.MAX){say("Listede en fazla 500 kayıt olabilir.",coral);return;}
        else items.add(paths);
        refresh();
    }
    private void remove(int index){
        String item=items.get(index),read=card.data.getProperty(done(item));
        // The same address can stand in the list twice and shares its mark.
        boolean last=Collections.frequency(items.all(),item)<2;
        if(last&&!card.preview&&!card.closed())card.data.remove(done(item));
        if(!items.remove(index)){if(last&&read!=null)card.data.setProperty(done(item),read);return;}
        mark=last?read:null;
        refresh();undo.requestFocusInWindow();
    }
    private void restore(){
        int at=items.restore();if(at<0)return;
        if(mark!=null)card.put(done(items.get(at)),mark);
        refresh();rows.focus(at);
    }
    private void open(String item){
        if(card.preview||card.closed()||card.busy())return;
        if(!icons.gone(item)){start(item);return;}
        if(looking)return;
        looking=true;say("Aranıyor…",faint);
        icons.again(List.of(item),()->{
            looking=false;
            // Another app is being opened by now. Its words stay, and no window comes in between.
            if(card.busy())return;
            count();
            if(!items.all().contains(item))return;
            if(icons.gone(item))choose(item);else start(item);
        });
    }
    private void start(String item){
        if(card.twice(item))return;
        say("Açılıyor…",faint);
        card.async(()->{
            Tools.start.open(reading?ToolWork.safeURL(item):new File(item),false);return true;
        },ok->say("Açıldı",green),()->{
            if(reading)say("Açılamadı. Bağlantıyı kontrol et.",coral);
            else icons.again(List.of(item),()->say("Açılamadı. Uygulamanın yerini kontrol et.",coral));
        });
    }
    private void say(String words,Color tint){status.setForeground(tint);status.setText(Ui.t(words));}
    private void count(){
        status.setForeground(faint);
        status.setText(items.removed()?Ui.t("Listeden kaldırıldı."):items.count()==0?" ":items.count()+Ui.t(" kayıt"));
    }
    static String appName(String path){
        String name=path.substring(Math.max(path.lastIndexOf('\\'),path.lastIndexOf('/'))+1);
        int dot=name.lastIndexOf('.');if(dot>0)name=name.substring(0,dot);
        return name.isEmpty()?path:name.substring(0,1).toUpperCase(Locale.ROOT)+name.substring(1);
    }
    private boolean read(String item){return reading&&card.get(done(item),"").equals("1");}
    /** What a row says about its address or app, as far as that is known by now. */
    private void dress(JButton open,String item){
        String name;boolean gone=icons.gone(item);
        if(reading){
            try{var address=ToolWork.safeURL(item);name=address.getHost().replaceFirst("^www\\.","")+(address.getPath()==null||address.getPath().equals("/")?"":address.getPath());}
            catch(IllegalArgumentException ex){name=Ui.t("Kayıt okunamadı");}
        }else name=appName(item);
        var icon=icons.of(item);open.setIcon(icon!=null?icon:new Glyph(reading?"Bağlantı":"Uygulamalar",17));
        open.setIconTextGap(icon!=null?8:9);open.setForeground(gone||read(item)?faint:white);
        var metrics=open.getFontMetrics(open.getFont());String where="";
        // The room that is left beside a scroll bar.
        int room=(reading?160:192)-(icon!=null?6:0);
        if(gone)where=Ui.t("bulunamadı");
        else if(!reading){var parent=new File(item).getParentFile();if(parent!=null&&!card.preview)where=parent.getName();}
        String tail=where.isBlank()?"":"   ·   "+where;
        if(!gone&&metrics.stringWidth(name+tail)>room)tail="";
        open.setText(reading?ToolWork.linkText(metrics,name,room):CardStyle.fit(metrics,name,room-metrics.stringWidth(tail))+tail);
        // The row has no room for what to do now.
        String help=gone?"   ·   "+Ui.t("bulunamadı, yeniden seç"):"";
        open.setToolTipText(" "+item.strip()+help);open.getAccessibleContext().setAccessibleName(name+(gone?", "+where:""));
        open.getAccessibleContext().setAccessibleDescription(item+help);
    }
    private void refresh(){
        int scroll=rows.scrolled();rows.clear();shown.clear();
        for(int i=0;i<items.count();i++){
            int index=i;String item=items.get(i);if(item.isEmpty())continue;
            boolean read=read(item);
            var open=button("",()->open(item));open.putClientProperty("html.disable",true);
            open.putClientProperty("orbit.reading",reading);open.setHorizontalAlignment(SwingConstants.LEFT);
            shown.put(open,item);dress(open,item);
            var remove=small("Kaldır","Listeden kaldır",()->remove(index));JComponent actions=remove;
            if(reading){
                var mark=small(read?"Okundu":"Okunmadı",read?"Okunmadı say":"Okundu say",()->{
                    if(card.preview)return;
                    items.forget();card.put(done(item),read?"0":"1");refresh();
                    if(rows.row(index) instanceof JPanel line&&line.getComponent(1) instanceof JPanel signs)signs.getComponent(0).requestFocusInWindow();
                });
                if(read)mark.setForeground(green);
                actions=grid(1,2,mark,remove);actions.setPreferredSize(new Dimension(62,30));
            }
            rows.append(row(open,actions),index);
        }
        if(rows.count()==0){
            if(reading)rows.empty("Bağlantı","Okuma listen boş","Sonra okumak istediğin adresi yapıştır.");
            else rows.empty("Uygulamalar","Sık kullandıklarını topla","Bir uygulama veya kısayol seç.");
        }
        if(!reading)icons.look(items.all());
        undo.setVisible(items.removed());count();rows.show(scroll);
    }
}
