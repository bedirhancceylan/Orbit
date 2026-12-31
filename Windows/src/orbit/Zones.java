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
    /** Well-known cities that are no names of the database, below the zone whose clock they have.
     * One reads "Turkish=English=another spelling", a name that is the same in both stands alone.
     * The English name is what a layout keeps, so it stays as it is once it was released.
     * ClockTowns.swift holds the same list for the Mac. */
    static final String[] TOWNS={
        "Europe/Istanbul","Ankara|İzmir=Izmir|Bursa|Antalya|Adana|Konya|Gaziantep|Şanlıurfa|Kocaeli=Kocaeli=İzmit|Mersin|Diyarbakır|Hatay=Hatay=Antakya|Manisa|Kayseri|Samsun|Balıkesir|Kahramanmaraş|Van|Aydın|Tekirdağ|Sakarya=Sakarya=Adapazarı|Denizli|Muğla|Eskişehir|Mardin|Trabzon|Ordu|Malatya|Erzurum",
        "Asia/Famagusta","Girne=Kyrenia","Asia/Nicosia","Limasol=Limassol|Larnaka=Larnaca",
        "Europe/Berlin","Münih=Munich=München|Hamburg|Frankfurt|Köln=Cologne|Stuttgart|Düsseldorf|Dortmund|Essen|Leipzig|Dresden|Hannover=Hanover|Nürnberg=Nuremberg|Bremen",
        "Europe/Paris","Lyon|Marsilya=Marseille|Nice|Toulouse|Strazburg=Strasbourg|Bordeaux",
        "Europe/Rome","Milano=Milan|Napoli=Naples|Torino=Turin|Floransa=Florence=Firenze|Venedik=Venice=Venezia|Bologna",
        "Europe/Madrid","Barselona=Barcelona|Valensiya=Valencia|Sevilla=Seville","Europe/Lisbon","Porto",
        "Europe/London","Manchester|Birmingham|Liverpool|Edinburgh|Glasgow",
        "Europe/Amsterdam","Rotterdam|Lahey=The Hague=Den Haag|Eindhoven|Utrecht","Europe/Brussels","Anvers=Antwerp=Antwerpen",
        "Europe/Zurich","Cenevre=Geneva=Genève|Basel|Bern|Lozan=Lausanne","Europe/Vienna","Salzburg|Innsbruck",
        "Europe/Warsaw","Krakov=Krakow|Gdansk","Europe/Stockholm","Göteborg=Gothenburg|Malmö","Europe/Oslo","Bergen",
        "Europe/Athens","Selanik=Thessaloniki","Europe/Sofia","Filibe=Plovdiv|Varna|Burgaz=Burgas","Europe/Bucharest","Köstence=Constanta",
        "Europe/Belgrade","Priştine=Pristina","Europe/Sarajevo","Mostar","Europe/Skopje","Ohri=Ohrid","Europe/Zagreb","Dubrovnik",
        "Europe/Kyiv","Odessa=Odesa|Harkiv=Kharkiv|Lviv","Europe/Moscow","St. Petersburg=St. Petersburg=Saint Petersburg|Kazan|Soçi=Sochi",
        "Asia/Baku","Gence=Ganja|Nahçıvan=Nakhchivan","Asia/Tbilisi","Batum=Batumi","Asia/Almaty","Astana|Çimkent=Shymkent","Asia/Samarkand","Buhara=Bukhara",
        "Asia/Tehran","Tebriz=Tabriz|İsfahan=Isfahan|Meşhed=Mashhad|Şiraz=Shiraz","Asia/Baghdad","Erbil|Kerkük=Kirkuk|Musul=Mosul|Basra",
        "Asia/Damascus","Halep=Aleppo","Asia/Jerusalem","Hayfa=Haifa",
        "Asia/Riyadh","Mekke=Mecca=Makkah|Medine=Medina=Madinah|Cidde=Jeddah","Asia/Dubai","Abu Dabi=Abu Dhabi|Şarika=Sharjah","Asia/Qatar","Doha",
        "Africa/Cairo","İskenderiye=Alexandria|Şarm El Şeyh=Sharm El Sheikh|Hurgada=Hurghada","Africa/Casablanca","Marakeş=Marrakesh=Marrakech|Rabat",
        "Africa/Johannesburg","Cape Town","Africa/Lagos","Abuja",
        "Asia/Kolkata","Yeni Delhi=New Delhi|Mumbai=Mumbai=Bombay|Bangalore=Bangalore=Bengaluru|Chennai=Chennai=Madras|Haydarabad=Hyderabad","Asia/Karachi","İslamabad=Islamabad|Lahor=Lahore",
        "Asia/Shanghai","Pekin=Beijing=Peking|Guangzhou=Guangzhou=Canton|Shenzhen|Chengdu|Wuhan","Asia/Tokyo","Osaka|Kyoto|Hiroşima=Hiroshima|Nagoya","Asia/Seoul","Busan",
        "Asia/Bangkok","Phuket","Asia/Ho_Chi_Minh","Hanoi","Asia/Makassar","Bali","Pacific/Auckland","Wellington",
        "America/New_York","Washington=Washington=Washington DC|Boston|Miami|Philadelphia|Atlanta|Orlando","America/Chicago","Houston|Dallas|Austin|New Orleans","America/Denver","Salt Lake City",
        "America/Los_Angeles","San Francisco|Las Vegas|Seattle|San Diego","America/Toronto","Ottawa|Quebec","America/Edmonton","Calgary",
        "America/Sao_Paulo","Rio de Janeiro|Brasilia","America/Bogota","Medellin","America/Guayaquil","Quito"};
    private record Town(String zone,String turkish,String words){}
    private static final Map<String,Town> TOWN=new LinkedHashMap<>();
    static {
        for(int i=0;i<TOWNS.length;i+=2)for(String names:TOWNS[i+1].split("\\|")){
            String[] name=names.split("=");TOWN.put(name[name.length>1?1:0],new Town(TOWNS[i],name[0],String.join(" ",name)));
        }
    }
    /** What one row of the card shows: a zone, and the town where it goes by another name than the zone. */
    record Place(String zone,String town){
        /** A town that is unknown, or that an earlier version left beside another zone, does not count. */
        Place{if(town!=null&&(!TOWN.containsKey(town)||!TOWN.get(town).zone.equals(zone)))town=null;}
        Place(String zone){this(zone,null);}
        String name(){return town==null?city(zone):Ui.en()?town:TOWN.get(town).turkish;}
        /** What makes two places one for a person: the name that is shown and the same clock. */
        private Object same(){return List.of(name(),ZoneId.of(zone).getRules());}
        CardSheet.Choice choice(Instant at){
            var id=ZoneId.of(zone);
            // The names of both languages. A town does not answer to the city that names its zone.
            String words=town==null?zone.replace('_',' ').replace('/',' ')+" "+TURKISH.getOrDefault(plain(zone),""):
                zone.substring(0,zone.indexOf('/'))+" "+TOWN.get(town).words;
            return new CardSheet.Choice(name(),offset(id,at)+"  ·  "+Ui.clock(at.atZone(id)),words+" "+id.getDisplayName(TextStyle.FULL,Ui.words()));
        }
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
        String name=plain(id);
        return Ui.en()?name:TURKISH.getOrDefault(name,name);
    }
    private static String plain(String id){return id.substring(id.lastIndexOf('/')+1).replace('_',' ');}
    /** "UTC+3", with minutes only where a place has them. */
    static String offset(ZoneId zone,Instant at){
        int seconds=zone.getRules().getOffset(at).getTotalSeconds(),minutes=Math.abs(seconds)/60;
        if(seconds==0)return "UTC";
        return "UTC"+(seconds<0?"−":"+")+minutes/60+(minutes%60==0?"":":%02d".formatted(minutes%60));
    }
    /** The clock of this computer in words: "İstanbul · UTC+3". */
    static String here(ZoneId zone,Instant at){return here(new Place(zone.getId()),at);}
    static String here(Place place,Instant at){
        String city=place.name(),offset=offset(ZoneId.of(place.zone),at);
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
    static List<Place> sorted(Place... saved){
        var order=java.text.Collator.getInstance(Ui.words());
        var places=new LinkedHashMap<Object,Place>();
        for(var place:saved)places.putIfAbsent(place.same(),place);
        for(String id:all()){var place=new Place(id);places.putIfAbsent(place.same(),place);}
        var known=ZoneId.getAvailableZoneIds();
        TOWN.forEach((name,town)->{
            if(!known.contains(town.zone))return;
            var place=new Place(town.zone,name);places.putIfAbsent(place.same(),place);
        });
        var names=new ArrayList<>(places.values());names.sort(Comparator.comparing(Place::name,order));return names;
    }
}
