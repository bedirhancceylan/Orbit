import Foundation

/// Well-known cities that are no names of the time zone database, below the
/// zone whose clock they have. A place is a zone alone or, inside the app, a
/// zone with a town as in "Europe/Istanbul#Ankara". A layout keeps the two
/// apart, so an earlier version reads the zone and shows the same time.
enum ClockTowns {
    /// "Turkish=English=another spelling". A name that is the same in both
    /// stands alone. Zones.java holds the same list and a test there compares
    /// them. The English name is what a layout keeps, so it stays as it is.
    static let table:[String]=[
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
        "America/Sao_Paulo","Rio de Janeiro|Brasilia","America/Bogota","Medellin","America/Guayaquil","Quito"
    ]
    struct Town {
        let zone:String
        let turkish:String
        let english:String
        let words:String
        var place:String {zone+"#"+english}
        var name:String {orbitText(turkish,english)}
    }
    static let all:[Town]=stride(from:0,to:table.count-1,by:2).flatMap {i in
        table[i+1].split(separator:"|").map {line in
            let names=line.split(separator:"=").map(String.init)
            return Town(zone:table[i],turkish:names[0],english:names.count>1 ? names[1]:names[0],
                        words:names.joined(separator:" "))
        }
    }.filter{TimeZone(identifier:$0.zone) != nil}
    private static let known=Dictionary(uniqueKeysWithValues:all.map{($0.place,$0)})

    static func town(_ place:String)->Town? {known[place]}
    static func zone(_ place:String)->String {String(place.prefix{$0 != "#"})}
    /// A town that is unknown, or that an earlier version left beside another
    /// zone, does not count.
    static func place(_ zone:String,_ town:String?)->String {
        guard let town,let match=known[zone+"#"+town] else{return zone}
        return match.place
    }

    /// One place in two options.
    static func read(_ options:[String:String],_ key:String,_ name:String)->String? {
        options[key].map{place($0,options[name])}
    }
    static func write(_ place:String?,_ options:inout [String:String],_ key:String,_ name:String) {
        options[key]=place.map(zone)
        options[name]=place.flatMap(town)?.english
    }

    static func day(_ options:[String:String])->String? {read(options,"pZone","pCity")}
    static func setDay(_ place:String,_ options:inout [String:String]) {
        write(place.isEmpty ? nil:place,&options,"pZone","pCity")
    }

    /// The rows of the world clock. "zones" keeps each zone once, which is all
    /// that an earlier version knows and shows. "cities" exists only beside a
    /// town and keeps every row. Whatever "zones" says since then counts.
    static func rows(_ options:[String:String],preview:Bool=false)->[String] {
        let zones=ClockZones.names(options["zones"],preview:preview)
        guard let saved=options["cities"] else{return zones}
        var seen=Set<String>()
        let kept=saved.split(separator:",").map {entry in
            let parts=entry.split(separator:"#",maxSplits:1).map(String.init)
            return place(parts.first ?? "",parts.count>1 ? parts[1]:nil)
        }.filter{zones.contains(zone($0)) && seen.insert($0).inserted}
        let covered=Set(kept.map(zone))
        return kept+zones.filter{!covered.contains($0)}
    }
    static func setRows(_ rows:[String],_ options:inout [String:String]) {
        var seen=Set<String>()
        options["zones"]=rows.map(zone).filter{seen.insert($0).inserted}.joined(separator:",")
        options["cities"]=rows.contains{town($0) != nil} ? rows.joined(separator:","):nil
    }
}
