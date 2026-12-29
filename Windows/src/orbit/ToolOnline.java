package orbit;

import java.awt.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.time.*;
import java.time.format.DateTimeFormatter;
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
                if(date!=null)out.put("date",LocalDate.parse(date).toString());
                if(currency!=null && Set.of("TRY","USD","GBP").contains(currency)){
                    double v=Double.parseDouble(reader.getAttributeValue(null,"rate"));
                    if(v<=0||!Double.isFinite(v))throw new IOException();out.put(currency,String.format(tr,"%.4f",v));
                }
            }
        }finally{reader.close();}
        if(out.size()!=4)throw new IOException();return out;
    }
    static void build(Card c){
        JLabel title=text("",15,white),caption=text("",12,faint);
        JButton action=button("",()->{}),reload=button("Yenile",()->{});
        JPanel body=grid(1,1);
        boolean weather=c.kind.equals("weather");
        if(c.preview){
            c.data.setProperty("date",weather?"08.00 · Örnek":"Örnek kurlar");
            if(weather){
                c.data.setProperty("city","İstanbul");c.data.setProperty("temp","14°");
                c.data.setProperty("humidity","Nem  %62");c.data.setProperty("wind","Rüzgâr  9 km/sa");
                c.data.setProperty("hours",ForecastStrip.pack(ForecastStrip.examples()));
            }else{c.data.setProperty("TRY","44,20");c.data.setProperty("USD","1,08");c.data.setProperty("GBP","0,85");}
        }
        JButton credit=button("Open-Meteo ↗",()->{
            if(c.preview)return;
            c.async(()->{Desktop.getDesktop().browse(URI.create("https://open-meteo.com/en/license"));return true;},
                result->{},()->c.error("Tarayıcı açılamadı."));
        });
        credit.setBorder(BorderFactory.createEmptyBorder(2,4,2,4));credit.setFont(font(11));credit.setForeground(faint);
        String details="Open-Meteo · CC BY 4.0 · Değerler yuvarlandı. Kaynak ve lisans";
        credit.setToolTipText(details);credit.getAccessibleContext().setAccessibleName(details);
        c.top(row(title,weather?row(action,reload):action));c.add(body);c.foot(row(caption,credit));
        class Fetch{
            void show(){
                body.removeAll();
                boolean ready=!c.get("date","").isEmpty();
                credit.setVisible(weather && ready && !c.preview);
                caption.setText(ready?(weather?"":"ECB   ·   ")+c.get("date",""):"");
                if(weather){
                    title.setText(c.get("city","Hava durumu"));reload.setVisible(ready);action.setText("Şehir seç");
                    if(ready){
                        var hours=ForecastStrip.unpack(c.get("hours",""));
                        if(hours.size()>1){
                            var overview=panel(new BorderLayout(12,0));
                            var now=panel(new BorderLayout(0,0));
                            now.add(text(c.get("temp",""),30,white));
                            now.add(grid(2,1,text(c.get("humidity",""),12,blue),text(c.get("wind",""),12,faint)),BorderLayout.SOUTH);
                            now.setPreferredSize(new Dimension(110,72));overview.add(now,BorderLayout.WEST);
                            overview.add(new ForecastStrip(c,hours));body.add(overview);
                        }else body.add(grid(1,2,center(c.get("temp",""),33,white),grid(2,1,text(c.get("humidity",""),13,blue),text(c.get("wind",""),13,faint))));
                    }else body.add(center("Tahmin için bir şehir seç",17,blue));
                }else{
                    title.setText("1 EUR karşılığı");action.setText(ready?"Kurları yenile":"Kurları getir");
                    JPanel cols=grid(1,3);
                    for(String code:new String[]{"TRY","USD","GBP"})cols.add(grid(2,1,center(code,13,blue),center(c.get(code,"—"),18,white)));
                    body.add(cols);
                }
                body.revalidate();body.repaint();
            }
            void enabled(boolean on){action.setEnabled(on);reload.setEnabled(on);}
            <T> void run(Callable<T> work, Consumer<T> done){
                if(c.preview)return;caption.setText("Bağlanıyor…");enabled(false);
                c.async(work,data->{enabled(true);show();done.accept(data);},
                    ()->{enabled(true);show();
                        String date=c.get("date","").replace("Alındı  ","");
                        caption.setText(date.isEmpty()?"Yenilenemedi. Tekrar dene.":"Çevrimdışı  ·  "+date);
                    });
            }
            void fetch(City city){
                run(()->weather(read("https://api.open-meteo.com/v1/forecast?latitude="+city.lat+"&longitude="+city.lon
                        +"&current=temperature_2m,relative_humidity_2m,wind_speed_10m"
                        +"&hourly=temperature_2m,precipitation_probability&forecast_hours=12&timezone=auto")),data->{
                    c.data.setProperty("hours",ForecastStrip.pack(data.hours));
                    c.data.setProperty("city",city.name);c.data.setProperty("lat",""+city.lat);c.data.setProperty("lon",""+city.lon);
                    c.data.setProperty("temp",String.format(tr,"%.1f°",data.temp));c.data.setProperty("humidity","Nem  %"+data.humidity);
                    c.data.setProperty("wind","Rüzgâr  "+data.wind+" km/sa");
                    c.data.setProperty("date","Alındı  "+ToolTime.date.format(LocalDateTime.now()));
                    c.changed.run();show();
                });
            }
            void search(){
                String query=c.ask("Şehir adı ve seçtiğin şehrin koordinatları Open-Meteo’ya gönderilir.","");
                if(query==null||query.isBlank())return;
                if(query.strip().length()<2||query.length()>120){c.error("Şehir adını kontrol et.");return;}
                run(()->cities(read("https://geocoding-api.open-meteo.com/v1/search?count=10&language=tr&name="+
                    URLEncoder.encode(query.strip(),StandardCharsets.UTF_8))),matches->{
                    if(matches.isEmpty()){caption.setText("Şehir bulunamadı");return;}
                    Object city=JOptionPane.showInputDialog(c,"Sonuçlar","Şehir seç",JOptionPane.PLAIN_MESSAGE,null,matches.toArray(),matches.get(0));
                    if(city instanceof City match)fetch(match);
                });
            }
        }
        Fetch f=new Fetch();f.show();
        action.addActionListener(e->{
            if(weather)f.search();
            else f.run(()->rates(read("https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")),data->{
                c.data.putAll(data);c.changed.run();f.show();
            });
        });
        reload.addActionListener(e->{
            try{f.fetch(new City(c.get("city",""),Double.parseDouble(c.get("lat","")),Double.parseDouble(c.get("lon",""))));}
            catch(IllegalArgumentException ex){f.search();}
        });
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
