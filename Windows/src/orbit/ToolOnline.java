package orbit;

import java.awt.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.time.*;
import java.util.List;
import java.util.*;
import java.util.concurrent.Callable;
import java.util.function.Consumer;
import javax.net.ssl.HttpsURLConnection;
import javax.swing.*;
import javax.xml.stream.*;
import static orbit.Tools.*;

/** Every request starts with a button press. No location services or account required. */
final class ToolOnline {
    static final Set<String> hosts=Set.of("www.ecb.europa.eu","geocoding-api.open-meteo.com","api.open-meteo.com");
    private static String read(String url) throws IOException {
        URI u=URI.create(url);
        if(!hosts.contains(u.getHost())||!"https".equals(u.getScheme()))throw new IOException();
        HttpsURLConnection connection=(HttpsURLConnection)u.toURL().openConnection();
        connection.setConnectTimeout(5500);connection.setReadTimeout(7500);connection.setUseCaches(false);
        connection.setInstanceFollowRedirects(false);
        try{
            if(connection.getResponseCode()!=200)throw new IOException();
            try(InputStream stream=connection.getInputStream()){
                byte[] data=stream.readNBytes(262145);if(data.length>262144)throw new IOException();
                return new String(data,StandardCharsets.UTF_8);
            }
        }finally{connection.disconnect();}
    }
    record City(String name,double lat,double lon) {
        public String toString(){return name;}
        City{
            if(name.isBlank()||!Double.isFinite(lat)||!Double.isFinite(lon)||Math.abs(lat)>90||Math.abs(lon)>180)throw new IllegalArgumentException();
        }
    }
    record Weather(double temp,int humidity,int wind,List<ForecastStrip.Hour> hours){}
    private static List<ForecastStrip.Hour> hourly(Map<?,?> root){
        if(!(root.get("hourly") instanceof Map<?,?> h) || !(h.get("time") instanceof List<?> times)
                || !(h.get("temperature_2m") instanceof List<?> temp) || !(h.get("precipitation_probability") instanceof List<?> rain)
                ||times.size()!=temp.size()||times.size()!=rain.size()||times.size()>12)return List.of();
        var hours=new ArrayList<ForecastStrip.Hour>();
        for(int i=0;i<times.size();i++){
            if(!(times.get(i) instanceof String stamp) || !(temp.get(i) instanceof Number value)
                    || !(rain.get(i) instanceof Number chance))return List.of();
            try{hours.add(new ForecastStrip.Hour(LocalDateTime.parse(stamp),value.doubleValue(),chance.intValue()));}
            catch(IllegalArgumentException|DateTimeException ex){return List.of();}
        }
        return List.copyOf(hours);
    }
    static List<City> cities(String json){
        Object rows=((Map<?,?>)new Json(json).value(0)).get("results");
        List<City> out=new ArrayList<>();
        if(rows instanceof List<?> list)for(Object row:list){
            if(!(row instanceof Map<?,?> m) || !(m.get("name") instanceof String name)
                ||!(m.get("latitude") instanceof Number lat)||!(m.get("longitude") instanceof Number lon))continue;
            if(m.get("admin1") instanceof String region && !name.equals(region))name+=", "+region;
            if(m.get("country") instanceof String country)name+=" · "+country;
            out.add(new City(name.replace("<","").replace(">",""),lat.doubleValue(),lon.doubleValue()));
        }
        return out;
    }
    static Weather weather(String json){
        Map<?,?> root=(Map<?,?>)new Json(json).value(0);Map<?,?> m=(Map<?,?>)root.get("current");
        return new Weather(((Number)m.get("temperature_2m")).doubleValue(),((Number)m.get("relative_humidity_2m")).intValue(),
            (int)Math.round(((Number)m.get("wind_speed_10m")).doubleValue()),hourly(root));
    }
    static Map<String,String> rates(String xml)throws Exception{
        XMLInputFactory factory=XMLInputFactory.newFactory();
        factory.setProperty(XMLInputFactory.SUPPORT_DTD,false);factory.setProperty(XMLInputFactory.IS_SUPPORTING_EXTERNAL_ENTITIES,false);
        XMLStreamReader reader=factory.createXMLStreamReader(new StringReader(xml));Map<String,String> out=new HashMap<>();
        try{
            while(reader.hasNext()){
                int type=reader.next();if(type==XMLStreamConstants.DTD)throw new IOException();
                if(type!=XMLStreamConstants.START_ELEMENT||!reader.getLocalName().equals("Cube"))continue;
                String date=reader.getAttributeValue(null,"time"),currency=reader.getAttributeValue(null,"currency");
                if(date!=null&&out.put("date",LocalDate.parse(date).toString())!=null)throw new IOException();
                if(currency!=null && Set.of("TRY","USD","GBP").contains(currency)){
                    double v=Double.parseDouble(reader.getAttributeValue(null,"rate"));
                    if(v<=0||!Double.isFinite(v)||out.put(currency,String.format(tr,"%.4f",v))!=null)throw new IOException();
                }
            }
        }finally{reader.close();}
        if(out.size()!=4)throw new IOException();return out;
    }
    static String rateDate(String value){
        try{return LocalDate.parse(value).format(Ui.pattern(Ui.monthFirst()?"MM/dd/uuuu":"dd.MM.uuuu"));}
        catch(DateTimeException invalid){return value;}
    }
    static String received(String timestamp){
        try{
            var local=Instant.ofEpochMilli(Long.parseLong(timestamp)).atZone(ZoneId.systemDefault());
            return Ui.t("Alındı ")+Ui.pattern(Ui.monthFirst()?"MM/dd ":"dd.MM ").format(local)+Ui.clock(local);
        }catch(IllegalArgumentException|DateTimeException invalid){return "";}
    }
    static String legacyReceipt(String value){
        if(!value.startsWith("Alındı"))return value;
        String raw=value.substring(6).strip();
        try{
            var date=LocalDateTime.parse(raw,ToolTime.date);
            return Ui.t("Alındı ")+Ui.pattern(Ui.monthFirst()?"MM/dd ":"dd.MM ").format(date)+Ui.clock(date);
        }catch(DateTimeException e){return Ui.t("Alındı ")+raw;}
    }
    static void saveRates(Card c,Map<String,String> data,long now){
        c.data.putAll(data);c.data.setProperty("received",Long.toString(now));c.changed.run();
    }
    // These fields are legacy, locale-independent stored strings.
    static String number(String value){
        return value.replace(',',java.text.DecimalFormatSymbols.getInstance(Ui.format()).getDecimalSeparator());
    }
    static String humidity(String value){
        String s=value.replace("Nem","").replace("%","").strip();
        return s.matches("[0-9]+")?Ui.t("Nem")+"  "+Ui.percent(s):value;
    }
    static String wind(String value){
        return value.replace("Rüzgâr",Ui.t("Rüzgâr")).replace("km/sa",Ui.t("km/sa"));
    }
    static void build(Card c){
        c.setBorder(BorderFactory.createEmptyBorder(14,18,14,18));
        JLabel title=text("",15,white),caption=text("",12,faint);
        JButton action=button("",()->{}),reload=button("Yenile",()->{});
        JPanel body=grid(1,1);
        boolean weather=c.kind.equals("weather");
        if(c.preview){
            c.data.setProperty("date",weather?"08.00":"2026-12-29");
            if(weather){
                c.data.setProperty("city","İstanbul");c.data.setProperty("temp","14°");
                c.data.setProperty("humidity","Nem  %62");c.data.setProperty("wind","Rüzgâr  9 km/sa");
                c.data.setProperty("hours",ForecastStrip.pack(ForecastStrip.examples()));
            }else{c.data.setProperty("TRY","44,20");c.data.setProperty("USD","1,08");c.data.setProperty("GBP","0,85");}
        }
        JLabel stamp=text("",12,faint);
        JButton credit=button("Open-Meteo ↗",()->{
            if(c.preview)return;
            c.async(()->{Desktop.getDesktop().browse(URI.create("https://open-meteo.com/en/license"));return true;},
                result->{},()->c.error(Ui.t("Tarayıcı açılamadı.")));
        });
        // A link and no command, so it has no plate.
        credit.setBorder(null);credit.setFont(CardStyle.font(Font.PLAIN,12));credit.setForeground(faint);credit.setBackground(new Color(0,0,0,0));
        String details="Open-Meteo · CC BY 4.0 · Değerler yuvarlandı. Kaynak ve lisans";
        Ui.tip(credit,details);
        // The name of the city is the way to another one.
        JButton place=heading(()->{});place.setVisible(false);
        JPanel lead=panel(new BorderLayout());lead.add(title);lead.add(place,BorderLayout.WEST);
        c.top(c.preview?title:row(lead,weather?row(action,reload):action));c.add(body);c.foot(row(caption,weather?credit:stamp));
        class Fetch{
            ForecastStrip strip;
            void show(){
                int point=strip==null?0:strip.selected();
                body.removeAll();
                boolean ready=!c.get("date","").isEmpty();
                credit.setVisible(weather && ready && !c.preview);
                String receipt=received(c.get("received",""));
                caption.setText(ready?(weather?(receipt.isBlank()?(c.preview?Ui.t("Alındı ")+Ui.clock(LocalTime.of(8,0)):legacyReceipt(c.get("date",""))):receipt):(c.preview?"":"ECB · ")+rateDate(c.get("date",""))):"");
                stamp.setText(receipt);
                if(weather){
                    String city=c.get("city",Ui.t("Hava durumu"));
                    String shortName=city.split("[,·]",2)[0].strip();
                    boolean chosen=ready&&!c.preview;
                    reload.setVisible(ready);action.setVisible(!chosen);title.setVisible(!chosen);place.setVisible(chosen);action.setText(Ui.t("Şehir seç"));
                    // The name takes what the button leaves.
                    int room=c.preview?284:chosen?258-reload.getPreferredSize().width:276-action.getPreferredSize().width;
                    title.setText(CardStyle.fit(title.getFontMetrics(title.getFont()),shortName,room));
                    place.setText(title.getText());place.setToolTipText(" "+city+" · "+Ui.t("Şehir seç"));
                    place.getAccessibleContext().setAccessibleName(city+", "+Ui.t("Şehir seç"));
                    title.setToolTipText(" "+city);title.getAccessibleContext().setAccessibleName(city);
                    if(ready){
                        var hours=ForecastStrip.unpack(c.get("hours",""));
                        if(hours.size()>1){
                            var overview=panel(new BorderLayout(12,0));
                            var now=panel(new BorderLayout(0,0));
                            var lines=panel(new GridLayout(2,1,0,1));
                            lines.add(text(humidity(c.get("humidity","")),12,faint));lines.add(text(wind(c.get("wind","")),12,faint));now.add(lines,BorderLayout.SOUTH);
                            // A three-digit wind reading in Turkish must keep its unit at every display scale.
                            int column=106;
                            for(Component line:lines.getComponents())if(line instanceof JLabel label){
                                var metrics=label.getFontMetrics(label.getFont());
                                column=Math.max(column,CardStyle.room(metrics,label.getText()));
                            }
                            column=Math.min(column,126);
                            String degrees=number(c.get("temp",""));
                            // As large as the room above the two lines allows, with the comma below the line.
                            double high=68-lines.getPreferredSize().height;int size=34;
                            for(;size>24;size--){
                                var m=title.getFontMetrics(font(size));
                                if(m.stringWidth(degrees)<=column&&m.getAscent()-m.getHeight()/2.+size*.17<=high/2)break;
                            }
                            now.add(text(degrees,size,white));
                            now.setPreferredSize(new Dimension(column,72));overview.add(now,BorderLayout.WEST);
                            strip=new ForecastStrip(c,hours);strip.select(point);overview.add(strip);body.add(overview);
                        }else body.add(grid(1,2,center(number(c.get("temp","")),33,white),grid(2,1,text(humidity(c.get("humidity","")),13,faint),text(wind(c.get("wind","")),13,faint))));
                    }else body.add(center("Tahmin için bir şehir seç",17,white));
                }else{
                    title.setText(Ui.t("1 EUR karşılığı"));action.setText(ready?Ui.t("Kurları yenile"):Ui.t("Kurları getir"));
                    // The first fetch is what this card waits for. After that the button only repeats it.
                    CardStyle.accent(action,ready?CardStyle.FIELD:CardStyle.MINT);caption.setForeground(CardLook.FAINT);
                    if(!ready){
                        body.add(center("TRY  ·  USD  ·  GBP",15,faint));
                        body.revalidate();body.repaint();return;
                    }
                    body.add(art((g,w,h)->rates(g,w,h,CardMotion.of(c).frame(true),code->number(c.get(code,"—")))));
                }
                body.revalidate();body.repaint();
            }
            void enabled(boolean on){action.setEnabled(on);reload.setEnabled(on);place.setEnabled(on);}
            <T> void run(Callable<T> work, Consumer<T> done){
                if(c.preview||c.busy())return;caption.setText(Ui.t("Bağlanıyor…"));enabled(false);
                c.async(work,data->{enabled(true);show();done.accept(data);},
                    ()->{enabled(true);show();
                        String date=c.get("date","").replace("Alındı  ","");
                        String receipt=received(c.get("received","")).replace(Ui.t("Alındı "),"");
                        if(date.isEmpty())caption.setText(Ui.t("Yenilenemedi. Tekrar dene."));
                        else if(weather)caption.setText(Ui.t("Yenilenemedi · ")+(receipt.isEmpty()?date:receipt));
                        else caption.setText(Ui.t("Yenilenemedi · ")+rateDate(date));
                        if(!weather)caption.setForeground(date.isEmpty()?CardLook.CRITICAL:CardLook.CAUTION);
                    });
            }
            void fetch(City city){
                run(()->weather(read("https://api.open-meteo.com/v1/forecast?latitude="+city.lat+"&longitude="+city.lon
                        +"&current=temperature_2m,relative_humidity_2m,wind_speed_10m"
                        +"&hourly=temperature_2m,precipitation_probability&forecast_hours=12&timezone=auto")),data->{
                    c.data.setProperty("hours",ForecastStrip.pack(data.hours));
                    c.data.setProperty("received",Long.toString(System.currentTimeMillis()));
                    c.data.setProperty("city",city.name);c.data.setProperty("lat",""+city.lat);c.data.setProperty("lon",""+city.lon);
                    c.data.setProperty("temp",String.format(tr,"%.1f°",data.temp));c.data.setProperty("humidity","Nem  %"+data.humidity);
                    c.data.setProperty("wind","Rüzgâr  "+data.wind+" km/sa");
                    c.data.setProperty("date","Alındı  "+ToolTime.date.format(LocalDateTime.now()));
                    c.changed.run();show();
                });
            }
            void search(){
                var name=input("","Şehir");
                CardSheet.form(c,"Şehir seç",name,"Şehrin adı ve koordinatları Open-Meteo’ya gider.","Ara",name,()->{
                    String query=name.getText().strip();
                    if(query.length()<2||query.length()>120)return "Şehir adını kontrol et.";
                    SwingUtilities.invokeLater(()->find(query));return null;
                });
            }
            void find(String query){
                run(()->cities(read("https://geocoding-api.open-meteo.com/v1/search?count=10&language="+(Ui.en()?"en":"tr")+"&name="+
                    URLEncoder.encode(query,StandardCharsets.UTF_8))),matches->{
                    if(matches.isEmpty()){caption.setText(Ui.t("Şehir bulunamadı"));return;}
                    CardSheet.choose(c,"Şehir seç",matches.stream().map(city->{
                        String[] parts=city.name.split("[,·]",2);
                        return new CardSheet.Choice(parts[0].strip(),parts.length>1?parts[1].strip():"");
                    }).toList(),-1,index->fetch(matches.get(index)));
                });
            }
        }
        if(!weather){
            c.setBorder(BorderFactory.createEmptyBorder(CardLook.INSET,CardLook.INSET,CardLook.INSET,CardLook.INSET));
            title.setFont(CardLook.Role.LABEL.font);title.setForeground(CardLook.QUIET);stamp.setForeground(CardLook.FAINT);
            c.speak(()->spokenRates(c));
        }
        Fetch f=new Fetch();f.show();
        Ui.on(c,()->{
            f.show();
            if(!action.isEnabled())caption.setText(Ui.t("Bağlanıyor…"));
        });
        action.addActionListener(e->{
            if(weather)f.search();
            else f.run(()->rates(read("https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")),data->{
                saveRates(c,data,System.currentTimeMillis());f.show();
            });
        });
        place.addActionListener(e->f.search());
        reload.addActionListener(e->{
            try{f.fetch(new City(c.get("city",""),Double.parseDouble(c.get("lat","")),Double.parseDouble(c.get("lon",""))));}
            catch(IllegalArgumentException ex){f.search();}
        });
    }

