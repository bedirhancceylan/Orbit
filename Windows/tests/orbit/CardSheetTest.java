package orbit;

import java.awt.*;
import java.awt.event.*;
import java.time.*;
import java.util.*;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import javax.swing.*;
import static orbit.ToolsTest.*;

/** Pages on the card, cities by their names, and nothing that is lost by one wrong click. */
public final class CardSheetTest {
    private static Tools.Card card(String kind,Properties data){
        var view=(Tools.Card)Tools.create(kind,data,()->{},false);
        var surface=new Cards.Surface(view,0);surface.setSize(Cards.size(kind));Cards.layout(surface);Cards.layout(surface);return view;
    }
    private static <T> List<T> all(Container root,Class<T> type){
        var found=new ArrayList<T>();
        for(var child:root.getComponents()){
            if(!child.isVisible())continue;
            if(type.isInstance(child))found.add(type.cast(child));
            if(child instanceof Container box)found.addAll(all(box,type));
        }
        return found;
    }
    private static void press(JComponent owner,String key){
        var stroke=KeyStroke.getKeyStroke(key);
        for(int when:new int[]{JComponent.WHEN_FOCUSED,JComponent.WHEN_ANCESTOR_OF_FOCUSED_COMPONENT}){
            var name=owner.getInputMap(when).get(stroke);if(name==null)continue;
            owner.getActionMap().get(name).actionPerformed(new ActionEvent(owner,ActionEvent.ACTION_PERFORMED,""));return;
        }
        throw new AssertionError("no key "+key);
    }
    private static boolean says(Container root,String words){return all(root,JLabel.class).stream().anyMatch(l->words.equals(l.getText()));}
    private static JButton button(Container root,String words){return all(root,JButton.class).stream().filter(b->words.equals(b.getText())||words.equals(b.getAccessibleContext().getAccessibleName())).findFirst().orElseThrow();}

