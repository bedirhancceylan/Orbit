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
            all(card,JButton.class).get(2).doClick(0);var old=new Zones.Place(saved);var other=Zones.sorted(new Zones.Place("Asia/Tokyo"),old);check(other.contains(old)&&list(card).getModel().getSize()>=other.size(),"offered "+saved);
            Tools.dispose(card);
        }
        var data=new Properties();var card=card("world",data);all(card,JButton.class).get(0).doClick(0);
        var search=all(card,JTextField.class).get(0);search.setText("utc");search.postActionEvent();
        check(data.getProperty("zone0").equals("Etc/UTC"),"UTC can be chosen");
        data.setProperty("zone1","Mars/Olympus");all(card,JButton.class).get(1).doClick(0);all(card,JTextField.class).get(0).postActionEvent();
        check(data.getProperty("zone1").equals("America/New_York"),"what nobody knows becomes the city that is shown");Tools.dispose(card);
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var seen=new HashSet<String>();var at=Instant.parse("2026-12-29T11:05:20Z");
            for(var place:Zones.sorted())check(seen.add(place.name()+" "+ZoneId.of(place.zone()).getRules()),"twice "+place.name());
            check(Zones.all().containsAll(List.of("Europe/Istanbul","Etc/UTC"))&&!Zones.all().contains("Asia/Istanbul"),"one Istanbul and UTC");
            check(new Zones.Place("Etc/UTC").choice(at).name().equals("UTC"),"its name");
        }
        Ui.activate(Ui.Mode.TR);
        for(String name:List.of("Üsküp","Bişkek","Aşkabat","Duşanbe","Semerkant","Lüksemburg","Kişinev","Gazze","Gazimağusa","Bahreyn","Maskat","Almatı","Makao","Monako","Vatikan","Hartum","Mogadişu","Ulanbator"))
            check(Zones.all().stream().anyMatch(id->Zones.city(id).equals(name)),"Turkish name "+name);
    }
    /** What a person reads on the three rows, whether it is a city of the database or not. */
    private static List<String> rows(Container card){
        return all(card,JLabel.class).stream().map(l->l.getAccessibleContext().getAccessibleName()).filter(n->n!=null&&n.contains(", ")).map(n->n.substring(0,n.indexOf(", "))).toList();
    }
    private static void find(Container card,int row,String typed){
        all(card,JButton.class).get(row).doClick(0);var search=all(card,JTextField.class).get(0);search.setText(typed);search.postActionEvent();
        check(!CardSheet.open((JComponent)card),"not found "+typed);
    }
    /** Cities that are no names of the database: true, found by each of their names, and only once. */
    private static void towns(){
        var zones=ZoneId.getAvailableZoneIds();var own=new HashSet<String>();var spellings=new ArrayList<String[]>();
        for(int i=0;i<Zones.TOWNS.length;i+=2){
            String zone=Zones.TOWNS[i];check(zones.contains(zone)&&Zones.all().contains(zone),"no zone "+zone);
            check(own.add(zone),"zone twice "+zone);
            for(String line:Zones.TOWNS[i+1].split("\\|")){
                String[] names=line.split("=");check(names.length<4,"names of "+line);
                for(String name:names)check(!name.isBlank()&&name.equals(name.strip()),"name in "+line);
                spellings.add(names);
            }
        }
        check(spellings.size()>=150,"cities "+spellings.size());
        // The clock, seen from outside the table.
        String[] clocks={"Ankara","2026-01-15T15:00","2026-07-15T15:00","Beijing","2026-01-15T20:00","2026-07-15T20:00","Munich","2026-01-15T13:00","2026-07-15T14:00",
            "New Delhi","2026-01-15T17:30","2026-07-15T17:30","San Francisco","2026-01-15T04:00","2026-07-15T05:00","Boston","2026-01-15T07:00","2026-07-15T08:00",
            "Barcelona","2026-01-15T13:00","2026-07-15T14:00","Osaka","2026-01-15T21:00","2026-07-15T21:00","Astana","2026-01-15T17:00","2026-07-15T17:00",
            "Wellington","2026-01-16T01:00","2026-07-16T00:00","Rio de Janeiro","2026-01-15T09:00","2026-07-15T09:00","Bali","2026-01-15T20:00","2026-07-15T20:00"};
        Ui.activate(Ui.Mode.EN);
        for(int i=0;i<clocks.length;i+=3){
            String name=clocks[i];var town=Zones.sorted().stream().filter(p->p.name().equals(name)).findFirst().orElseThrow(()->new AssertionError("no "+name));
            for(int half=1;half<3;half++)
                check(Instant.parse("2026-0"+(half==1?1:7)+"-15T12:00:00Z").atZone(ZoneId.of(town.zone())).toLocalDateTime().toString().equals(clocks[i+half]),"clock of "+name);
        }
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);boolean en=Ui.en();var card=card("world",new Properties());all(card,JButton.class).get(0).doClick(0);
            var search=all(card,JTextField.class).get(0);var list=list(card);var places=Zones.sorted(new Zones.Place("Europe/Istanbul"));
            var once=new HashSet<String>();for(var place:places)check(once.add(Gallery.normalized(place.name())+" "+ZoneId.of(place.zone()).getRules()),"listed twice "+place.name());
            for(String[] names:spellings){
                String shown=names[en&&names.length>1?1:0];
                for(String name:names){
                    search.setText(name.toLowerCase(Locale.ROOT));var found=new ArrayList<String>();
                    for(int i=0;i<list.getModel().getSize();i++)found.add(places.get(list.getModel().getElementAt(i)).name());
                    check(Collections.frequency(found,shown)==1,name+" in "+found);
                    check(found.get(0).equals(shown),"Enter after "+name+" takes "+found.get(0));
                }
            }
            search.setText("istanbul");check(list.getModel().getSize()==1,"a city of the database stays alone");
            search.setText(en?"Londra":"London");check(places.get(list.getModel().getElementAt(0)).name().equals(en?"London":"Londra"),"the other language");
            Tools.dispose(card);
        }
        Ui.activate(Ui.Mode.TR);
    }
    /** The Mac has the same cities below the same zones, letter by letter. */
    private static void sameOnTheMac() throws Exception {
        var file=java.nio.file.Path.of("Sources","Desk","Clocks","ClockTowns.swift");
        for(var at=java.nio.file.Path.of("").toAbsolutePath();at!=null;at=at.getParent())if(java.nio.file.Files.exists(at.resolve(file))){file=at.resolve(file);break;}
        String code=java.nio.file.Files.readString(file);int start=code.indexOf("table:[String]=[")+16;
        var there=new ArrayList<String>();var texts=java.util.regex.Pattern.compile("\"([^\"]*)\"").matcher(code.substring(start,code.indexOf(']',start)));
        while(texts.find())there.add(texts.group(1));
        for(int i=0;i<Math.max(there.size(),Zones.TOWNS.length);i++){
            String mac=i<there.size()?there.get(i):"nothing",here=i<Zones.TOWNS.length?Zones.TOWNS[i]:"nothing";
            check(mac.equals(here),"the Mac says "+mac+" for "+here);
        }
    }
    /** The city keeps its name in a saved layout, beside a zone that every version can read. */
    private static void kept() throws Exception {
        var data=new Properties();int[] saves={0};
        var view=(Tools.Card)Tools.create("world",data,()->saves[0]++,false);new Cards.Surface(view,0);
        find(view,0,"ankara");check(data.equals(Map.of("zone0","Europe/Istanbul","city0","Ankara"))&&saves[0]==1,"saved "+data);
        find(view,0,"izmir");check(data.getProperty("city0").equals("Izmir")&&saves[0]==2,"the same clock, another name "+data);
        find(view,0,"izmir");check(saves[0]==2,"nothing new, nothing saved");
        find(view,1,"munich");find(view,2,"yeni delhi");check(rows(view).equals(List.of("İzmir","Münih","Yeni Delhi")),"their own names "+rows(view));
        check(all(view,JLabel.class).stream().anyMatch(l->l.getToolTipText()!=null&&l.getToolTipText().startsWith("Münih  ·  UTC+")),"and on the pointer");
        // The arrows carry the name along, also past a city without one and between two rows with one clock.
        all(view,JButton.class).get(1).doClick(0);button(view,"Yukarı taşı").doClick(0);
        check(rows(view).equals(List.of("Münih","İzmir","Yeni Delhi"))&&data.getProperty("zone0").equals("Europe/Berlin")&&data.getProperty("city1").equals("Izmir"),"moved "+data);
        find(view,0,"istanbul");check(!data.containsKey("city0"),"a city of the database needs no name");int before=saves[0];
        all(view,JButton.class).get(0).doClick(0);button(view,"Aşağı taşı").doClick(0);
        check(rows(view).equals(List.of("İzmir","İstanbul","Yeni Delhi"))&&!data.containsKey("city1")&&saves[0]==before+1,"one clock, two names "+data);
        // Through the file and into the other language.
        var file=new java.io.ByteArrayOutputStream();data.storeToXML(file,null);var again=new Properties();again.loadFromXML(new java.io.ByteArrayInputStream(file.toByteArray()));
        Tools.dispose(view);var next=card("world",again);check(rows(next).equals(List.of("İzmir","İstanbul","Yeni Delhi")),"after a restart "+rows(next));
        Tools.dispose(next);Ui.activate(Ui.Mode.EN);next=card("world",again);check(rows(next).equals(List.of("Izmir","Istanbul","New Delhi")),"in English "+rows(next));
        find(next,1,"Cenevre");check(again.getProperty("city1").equals("Geneva")&&rows(next).get(1).equals("Geneva"),"one name is saved in both languages");
        Tools.dispose(next);Ui.activate(Ui.Mode.TR);
        // A version that does not know the names reads the zones alone.
        for(int i=0;i<3;i++)ZoneId.of(again.getProperty("zone"+i));
        // It may have changed a zone below a name, and a later one may know more names.
        var mixed=new Properties();mixed.putAll(Map.of("zone0","Asia/Tokyo","city0","Munich","zone1","Europe/Berlin","city1","Atlantis"));var saved=mixed.clone();
        next=card("world",mixed);check(rows(next).equals(List.of("Tokyo","Berlin","Tokyo"))&&mixed.equals(saved),"the zone counts "+rows(next)+mixed);Tools.dispose(next);
    }
    /** A layout from before the names of cities is read and left as it was. */
    private static void earlier(){
        for(var old:List.of(Map.<String,String>of(),Map.of("zone0","Asia/Calcutta","zone1","Asia/Shanghai","zone2","US/Pacific"),Map.of("zone1","Europe/Berlin"))){
            var data=new Properties();data.putAll(old);int[] saves={0};var view=(Tools.Card)Tools.create("world",data,()->saves[0]++,false);new Cards.Surface(view,0);
            var names=new ArrayList<String>();String[] first={"Europe/Istanbul","America/New_York","Asia/Tokyo"};
            for(int i=0;i<3;i++)names.add(Zones.city(old.getOrDefault("zone"+i,first[i])));
            check(rows(view).equals(names)&&data.equals(old)&&saves[0]==0,"earlier layout "+rows(view)+data);
            for(int i=0;i<3;i++){all(view,JButton.class).get(i).doClick(0);button(view,"Vazgeç").doClick(0);}
            check(rows(view).equals(names)&&data.equals(old)&&saves[0]==0,"looking changes nothing "+data);Tools.dispose(view);
        }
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
        check(Zones.sorted().get(list.getModel().getElementAt(0)).name().startsWith("A"),"names that begin with it come first");
        search.setText("ankaragücü");check(list.getModel().getSize()==0&&"Eşleşen öğe yok".equals(search.getAccessibleContext().getAccessibleDescription()),"nothing found is said");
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
        ((JMenuItem)TimeCards.more(view).getComponent(2)).doClick(0);check(says(surface,"Süre sıfırlansın mı?"),"asks");
        TimeCards.settleDeadline(view,System.currentTimeMillis()+120_000);check("done".equals(data.getProperty("time.state")),"over "+data);
        button(surface,"Sıfırla").doClick(0);check("idle".equals(data.getProperty("time.state")),"the answer counts "+data);TimeCards.dispose(view);
    }
    private static java.awt.image.BufferedImage drawn(JComponent part){
        var image=new java.awt.image.BufferedImage(part.getWidth(),part.getHeight(),java.awt.image.BufferedImage.TYPE_INT_ARGB);
        var g=image.createGraphics();part.paint(g);g.dispose();return image;
    }
    /** The first and the last column with ink. */
    private static int[] ends(JComponent part){
        var image=drawn(part);int first=-1,last=-1;
        for(int x=0;x<image.getWidth();x++)for(int y=0;y<image.getHeight();y++)if(image.getRGB(x,y)>>>24>60){if(first<0)first=x;last=x;break;}
        return new int[]{first,last};
    }
    /** The laps cover the card. The whole time stands in their head and goes on there. */
    private static void laps(){
        record Face(JComponent view,Cards.Surface surface,Properties data){
            static Face of(String carried,String laps){
                var data=new Properties();data.setProperty("time.carried",carried);data.setProperty("time.laps",laps);
                var view=TimeCards.create("stopwatch",data,()->{},false);var surface=new Cards.Surface(view,0);surface.setSize(Cards.size("stopwatch"));
                Cards.layout(surface);return new Face(view,surface,data);
            }
            void open(){InteractionTest.click(view,157,132);Cards.layout(surface);Cards.layout(surface);}
            String says(JComponent part){return part.getAccessibleContext().getAccessibleName();}
            JComponent total(){return all(surface,JComponent.class).stream().filter(part->part.getAccessibleContext()!=null&&says(part)!=null&&says(part).matches("(Toplam|Total) [0-9:.]+")).findFirst().orElseThrow();}
        }
        // Standing still it is the time of the card to the hundredth, in both languages.
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var still=Face.of("186510","61020,118000,170250");still.open();
            check(still.says(still.total()).equals(Ui.t("Toplam")+" 3:06.51"),"the time of the card "+still.says(still.total()));
            check(still.says(all(still.surface,CardSheet.class).get(0)).equals(Ui.t("Tur süreleri")),"the page keeps its name");TimeCards.dispose(still.view);
        }
        Ui.activate(Ui.Mode.TR);
        // No time is cut or runs into the title. Every time ends at the same place. All end with a 0, because another
        // digit has another shape in the same room.
        int right=-1;
        for(String time:List.of("0","71100","3599900","45296700","366000900","3599999900")){
            var face=Face.of(time,"");face.open();var total=face.total();int[] ends=ends(total);
            check(ends[0]>0&&ends[1]<total.getWidth()&&total.getHeight()<=30,"all of "+face.says(total)+" from "+ends[0]+" to "+ends[1]+" of "+total.getWidth());
            if(right<0)right=ends[1];check(Math.abs(ends[1]-right)<=1,"one edge, "+ends[1]+" and "+right);TimeCards.dispose(face.view);
        }
        var narrow=Face.of("671110","");var broad=Face.of("608080","");narrow.open();broad.open();
        check(Math.abs(ends(narrow.total())[0]-ends(broad.total())[0])<=3,"narrow digits move the time "+ends(narrow.total())[0]+" "+ends(broad.total())[0]);
        TimeCards.dispose(narrow.view);TimeCards.dispose(broad.view);
        // It runs with the watch and the page changes nothing that is stored.
        var running=Face.of("186510","61020,118000,170250");InteractionTest.click(running.view,56,56);running.open();
        var total=running.total();var stored=new Properties();stored.putAll(running.data);String first=running.says(total);var image=drawn(total);
        long until=System.nanoTime()+2_000_000_000L;while(first.equals(running.says(total))&&System.nanoTime()<until)Thread.onSpinWait();
        check(!first.equals(running.says(total)),"it stands at "+first);var later=drawn(total);boolean moved=false;
        for(int x=0;x<image.getWidth()&&!moved;x++)for(int y=0;y<image.getHeight()&&!moved;y++)moved=image.getRGB(x,y)!=later.getRGB(x,y);
        check(moved,"the picture stands at "+first);CardSheet.leave(running.surface);
        check(running.data.equals(stored)&&running.view.isVisible(),"the page changed "+running.data);TimeCards.dispose(running.view);
        // Nothing in the list takes the focus. The arrow and page keys reach every lap from the way out.
        var splits=new StringJoiner(",");for(int i=1;i<=14;i++)splits.add(""+i*10_000);
        var many=Face.of("150000",splits.toString());many.open();
        var page=all(many.surface,CardSheet.class).get(0);var bar=all(many.surface,JScrollPane.class).get(0).getVerticalScrollBar();int edge=ends(many.total())[1];
        press(page,"DOWN");int step=bar.getValue();check(step>0,"one row "+step);press(page,"UP");check(bar.getValue()==0,"and back");
        press(page,"PAGE_DOWN");check(bar.getValue()==3*step,"a page is what was seen "+bar.getValue()+" "+step);
        press(page,"END");check(bar.getValue()==bar.getMaximum()-bar.getVisibleAmount()&&bar.getValue()%step==0,"the first lap "+bar.getValue());
        check(ends(many.total())[1]==edge,"the head stays");press(page,"HOME");check(bar.getValue()==0,"the last lap");
        press(page,"ESCAPE");check(!CardSheet.open(many.surface),"Escape leaves");TimeCards.dispose(many.view);
    }
    public static void main(String[] args) throws Exception {
        SwingUtilities.invokeAndWait(()->{
            Ui.activate(Ui.Mode.TR);
            form();cities();zones();towns();earlier();
            try{kept();sameOnTheMac();}catch(Exception e){throw new AssertionError(e);}choices();reading();colors();goal();units();question();spoken();open();reset();laps();
            back("reading","https://example.org/a","https://example.org/b","https://example.org/c");
            back("tasks","0Bir","1İki","0Üç");back("apps","C:\\a.exe","C:\\b.exe","C:\\c.exe");back("files","C:\\a.txt","C:\\b.txt","C:\\c.txt");
            Ui.activate(Ui.Mode.EN);check(Zones.city("Europe/Istanbul").equals("Istanbul")&&Zones.city("America/New_York").equals("New York"),"English names");
        });
        System.out.println("Sheets · dates, cities, colors, goals, units, questions and undo in four lists, and the time above the laps passed");
    }
}