    private static final String[] CODES={"TRY","USD","GBP"};
    /** One rate leads as the number of the card. The two others stand beside it, from its upper edge down to its line. */
    static void rates(Graphics2D g,int w,int h,CardMotion motion,java.util.function.UnaryOperator<String> rate){
        var hero=CardLook.Role.HERO;var small=CardLook.Role.TITLE;var name=CardLook.Role.LABEL;
        double base=Math.round(h/2.+hero.size*.35),wide=0,names=0;
        for(int i=1;i<3;i++){
            wide=Math.max(wide,RollingDigits.width(g,small.font,rate.apply(CODES[i])));names=Math.max(names,CardLook.width(g,name,CODES[i]));
        }
        double left=w-wide-12-names;String first=rate.apply(CODES[0]);
        double whole=RollingDigits.width(g,hero.font,first)+3+CardStyle.font(Font.BOLD,17).getStringBounds(CODES[0],g.getFontRenderContext()).getWidth();
        // A long number gets smaller together with its unit.
        double fit=Math.min(1,(left-20)/whole);
        var lead=(Graphics2D)g.create();lead.translate(0,base);lead.scale(fit,fit);motion.appear(lead,motion.arrive(0,3),0,-hero.size*.35);
        motion.number(lead,CODES[0],hero,hero.color,first,CODES[0],0,0);lead.dispose();
        for(int i=1;i<3;i++){
            var row=(Graphics2D)g.create();double y=base-21*(2-i);motion.appear(row,motion.arrive(i,3),w,y-5);
            CardLook.text(row,name,CODES[i],left,y);
            String value=rate.apply(CODES[i]);motion.number(row,CODES[i],small,small.color,value,w-RollingDigits.width(row,small.font,value),y);row.dispose();
        }
    }
    /** What the painted numbers say, for whoever cannot see them. */
    private static String spokenRates(Card c){
        if(c.get("date","").isEmpty())return Tools.name(c.kind);
        var words=new StringJoiner(", ",Ui.t("1 EUR karşılığı")+" ","");
        for(String code:CODES)words.add(number(c.get(code,"—"))+" "+code);
        return words.toString();
    }