    private static void form(){
        var data=new Properties();data.setProperty("target","01.01.2030 09:30");data.setProperty("label","Mezuniyet");
        var card=card("countdown",data);var parts=card.getComponents();var middle=((BorderLayout)card.getLayout()).getLayoutComponent(BorderLayout.CENTER);
        button(card,"Düzenle").doClick(0);
        var fields=all(card,JTextField.class);check(fields.size()==2&&fields.get(0).getText().equals("Mezuniyet")&&fields.get(1).getText().equals("01.01.2030 09:30"),"what is stored stands in the fields");
        check(Arrays.stream(parts).noneMatch(Component::isVisible)&&CardSheet.open(card),"the card waits below");
        // The 31st of April does not exist and never becomes the 1st of May.
        fields.get(1).setText("31.04.2031 10:00");button(card,"Kaydet").doClick(0);
        check(CardSheet.open(card)&&all(card,JLabel.class).stream().anyMatch(l->l.getText().startsWith("Geçerli bir tarih gir."))&&data.getProperty("target").equals("01.01.2030 09:30"),"a wrong date stays on the page");
        press(all(card,CardSheet.class).get(0),"ESCAPE");
        check(!CardSheet.open(card)&&Arrays.stream(parts).allMatch(Component::isVisible)&&data.getProperty("label").equals("Mezuniyet"),"Escape changes nothing");
        check(((BorderLayout)card.getLayout()).getLayoutComponent(BorderLayout.CENTER)==middle&&card.getComponentCount()==parts.length,"the face is whole again");
        button(card,"Düzenle").doClick(0);fields=all(card,JTextField.class);
        fields.get(0).setText(" Gezi ");fields.get(1).setText("02.05.2031 10:15");fields.get(1).postActionEvent();
        check(!CardSheet.open(card)&&data.getProperty("label").equals("Gezi")&&data.getProperty("target").equals("02.05.2031 10:15"),"Enter saves both");
        Tools.dispose(card);
    }
    private static void cities(){
        var data=new Properties();var card=card("world",data);
        all(card,JButton.class).get(1).doClick(0);
        var search=all(card,JTextField.class).get(0);@SuppressWarnings("unchecked") JList<Integer> list=all(card,JList.class).get(0);
        int whole=list.getModel().getSize();check(whole>300,"every city "+whole);
        search.setText("buenos");check(list.getModel().getSize()==1,"one Buenos Aires "+list.getModel().getSize());
        search.setText("saraybosna");check(list.getModel().getSize()==1,"Turkish name");
        search.setText("sarajevo");check(list.getModel().getSize()==1,"name of the database");
        search.setText("ISTANBUL");check(list.getModel().getSize()>=1,"without dots");
        search.setText("america new");int few=list.getModel().getSize();check(few>1&&few<20,"region "+few);
        press(search,"DOWN");check(list.getSelectedIndex()==1,"arrow in the field");press(search,"UP");
        search.setText("sidney");search.postActionEvent();
        check(!CardSheet.open(card)&&data.getProperty("zone1").equals("Australia/Sydney"),"Enter takes the city");
        check(all(card,JLabel.class).stream().anyMatch(l->"Sidney".equals(l.getText())),"and shows it");
        all(card,JButton.class).get(1).doClick(0);button(card,"Yukarı taşı").doClick(0);
        check(!CardSheet.open(card)&&data.getProperty("zone0").equals("Australia/Sydney")&&data.getProperty("zone1").equals("Europe/Istanbul"),"moved up");
        all(card,JButton.class).get(2).doClick(0);check(!button(card,"Aşağı taşı").isEnabled(),"the last one stays last");button(card,"Vazgeç").doClick(0);
        Tools.dispose(card);
        var at=Instant.parse("2026-12-29T11:05:20Z");
        check(Zones.here(ZoneId.of("Europe/Istanbul"),at).equals("İstanbul  ·  UTC+3")&&Zones.here(ZoneId.of("Etc/UTC"),at).equals("UTC"),"own clock");
        check(Zones.offset(ZoneId.of("Asia/Kathmandu"),at).equals("UTC+5:45")&&Zones.offset(ZoneId.of("America/New_York"),at).equals("UTC−5"),"offsets");
        check(Zones.offset(ZoneId.of("Europe/London"),Instant.parse("2026-07-01T00:00:00Z")).equals("UTC+1"),"summer time");
        for(var id:Zones.all())ZoneId.of(id);
    }
    @SuppressWarnings("unchecked") private static JList<Integer> list(Container card){return all(card,JList.class).get(0);}
    /** Every zone that was ever saved opens its own page and Enter leaves it alone. */
    private static void zones(){
        for(String saved:List.of("Europe/Istanbul","Asia/Istanbul","UTC","Etc/UTC","US/Pacific","US/Eastern","Turkey","Etc/GMT-3","Europe/Nicosia","America/Buenos_Aires","Asia/Calcutta","America/New_York")){
            var data=new Properties();data.setProperty("zone0",saved);var card=card("world",data);
            all(card,JButton.class).get(0).doClick(0);
            check(list(card).getSelectedIndex()>=0,"chosen "+saved);all(card,JTextField.class).get(0).postActionEvent();
            check(!CardSheet.open(card)&&data.getProperty("zone0").equals(saved),"Enter keeps "+saved+" "+data.getProperty("zone0"));
            // From the page of another row too.
            all(card,JButton.class).get(2).doClick(0);var other=Zones.sorted("Asia/Tokyo",saved);check(other.contains(saved)&&list(card).getModel().getSize()>=other.size(),"offered "+saved);
            Tools.dispose(card);
        }
        var data=new Properties();var card=card("world",data);all(card,JButton.class).get(0).doClick(0);
        var search=all(card,JTextField.class).get(0);search.setText("utc");search.postActionEvent();
        check(data.getProperty("zone0").equals("Etc/UTC"),"UTC can be chosen");
        data.setProperty("zone1","Mars/Olympus");all(card,JButton.class).get(1).doClick(0);all(card,JTextField.class).get(0).postActionEvent();
        check(data.getProperty("zone1").equals("America/New_York"),"what nobody knows becomes the city that is shown");Tools.dispose(card);
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var seen=new HashSet<String>();var at=Instant.parse("2026-12-29T11:05:20Z");
            for(String id:Zones.sorted("Europe/Istanbul"))check(seen.add(Zones.city(id)+" "+ZoneId.of(id).getRules()),"twice "+Zones.city(id));
            check(Zones.all().containsAll(List.of("Europe/Istanbul","Etc/UTC"))&&!Zones.all().contains("Asia/Istanbul"),"one Istanbul and UTC");
            check(Zones.choice("Etc/UTC",at).name().equals("UTC"),"its name");
        }
        Ui.activate(Ui.Mode.TR);
        for(String name:List.of("Üsküp","Bişkek","Aşkabat","Duşanbe","Semerkant","Lüksemburg","Kişinev","Gazze","Gazimağusa","Bahreyn","Maskat","Almatı","Makao","Monako","Vatikan","Hartum","Mogadişu","Ulanbator"))
            check(Zones.all().stream().anyMatch(id->Zones.city(id).equals(name)),"Turkish name "+name);
    }
    private static void click(Component c,int x,int y,int button){
        c.dispatchEvent(new MouseEvent(c,MouseEvent.MOUSE_CLICKED,1,0,x,y,x,y,1,false,button));
    }
    /** A long list answers every key at once, and only the left button chooses. */
    private static void choices(){
        var data=new Properties();var card=card("world",data);all(card,JButton.class).get(0).doClick(0);
        var list=list(card);int[] changes={0};
        list.getModel().addListDataListener(new javax.swing.event.ListDataListener(){
            public void intervalAdded(javax.swing.event.ListDataEvent e){changes[0]++;}
            public void intervalRemoved(javax.swing.event.ListDataEvent e){changes[0]++;}
            public void contentsChanged(javax.swing.event.ListDataEvent e){changes[0]++;}
        });
        check(list.getFixedCellWidth()>0&&list.getFixedCellHeight()>0,"rows are never measured");
        var search=all(card,JTextField.class).get(0);search.setText("a");check(list.getModel().getSize()>300&&changes[0]<5,"one key changed the list "+changes[0]+" times");
        check(Zones.city(Zones.sorted("Europe/Istanbul").get(list.getModel().getElementAt(0))).startsWith("A"),"names that begin with it come first");
        search.setText("ankara");check(list.getModel().getSize()==0&&"Eşleşen öğe yok".equals(search.getAccessibleContext().getAccessibleDescription()),"nothing found is said");
        search.setText("");list.setSize(200,list.getPreferredSize().height);
        for(int button:new int[]{MouseEvent.BUTTON2,MouseEvent.BUTTON3}){click(list,20,45,button);check(CardSheet.open(card)&&data.isEmpty(),"another button chose a city");}
        click(list,20,45,MouseEvent.BUTTON1);check(!CardSheet.open(card)&&data.containsKey("zone0"),"the left one does");Tools.dispose(card);
    }
    private static void back(String kind,String first,String second,String third){
        var data=new Properties();data.setProperty("item.0",first);data.setProperty("item.1",second);data.setProperty("item.2",third);data.setProperty("item.size","3");
        var card=card(kind,data);
        for(int place=0;place<3;place++){
            var remove=all(card,JButton.class).stream().filter(b->List.of("Listeden kaldır","Raftan kaldır").contains(b.getAccessibleContext().getAccessibleName())).toList();
            check(remove.size()==3,kind+" rows "+remove.size());remove.get(place).doClick(0);
            check(data.getProperty("item.size").equals("2")&&!data.containsKey("item.2"),kind+" removed");
            button(card,"Geri al").doClick(0);
            check(data.getProperty("item.0").equals(first)&&data.getProperty("item.1").equals(second)&&data.getProperty("item.2").equals(third)&&data.getProperty("item.size").equals("3"),kind+" back at "+place);
        }
        Tools.dispose(card);
    }
    private static void reading(){
        var data=new Properties();data.setProperty("item.0","https://example.org/a");data.setProperty("item.size","1");
        var card=card("reading",data);
        button(card,"Okundu say").doClick(0);button(card,"Okunmadı say").doClick(0);button(card,"Okundu say");
        var field=all(card,JTextField.class).get(0);field.setText("example.com/kitap");button(card,"+ Ekle").doClick(0);
        check(data.getProperty("item.1").equals("https://example.com/kitap"),"the beginning is added");
        // A mark belongs to one address and to one row.
        button(card,"Okundu say").doClick(0);button(card,"Okundu say").doClick(0);
        var marked=(Properties)data.clone();button(card,"Listeden kaldır").doClick(0);
        check(data.stringPropertyNames().stream().filter(k->k.startsWith("read.")).count()==1,"the mark goes with its row "+data);
        button(card,"Geri al").doClick(0);check(data.equals(marked),"and comes back with it "+data);
        for(String twin:List.of("example.org/Aa","example.org/BB")){field.setText(twin);button(card,"+ Ekle").doClick(0);}
        button(card,"Okundu say").doClick(0);button(card,"Okundu say");
        for(int i=0;i<2;i++){button(card,"Listeden kaldır").doClick(0);}
        while(!"0".equals(data.getProperty("item.size")))button(card,"Listeden kaldır").doClick(0);
        field.setText("example.org/a");button(card,"+ Ekle").doClick(0);button(card,"Okundu say");
        field.setText("example.com/kitap");button(card,"+ Ekle").doClick(0);
        field.setText("http://example.com");button(card,"+ Ekle").doClick(0);
        check(data.getProperty("item.size").equals("2")&&says(card,"Geçerli bir HTTPS bağlantısı gir."),"only https");
        Tools.dispose(card);
        check(LinkList.appName("C:\\Program Files\\Orbit\\notepad.exe").equals("Notepad")&&LinkList.appName("C:\\Menü\\Visual Studio Code.lnk").equals("Visual Studio Code"),"names of apps");
    }
    private static void colors(){
        check(ToolWork.parseColor("#7C6CFA").equals(new Color(124,108,250))&&ToolWork.parseColor("7c6cfa").equals(ToolWork.parseColor("124 108 250")),"both spellings");
        check(ToolWork.parseColor("rgb(124, 108, 250)").equals(ToolWork.parseColor("124;108;250"))&&ToolWork.parseColor("#0f8").equals(new Color(0,255,136)),"more spellings");
        for(String wrong:List.of("","#12","256 0 0","1 2","kırmızı","12 13 14 15","-1 2 3"))check(ToolWork.parseColor(wrong)==null,"refused "+wrong);
        var data=new Properties();data.setProperty("rgb",""+new Color(1,2,3).getRGB());var card=card("color",data);
        button(card,"Renk seç").doClick(0);var field=all(card,JTextField.class).get(0);check(field.getText().equals("#010203"),"starts with the present color");
        field.setText("mavi");button(card,"Kullan").doClick(0);
        check(CardSheet.open(card)&&says(card,"HEX veya RGB değerini kontrol et.")&&data.getProperty("rgb").equals(""+new Color(1,2,3).getRGB()),"a wrong code keeps the last color");
        field.setText("10 20 30");button(card,"Kullan").doClick(0);
        check(data.getProperty("rgb").equals(""+new Color(10,20,30).getRGB())&&says(card,"#0A141E"),"RGB is shown as HEX");Tools.dispose(card);
    }
    private static void goal(){
        var data=new Properties();var card=card("water",data);
        for(String wrong:List.of("0","41","3,5","")){
            button(card,"Hedef").doClick(0);var field=all(card,JTextField.class).get(0);field.setText(wrong);button(card,"Kaydet").doClick(0);
            check(CardSheet.open(card)&&data.getProperty("goal")==null,"refused "+wrong);button(card,"Vazgeç").doClick(0);
        }
        button(card,"Hedef").doClick(0);all(card,JTextField.class).get(0).setText("40");button(card,"Kaydet").doClick(0);check("40".equals(data.getProperty("goal")),"goal");Tools.dispose(card);
    }
    private static void units(){
        var data=new Properties();var card=card("units",data);
        button(card,"Birim seç").doClick(0);var list=all(card,JList.class).get(0);check(list.getModel().getSize()==8&&list.getSelectedIndex()==0,"families");
        list.setSelectedIndex(3);press(list,"ENTER");check("3".equals(data.getProperty("unit"))&&!CardSheet.open(card),"temperature");
        var field=all(card,JTextField.class).get(0);field.setText("100");check(says(card,"212 °F"),"forward");
        button(card,"Yönü değiştir").doClick(0);field.setText("212");check(says(card,"100 °C"),"and back");Tools.dispose(card);
    }
    private static void question(){
        var data=new Properties();var card=card("water",data);var asked=new AtomicInteger();
        CardSheet.ask(card,"Bu program açılsın mı?","C:\\a.exe","Aç",asked::incrementAndGet);
        button(card,"Vazgeç").doClick(0);check(asked.get()==0&&!CardSheet.open(card),"no");
        CardSheet.ask(card,"Bu program açılsın mı?","C:\\a.exe","Aç",asked::incrementAndGet);button(card,"Aç").doClick(0);check(asked.get()==1,"yes");
        CardSheet.tell(card,"Pano şu anda kullanılamıyor.");button(card,"Tamam").doClick(0);check(!CardSheet.open(card),"read");
        Tools.dispose(card);CardSheet.tell(card,"x");check(!CardSheet.open(card),"a closed card stays silent");
    }
    private static boolean reads(Container root,String words){return all(root,JTextArea.class).stream().anyMatch(a->words.equals(a.getText()));}
    /** A question says in both languages what it is about, also to somebody who only hears it. */
    private static void spoken(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var card=card("water",new Properties());
            for(var words:List.of(List.of("Kart kaldırılsın mı?","Kart ve ayarları bu masaüstünden kalkar.","Kaldır"),List.of("Süre sıfırlansın mı?","Sayaç başa döner.","Sıfırla"),
                    List.of("Tur sıfırlansın mı?","Geçen çalışma süresi kaydedilir.","Sıfırla"),List.of("Kart kaldırılsın mı?","Bu karttaki doğrulanamayan tur silinir. Kayıtlı geçmişin korunur.","Kaldır"))){
                var asked=new AtomicInteger();CardSheet.ask(card,words.get(0),words.get(1),words.get(2),asked::incrementAndGet);
                String question=Ui.t(words.get(0)),detail=Ui.t(words.get(1));
                check((mode==Ui.Mode.EN)==!detail.equals(words.get(1)),"translated "+detail);
                check(says(card,question)&&reads(card,detail),mode+" "+detail);
                var page=all(card,CardSheet.class).get(0);var leave=button(card,Ui.t("Vazgeç"));
                check(page.getAccessibleContext().getAccessibleName().equals(question+" "+detail)&&leave.getAccessibleContext().getAccessibleDescription().equals(question+" "+detail),"heard "+detail);
                press(leave,"ENTER");check(!CardSheet.open(card)&&asked.get()==0,"Enter on the way out");
                CardSheet.ask(card,words.get(0),words.get(1),words.get(2),asked::incrementAndGet);press(button(card,Ui.t(words.get(2))),"ENTER");check(asked.get()==1&&!CardSheet.open(card),"Enter confirms");
            }
            CardSheet.tell(card,"Pano şu anda kullanılamıyor.");String words=Ui.t("Pano şu anda kullanılamıyor.");
            check(button(card,Ui.t("Tamam")).getAccessibleContext().getAccessibleDescription().endsWith(words),"a message is heard");press(button(card,Ui.t("Tamam")),"ENTER");
            Tools.dispose(card);
        }
        Ui.activate(Ui.Mode.TR);
        var data=new Properties();var card=card("countdown",data);button(card,"Düzenle").doClick(0);var fields=all(card,JTextField.class);
        fields.get(1).setText("31.04.2031 10:00");fields.get(1).postActionEvent();
        check(Tools.wrong(fields.get(1))&&!Tools.wrong(fields.get(0))&&fields.get(1).getAccessibleContext().getAccessibleDescription().startsWith("Geçerli bir tarih gir."),"the wrong field is the marked one");
        fields.get(1).setText("30.04.2031 10:00");check(!Tools.wrong(fields.get(1)),"until it is corrected");
        fields.get(0).setText("x".repeat(121));fields.get(0).postActionEvent();check(Tools.wrong(fields.get(0))&&!Tools.wrong(fields.get(1)),"a long name");Tools.dispose(card);
        // Words in a menu stand on its own light plate.
        var plate=UIManager.getColor("PopupMenu.background");
        for(var label:List.of(new JLabel("a"),new CardStyle.Words("a"),ReleaseMenu.countNote()))check(contrast(label.getForeground(),plate)>4.5,"menu words "+label.getForeground()+" on "+plate);
    }
    private static double light(Color c){
        double[] v={c.getRed()/255d,c.getGreen()/255d,c.getBlue()/255d};for(int i=0;i<3;i++)v[i]=v[i]<=.03928?v[i]/12.92:Math.pow((v[i]+.055)/1.055,2.4);
        return .2126*v[0]+.7152*v[1]+.0722*v[2];
    }
    private static double contrast(Color a,Color b){double x=light(a)+.05,y=light(b)+.05;return Math.max(x,y)/Math.min(x,y);}
    /** What an update has to wait for: typed words and open questions, not something to read. */
    private static void open(){
        var data=new Properties();var card=card("countdown",data);check(!CardSheet.waiting(card),"at rest");
        button(card,"Düzenle").doClick(0);check(CardSheet.waiting(card),"a form");button(card,"Vazgeç").doClick(0);check(!CardSheet.waiting(card),"left");
        CardSheet.ask(CardSheet.surface(card),"Kart kaldırılsın mı?","","Kaldır",()->{});check(CardSheet.waiting(card),"a question above the card");
        CardSheet.leave(CardSheet.surface(card));check(!CardSheet.waiting(card)&&!CardSheet.open(CardSheet.surface(card)),"closed from outside");
        CardSheet.tell(card,"Süre kaydedilemedi");check(CardSheet.open(card)&&!CardSheet.waiting(card),"a message holds nothing back");
        CardSheet.leave(card);CardSheet.show(card,"Tur süreleri",new JLabel());check(CardSheet.open(card)&&!CardSheet.waiting(card),"neither does a list");Tools.dispose(card);
    }
    /** The time runs out while the question stands above it. */
    private static void reset(){
        var data=new Properties();data.setProperty("time.duration0","60000");data.setProperty("sound","4");
        var view=TimeCards.create("timer",data,()->{},false);var surface=new Cards.Surface(view,0);surface.setSize(Cards.size("timer"));Cards.layout(surface);
        InteractionTest.click(view,56,56);check("running".equals(data.getProperty("time.state")),"runs");
        InteractionTest.click(view,290,81);check(says(surface,"Süre sıfırlansın mı?"),"asks");
        TimeCards.settleDeadline(view,System.currentTimeMillis()+120_000);check("done".equals(data.getProperty("time.state")),"over "+data);
        button(surface,"Sıfırla").doClick(0);check("idle".equals(data.getProperty("time.state")),"the answer counts "+data);TimeCards.dispose(view);
    }
    public static void main(String[] args) throws Exception {
        SwingUtilities.invokeAndWait(()->{
            Ui.activate(Ui.Mode.TR);
            form();cities();zones();choices();reading();colors();goal();units();question();spoken();open();reset();
            back("reading","https://example.org/a","https://example.org/b","https://example.org/c");
            back("tasks","0Bir","1İki","0Üç");back("apps","C:\\a.exe","C:\\b.exe","C:\\c.exe");back("files","C:\\a.txt","C:\\b.txt","C:\\c.txt");
            Ui.activate(Ui.Mode.EN);check(Zones.city("Europe/Istanbul").equals("Istanbul")&&Zones.city("America/New_York").equals("New York"),"English names");
        });
        System.out.println("Sheets · dates, cities, colors, goals, units, questions and undo in four lists passed");
    }
}
