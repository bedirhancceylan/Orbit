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
            "Hong Kong","Hong Kong","Sydney","Sidney","Addis Ababa","Addis Ababa","Algiers","Cezayir","Tunis","Tunus","Tripoli","Trablus","Casablanca","Kazablanka","Mexico City","Meksiko","Havana","Havana"};
        for(int i=0;i<pairs.length;i+=2)TURKISH.put(pairs[i],pairs[i+1]);
    }
    static String city(String id){
        if(id.equals("Z")||id.endsWith("/UTC")||id.equals("UTC")||id.equals("GMT")||id.endsWith("/GMT"))return "UTC";
        String name=id.substring(id.lastIndexOf('/')+1).replace('_',' ');
        return Ui.en()?name:TURKISH.getOrDefault(name,name);
    }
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
    /** Real places only, without the old and technical names. */
    static synchronized List<String> all(){
        if(cities!=null)return cities;
        var kept=new ArrayList<String>();var known=new HashSet<Object>();
        // Two names of one city with the same clock, like the old and the new one of Buenos Aires, are one place.
        for(String id:new TreeSet<>(ZoneId.getAvailableZoneIds()))
            if(id.matches("(Africa|America|Antarctica|Asia|Atlantic|Australia|Europe|Indian|Pacific)/.+")
                    // The states of Australia are old names for the clocks of its cities.
                    &&!id.matches("Australia/(ACT|LHI|NSW|North|Queensland|South|Tasmania|Victoria|West|Yancowinna)")
                    &&known.add(List.of(id.substring(id.lastIndexOf('/')+1),ZoneId.of(id).getRules())))kept.add(id);
        return cities=List.copyOf(kept);
    }
    /** For the page that chooses one, sorted by the names that are shown. */
    static List<String> sorted(){
        var order=java.text.Collator.getInstance(Ui.words());
        var names=new ArrayList<>(all());names.sort(Comparator.comparing(Zones::city,order));return names;
    }
    static CardSheet.Choice choice(String id,Instant at){
        var zone=ZoneId.of(id);
        return new CardSheet.Choice(city(id),offset(zone,at)+"  ·  "+Ui.clock(at.atZone(zone)),id.replace('_',' ').replace('/',' ')+" "+zone.getDisplayName(TextStyle.FULL,Ui.words()));
    }
}