    /** Bounded decoder for the Open-Meteo response. No evaluation or reflection. */
    private static final class Json{
        final String text;int i;
        Json(String text){this.text=text;}
        void spaces(){while(i<text.length()&&Character.isWhitespace(text.charAt(i)))i++;}
        boolean take(char c){spaces();if(i>=text.length()||text.charAt(i)!=c)return false;i++;return true;}
        void expect(char c){if(!take(c))throw new IllegalArgumentException();}
        String string(){
            expect('"');StringBuilder s=new StringBuilder();
            while(i<text.length()){
                char c=text.charAt(i++);if(c=='"')return s.toString();
                if(c=='\\'){
                    c=text.charAt(i++);
                    if(c=='u'){c=(char)Integer.parseInt(text.substring(i,i+4),16);i+=4;}
                    else if(c=='n'||c=='t'||c=='r'||c=='b'||c=='f')c=' ';
                    else if(c!='"'&&c!='/'&&c!='\\')throw new IllegalArgumentException();
                }
                s.append(c);
            }
            throw new IllegalArgumentException();
        }
        Object value(int depth){
            if(depth>18)throw new IllegalArgumentException();
            if(take('{')){
                Map<String,Object> obj=new HashMap<>();if(take('}'))return obj;
                do{String key=string();expect(':');obj.put(key,value(depth+1));}while(take(','));
                expect('}');return obj;
            }
            if(take('[')){
                List<Object> list=new ArrayList<>();if(take(']'))return list;
                do{list.add(value(depth+1));}while(take(','));expect(']');return list;
            }
            if(text.charAt(i)=='"')return string();
            if(text.startsWith("null",i)){i+=4;return null;}
            if(text.startsWith("true",i)){i+=4;return true;}
            if(text.startsWith("false",i)){i+=5;return false;}
            int start=i;while(i<text.length()&&"-+.eE0123456789".indexOf(text.charAt(i))>=0)i++;
            double n=Double.parseDouble(text.substring(start,i));if(!Double.isFinite(n))throw new IllegalArgumentException();return n;
        }
    }
}
