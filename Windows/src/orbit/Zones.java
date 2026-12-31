package orbit;

import java.time.*;
import java.time.format.TextStyle;
import java.util.*;

/** Cities for people instead of the identifiers of the time zone database. */
final class Zones {
    private Zones(){}
    // Only names that Turkish writes differently, everything else is the name of the database.
    private static final Map<String,String> TURKISH=new HashMap<>();
    static {
        String[] pairs={"Istanbul","İstanbul","London","Londra","Paris","Paris","Rome","Roma","Athens","Atina","Vienna","Viyana","Brussels","Brüksel","Copenhagen","Kopenhag",
            "Warsaw","Varşova","Prague","Prag","Budapest","Budapeşte","Bucharest","Bükreş","Sofia","Sofya","Belgrade","Belgrad","Sarajevo","Saraybosna","Zurich","Zürih",
            "Moscow","Moskova","Kyiv","Kiev","Kiev","Kiev","Lisbon","Lizbon","Nicosia","Lefkoşa","Baku","Bakü","Tbilisi","Tiflis","Yerevan","Erivan","Tehran","Tahran",
            "Baghdad","Bağdat","Damascus","Şam","Beirut","Beyrut","Jerusalem","Kudüs","Cairo","Kahire","Riyadh","Riyad","Kuwait","Kuveyt","Qatar","Katar","Tashkent","Taşkent",
            "Kabul","Kabil","Karachi","Karaçi","Kolkata","Kalküta","Calcutta","Kalküta","Dhaka","Dakka","Shanghai","Şanghay","Seoul","Seul","Singapore","Singapur","Jakarta","Cakarta",
            "Hong Kong","Hong Kong","Sydney","Sidney","Addis Ababa","Addis Ababa","Algiers","Cezayir","Tunis","Tunus","Tripoli","Trablus","Casablanca","Kazablanka","Mexico City","Meksiko","Havana","Havana",
            "Skopje","Üsküp","Podgorica","Podgoritsa","Tirane","Tiran","Chisinau","Kişinev","Luxembourg","Lüksemburg","Monaco","Monako","Vatican","Vatikan","Stockholm","Stokholm","Tallinn","Tallin",
            "Astrakhan","Astrahan","Famagusta","Gazimağusa","Gaza","Gazze","Hebron","El Halil","Bahrain","Bahreyn","Muscat","Maskat","Almaty","Almatı","Bishkek","Bişkek","Ashgabat","Aşkabat",
            "Dushanbe","Duşanbe","Samarkand","Semerkant","Ulaanbaatar","Ulanbator","Urumqi","Urumçi","Macau","Makao","Kathmandu","Katmandu","Colombo","Kolombo","Maldives","Maldivler",
            "Khartoum","Hartum","Mogadishu","Mogadişu","Djibouti","Cibuti","Accra","Akra","Kinshasa","Kinşasa","Ndjamena","Encemine","Canary","Kanarya","Jamaica","Jamaika","Puerto Rico","Porto Riko","Costa Rica","Kosta Rika","Caracas","Karakas"};
        for(int i=0;i<pairs.length;i+=2)TURKISH.put(pairs[i],pairs[i+1]);
    }
    /** Identifiers of earlier years, each with the one that took its place. */
    private static final String[] RENAMED={"Asia/Istanbul","Europe/Istanbul","Europe/Kiev","Europe/Kyiv","Europe/Uzhgorod","Europe/Kyiv","Europe/Zaporozhye","Europe/Kyiv","Asia/Calcutta","Asia/Kolkata",
        "Asia/Dacca","Asia/Dhaka","Asia/Saigon","Asia/Ho_Chi_Minh","Asia/Katmandu","Asia/Kathmandu","Asia/Rangoon","Asia/Yangon","Asia/Thimbu","Asia/Thimphu","Asia/Macao","Asia/Macau",
        "Asia/Ulan_Bator","Asia/Ulaanbaatar","Asia/Ujung_Pandang","Asia/Makassar","Asia/Ashkhabad","Asia/Ashgabat","Asia/Chungking","Asia/Chongqing","Asia/Kashgar","Asia/Urumqi",
        "Africa/Asmera","Africa/Asmara","Atlantic/Faeroe","Atlantic/Faroe","America/Godthab","America/Nuuk","America/Coral_Harbour","America/Atikokan","America/Porto_Acre","America/Rio_Branco",
        "America/Virgin","America/St_Thomas","America/Fort_Wayne","America/Indiana/Indianapolis","America/Knox_IN","America/Indiana/Knox","America/Rosario","America/Argentina/Cordoba",
        "America/Argentina/ComodRivadavia","America/Argentina/Catamarca","America/Atka","America/Adak","America/Santa_Isabel","America/Tijuana","America/Ensenada","America/Tijuana","America/Shiprock","America/Denver",
        "Pacific/Truk","Pacific/Chuuk","Pacific/Yap","Pacific/Chuuk","Pacific/Ponape","Pacific/Pohnpei","Pacific/Enderbury","Pacific/Kanton","Pacific/Samoa","Pacific/Pago_Pago","Pacific/Johnston","Pacific/Honolulu"};
    static String city(String id){
        if(id.equals("Z")||id.endsWith("/UTC")||id.equals("UTC")||id.equals("GMT")||id.endsWith("/GMT"))return "UTC";
        String name=id.substring(id.lastIndexOf('/')+1).replace('_',' ');
        return Ui.en()?name:TURKISH.getOrDefault(name,name);
    }
    /** What makes two identifiers one place for a person: the name that is shown and the same clock. */
    private static Object place(String id){return List.of(city(id),ZoneId.of(id).getRules());}
    /** "UTC+3", with minutes only where a place has them. */
    static String offset(ZoneId zone,Instant at){
        int seconds=zone.getRules().getOffset(at).getTotalSeconds(),minutes=Math.abs(seconds)/60;
        if(seconds==0)return "UTC";
        return "UTC"+(seconds<0?"−":"+")+minutes/60+(minutes%60==0?"":":%02d".formatted(minutes%60));
    }
    /** The clock of this computer in words: "İstanbul · UTC+3". */
    static String here(ZoneId zone,Instant at){
        String city=city(zone.getId()),offset=offset(zone,at);
        return city.equals(offset)?city:city+"  ·  "+offset;
    }
    private static List<String> cities;
    /** Real places and UTC, without the old and technical names. */
    static synchronized List<String> all(){
        if(cities!=null)return cities;
        var kept=new ArrayList<String>(List.of("Etc/UTC"));var known=new HashSet<Object>();
        var ids=new TreeSet<>(ZoneId.getAvailableZoneIds());
        for(int i=0;i<RENAMED.length;i+=2)if(ids.contains(RENAMED[i+1]))ids.remove(RENAMED[i]);
        // Two names of one city with the same clock, like the short and the long one of Buenos Aires, are one place.
        for(String id:ids)
            if(id.matches("(Africa|America|Antarctica|Arctic|Asia|Atlantic|Australia|Europe|Indian|Pacific)/.+")
                    // The states of Australia are old names for the clocks of its cities.
                    &&!id.matches("Australia/(ACT|LHI|NSW|North|Queensland|South|Tasmania|Victoria|West|Yancowinna)")
                    &&known.add(List.of(id.substring(id.lastIndexOf('/')+1),ZoneId.of(id).getRules())))kept.add(id);
        return cities=List.copyOf(kept);
    }
    /** For the page that chooses one, sorted by the names that are shown. What a person has saved
     * always stands in it, in the place of a twin or, for an old or technical name, in addition. */
    static List<String> sorted(String... saved){
        var order=java.text.Collator.getInstance(Ui.words());
        var places=new LinkedHashMap<Object,String>();
        for(String id:saved)places.putIfAbsent(place(id),id);
        for(String id:all())places.putIfAbsent(place(id),id);
        var names=new ArrayList<>(places.values());names.sort(Comparator.comparing(Zones::city,order));return names;
    }
    static CardSheet.Choice choice(String id,Instant at){
        var zone=ZoneId.of(id);
        return new CardSheet.Choice(city(id),offset(zone,at)+"  ·  "+Ui.clock(at.atZone(zone)),id.replace('_',' ').replace('/',' ')+" "+zone.getDisplayName(TextStyle.FULL,Ui.words()));
    }
}
