import SwiftUI

/// Spoken descriptions for the local examples. Only the summary body is
/// combined. Close, favorite, and add remain independent accessibility targets.
enum CatalogSpeech {
    static func result(_ entry:CatalogEntry,at date:Date = .now)->String {
        let format=OrbitFormat.current
        let time=format.time(date),day=format.date(date,template:"EEEE d MMMM")
        switch entry.dragKey {
        case "4":
            return orbitText("Üç dosya. Fatura.pdf, Göl.jpg ve Fikirler.md.",
                             "Three files. Invoice.pdf, Lake.jpg and Ideas.md.")
        case "5":
            return orbitText("5 dakika.",
                             "5 minutes.")
        case "10":
            return orbitText("Bluetooth kulaklık. Ses düzeyi yüzde 62.",
                             "Bluetooth headphones. Volume 62 percent.")
        case "13":
            return orbitText("Rettenberg, 28 derece, kapalı. Hissedilen 26 derece. İlk yağış 13.00’te, 0,4 milimetre.",
                             "Rettenberg, 28 degrees Celsius, overcast. Feels like 26. First precipitation at 1 PM, 0.4 millimeters.")
        case "17":
            return orbitText("Örnek bir şehrin çizilmiş yağış görüntüsü. Son kare seçili.",
                             "Drawn rainfall over an example city. The latest frame is selected.")
        case "19":
            return orbitText("İşlemci yükü yüzde 76. 16 gibibayt belleğin 9,8 gibibaytı kullanımda.",
                             "CPU load 76 percent. Using 9.8 of 16 gibibytes of memory.")
        case "21":
            return orbitText("Göl kenarında saat altıda. İkinci öğe example.org.",
                             "See you at 6 by the lake. Second item, example.org.")
        case "23":
            return orbitText("Uyanık tutma süresi 30 dakika. Başlatılmadı.",
                             "Keep awake for 30 minutes. Not started.")
        case "26":
            return orbitText("Kampüsten Kadıköy’e servis 18.30’da kalkıyor. Çıkış 12 dakika sonra, saat 18.17’de.",
                             "The shuttle from campus to Kadıköy departs at 6:30 PM. Leave in 12 minutes, at 6:17 PM.")
        case "27":
            return orbitText("Bugün 1 saat 35 dakika çalıştın. Deniz çalışıyor, Mira molada. Ada’nın durumu yok.",
                             "You studied 1 hour and 35 minutes today. Deniz is working and Mira is on a break. Ada has no status.")
        case "28":
            return orbitText("Beş saatlik hakkın yüzde 68’i kaldı. 3 saat sonra yenilenir. Haftalık hakkın yüzde 42’si kaldı. 2 gün sonra yenilenir.",
                             "68 percent of the five-hour allowance remains. It resets in 3 hours. 42 percent of the weekly allowance remains. It resets in 2 days.")
        case "tool.calendar":
            return orbitText("Bugün "+day+". Gün notu ekleyebilirsin.",
                             "Today is "+day+". Add a note for the day.")
        case "tool.home":
            return orbitText("Dört kestirme. Gece, Masa lambası, Perdeler ve Film.",
                             "Four shortcuts. Night, Desk lamp, Curtains and Movie.")
        case "tool.stopwatch":
            return orbitText("Geçen süre 31 saniye. Üçüncü tur 9 saniye.",
                             "31 seconds elapsed. Lap three took 9 seconds.")
        case "tool.pomodoro":
            return orbitText("Dört turun ilki. 25 dakika odak, 5 dakika mola.",
                             "Round one of four. 25 minutes of focus and a 5-minute break.")
        case "tool.hourglass":
            return orbitText("5 dakikalık kum saati. Başlatılmadı.",
                             "5-minute hourglass. Not started.")
        case "tool.world":
            return orbitText("İstanbul, Londra, New York ve Tokyo. Yerel saat "+time+".",
                             "Istanbul, London, New York and Tokyo. Local time "+time+".")
        case "tool.reading":
            return orbitText("İki bağlantı. Sırada Gün ışığında renk, ardından Kent çizimleri.",
                             "Two links. Up next, Color in daylight, then City sketches.")
        case "tool.system":
            return orbitText("İşlemci yükü yüzde 76, grafik işlemci yüzde 41, bellek yüzde 61, disk yüzde 69.",
                             "CPU load 76 percent, GPU 41 percent, memory 61 percent and disk 69 percent.")
        case "tool.activity":
            return orbitText("En çok işlemci kullanan uygulama Draft, yüzde 82.",
                             "Draft uses the most CPU at 82 percent.")
        case "tool.energy":
            return orbitText("Pile 21,5 watt güç aktarılıyor.",
                             "21.5 watts flowing into the battery.")
        case "tool.temperature":
            return orbitText("Pil sıcaklığı 32,4 derece. Sistem durumu normal. Üstteki düğmeler CPU ve GPU sıcaklığına geçer.",
                             "Battery temperature, 32.4 degrees Celsius. System status nominal. The switch above goes to CPU and GPU.")
        case "tool.cameraMic":
            return orbitText("Kamera kullanılmıyor. Mikrofon 2 dakika 14 saniyedir kullanımda.",
                             "Camera not in use. Microphone in use for 2 minutes and 14 seconds.")
        case "tool.breaks":
            return orbitText("Göz molası 20 dakikada bir. Ayağa kalkma hatırlatıcısı 50 dakikada bir.",
                             "Eye break every 20 minutes. Stand reminder every 50 minutes.")
        case "tool.toolbox":
            return orbitText("Mac 30 dakika uyanık kalır. Ekran uyuyabilir. Başlatılmadı.",
                             "The Mac stays awake for 30 minutes. The display can sleep. Not started.")
        case "tool.music":
            return orbitText("Mira West, Sunlit. Toplam 3 dakika 29 saniyenin 1 dakika 16 saniyesi geçti. İki makaralı bir bantta çalıyor.",
                             "Sunlit by Mira West. 1 minute and 16 seconds into a 3-minute, 29-second track. It plays from a tape with two reels.")
        case "tool.concert":
            return orbitText("Mira West’in Sunlit parçası, iki hoparlörlü sahne.",
                             "Sunlit by Mira West, shown with two speakers.")
        case "tool.map":
            return orbitText("Gece ve gündüz haritası. Yerel saat "+time+".",
                             "Day and night map. Local time "+time+".")
        case "tool.moon":
            return orbitText("İstanbul için ayın bu geceki evresi, doğuş ve batış saatleri, sonraki dolunay ve yeni ay.",
                             "Tonight’s moon phase in Istanbul, with moonrise, moonset and the next full and new moon.")
        case "tool.sun":
            return orbitText("İstanbul için gün doğumu, gün batımı ve altın saatler.",
                             "Sunrise, sunset and golden hours in Istanbul.")
        case "ink.tasks":
            return orbitText("Üç görevden biri tamamlandı. Sırada raporu yazmak var.",
                             "One of three tasks complete. Next task, write the report.")
        case "ink.study":
            return orbitText("Serbest odak, 25 dakika. Başlatılmadı.",
                             "Free focus, 25 minutes. Not started.")
        case "ink.timer":
            return orbitText("25 dakikalık sayaç. Başlatılmadı.",
                             "25-minute timer. Not started.")
        case "ink.music":
            return orbitText("Mira West, Sunlit. Toplam 3 dakika 29 saniyenin 1 dakika 16 saniyesi geçti.",
                             "Sunlit by Mira West. 1 minute and 16 seconds into a 3-minute, 29-second track.")
        case "ink.shelf":
            return orbitText("Üç dosyadan ikincisi, Zirve.heic.",
                             "File 2 of 3, Summit.heic.")
        case "ink.gap":
            let free = GapCatalogArtwork.example.fullMinutes
            return orbitText("25 dakikalık odak, 14.44’e kadar. Konu CS 310. \(free) dakika boş.",
                             "25 minutes of focus until 2:44 PM. Topic, CS 310. \(free) minutes free.")
        case "ink.lens":
            return orbitText("Metin Merceği 47 kelime okudu. Metni kopyalayabilirsin.",
                             "Text Lens recognized 47 words. The text is ready to copy.")
        case "ink.overlap":
            return orbitText("İstanbul’da 17.30 ile 18.00, Londra’da 14.30 ile 15.00. Ortak süre 30 dakika.",
                             "5:30 to 6 PM in Istanbul and 2:30 to 3 PM in London. A 30-minute overlap.")
        case "tool.weather":
            return orbitText("Rettenberg, 28 derece. Hissedilen sıcaklık 26 derece.",
                             "Rettenberg, 28 degrees Celsius. Feels like 26.")
        case "tool.air":
            return orbitText("Rettenberg’de saat 10.00. Avrupa hava kalitesi endeksi 34. " +
                             "PM 2,5 metreküpte 10 mikrogram. PM 10 metreküpte 16 mikrogram.",
                             "Rettenberg at 10 AM. European air quality index 34. " +
                             "PM 2.5 is 10 micrograms per cubic meter. PM 10 is 16 micrograms per cubic meter.")
        case "tool.radar":
            return orbitText("Münih, saat 09.40 radar görüntüsü.",
                             "Munich radar image at 9:40 AM.")
        case "tool.servers":
            return orbitText("Üç yerel sunucu. Node 3000, Postgres 5432, Python 8080 numaralı bağlantı noktasında. Üçüne de yalnız bu Mac ulaşır.",
                             "Three local servers. Node on port 3000, Postgres on port 5432, Python on port 8080. Only this Mac reaches them.")
        case "tool.network":
            return orbitText("Wi‑Fi bağlı. Bu Mac’in ağ adresi 192.0.2.18. Saniyede 1 megabayt alınıyor, 0,3 megabayt gönderiliyor.",
                             "Connected by Wi‑Fi. This Mac’s network address is 192.0.2.18. Receiving 1 megabyte per second and sending 0.3 megabytes per second.")
        case "tool.pollen":
            return orbitText("Rettenberg’de metreküp başına en yüksek polen sayıları. ",
                             "Peak pollen counts in Rettenberg, in grains per cubic meter. ")+pollen(format)
        case "tool.currencies":
            return orbitText("Örnek kurla 2,50 avro yaklaşık 2,85 ABD doları. 1 avro, 1,1389 ABD doları.",
                             "At the example rate, 2 euros and 50 cents is about 2.85 US dollars. 1 euro is 1.1389 US dollars.")
        case "tool.stocks":
            return orbitText("EX, 24,20 ABD doları. Önceki kapanışa göre yüzde 5,22 artış. Seans grafiği 10.00 ile 16.00 arasını gösteriyor.",
                             "EX, 24 dollars and 20 cents. Up 5.22 percent since the previous close. The chart runs from 10 AM to 4 PM.")
        case "tool.crypto":
            return orbitText("EX-USD, 26,40 ABD doları. Son 24 saatte yüzde 10 artış.",
                             "EX-USD, 26 dollars and 40 cents. Up 10 percent in 24 hours.")
        case "tool.convert":
            return orbitText("1 metre yaklaşık 3,281 fit.",
                             "1 meter is approximately 3.281 feet.")
        case "tool.football":
            return orbitText("Bundesliga, 15. hafta. Atlas, Bora’yı 2’ye 1 yendi. Mira ile Deniz 1’e 1 berabere kaldı. Nova ile Arda cuma saat 19.30’da oynuyor.",
                             "Bundesliga, matchday 15. Atlas beat Bora 2 to 1. Mira and Deniz drew 1 to 1. Nova plays Arda on Friday at 7:30 PM.")
        case "tool.quote":
            return orbitText("Bugün neyi biraz daha iyi anlayabilirsin?",
                             "What could you understand a little better today?")
        case "2":
            return orbitText("1 Ocak 2027’ye 3 gün, 14 saat, 39 dakika ve 13 saniye kaldı.",
                             "3 days, 14 hours, 39 minutes and 13 seconds until January 1, 2027.")
        case "3":
            return orbitText("28 Aralık Pazartesi, saat 09.20.",
                             "Monday, December 28 at 9:20 AM.")
        case "6":
            return orbitText("Günün yüzde 39’u geçti. 14 saat 40 dakika kaldı.",
                             "39 percent of the day has passed. 14 hours and 40 minutes remain.")
        case "20":
            return orbitText("28 Aralık 2026 Pazartesi seçili.",
                             "Monday, December 28, 2026 is selected.")
        case "tool.countdown":
            return orbitText("Yeni yıla geri sayım.",
                             "Countdown to New Year.")
        case "tool.flip":
            return orbitText(day+", saat "+time+".",
                             day+", "+time+".")
        case "tool.word":
            return orbitText("Saat yazıyla. "+time+".",
                             "The time in words. "+time+".")
        case "tool.clock":
            return orbitText(day+", saat "+time+".",
                             day+", "+time+".")
        case "tool.year":
            return orbitText("Yılın, ayın, haftanın ve günün ne kadarı geçti.",
                             "How much of the year, month, week and day has passed.")
        case "tool.day":
            return orbitText("Günün ne kadarı geçti. Saat "+time+".",
                             "How much of the day has passed. It is "+time+".")
        case "tool.breathe":
            let minutes=ClockMath.week(date).reduce(0){$0+CardSamples.count(.breathe,on:$1,at:date)}/60
            return orbitText("Kutu nefesi. Son 7 günde \(minutes) dakika.",
                             "Box breathing. \(minutes) minutes in the last 7 days.")
        case "ink.upcoming":
            return orbitText("Fizik dersi saat 14.30’da. 30 dakika kaldı.",
                             "Physics at 2:30 PM. 30 minutes left.")
        case "ink.today":
            return orbitText("Bugün 1 saat 35 dakika net ders, günlük hedef tamam. Tüm sayaçlarla 2 saat 5 dakika. Bu hafta 9 saat 20 dakika.",
                             "1 hour and 35 minutes of study today, daily goal reached. 2 hours and 5 minutes with all timers. 9 hours and 20 minutes this week.")
        case "ink.rain":
            return orbitText("Saat 14.00’te 1,2 milimetre yağış. İlk yağış 13.00’te, 0,4 milimetre.",
                             "1.2 millimeters of precipitation at 2 PM. First precipitation at 1 PM, 0.4 millimeters.")
        case "9":
            return orbitText("İşlemci yükü yüzde 76.",
                             "CPU load is 76 percent.")
        case "15":
            return orbitText("Saniyede 1 megabayt alınıyor, 0,3 megabayt gönderiliyor. Grafikte alınan çizginin üstünde, gönderilen altında.",
                             "Receiving 1 megabyte per second and sending 0.3 megabytes per second. Received stands above the line of the chart, sent below it.")
        case "16":
            return orbitText("Masada bir dizüstü bilgisayar ve bir fincan kahve.",
                             "A laptop and a cup of coffee on a desk.")
        case "18":
            return orbitText("Yerel diskte 309 gigabayt, Arşiv’de 1,34 terabayt boş alan.",
                             "309 gigabytes free on the local drive and 1.34 terabytes free on Archive.")
        case "22":
            return orbitText("Harici SSD, ekran, USB çoğaltıcı ve klavye bağlı.",
                             "External SSD, display, USB hub and keyboard connected.")
        case "tool.devices":
            return orbitText("Klavyenin pili yüzde 82, farenin pili yüzde 58.",
                             "Keyboard battery 82 percent, mouse battery 58 percent.")
        case "tool.ports":
            return orbitText("Adaptör 65 watt. Ekran 2560 çarpı 1440. USB çoğaltıcı saniyede 5 gigabit.",
                             "65-watt adapter, 2560 by 1440 display and 5-gigabit-per-second USB hub.")
        case "tool.timeMachine":
            guard let last=SystemPreview.sample(at:date).backup?.last else{return ""}
            let stamp=format.date(last,template:"d MMMM")
            return orbitText("Son Time Machine yedeği "+stamp+", saat "+format.time(last)+". Yeni yedeklemenin yüzde 63’ü tamamlandı.",
                             "Last Time Machine backup on "+stamp+" at "+format.time(last)+". Current backup 63 percent complete.")
        case "tool.speedTest":
            return orbitText("İndirme hızı saniyede 82,4 megabit, yükleme hızı 18,7 megabit. Gecikme 16 milisaniye.",
                             "Download speed 82.4 megabits per second. Upload speed 18.7 megabits per second. Latency 16 milliseconds.")
        case "tool.audio":
            return orbitText("Kulaklığın ses düzeyi yüzde 72, dahili mikrofonun giriş düzeyi yüzde 45.",
                             "Headphone volume 72 percent, internal microphone input 45 percent.")
        case "tool.mac":
            return orbitText("Mac’in pili yüzde 74 ve şarj oluyor. Dolmasına 48 dakika var.",
                             "Mac battery at 74 percent and charging. 48 minutes until full.")
        case "tool.mirror":
            return orbitText("Kamera kapalı.",
                             "Camera off.")
        case "ink.cpu":
            return orbitText("İşlemci yükü yüzde 76. 16 gibibayt belleğin 9,8 gibibaytı kullanımda.",
                             "CPU load 76 percent. Using 9.8 of 16 gibibytes of memory.")
        case "ink.network":
            return orbitText("Saniyede 8 megabit alınıyor, 2 megabit gönderiliyor. Grafikte alınan çizginin üstünde, gönderilen altında.",
                             "Receiving 8 megabits per second and sending 2 megabits per second. Received stands above the line of the chart, sent below it.")
        case "1":
            return orbitText("Rettenberg’de hava kalitesi makul. Avrupa endeksi 34.",
                             "Air quality in Rettenberg is fair. European air quality index 34.")
        case "8":
            return orbitText("1 avro, 1,1389 ABD doları, 0,8552 sterlin veya 0,9284 İsviçre frangı.",
                             "1 euro equals 1.1389 US dollars, 0.8552 British pounds or 0.9284 Swiss francs.")
        case "11":
            return orbitText("EX, 24,20 ABD doları. Önceki kapanışa göre yüzde 5,22 artış.",
                             "EX, 24 dollars and 20 cents. Up 5.22 percent since the previous close.")
        case "tool.web":
            return orbitText("example.org, Kıyı atölyesi. Suluboya ile kıyı çizimleri.",
                             "example.org, Coast studio. Coastal sketches in watercolor.")
        case "tool.github":
            return orbitText("studio/atlas, main dalı. 128 yıldız, 16 fork. Üç açık issue, ilki 37 numaralı Harita kontrastı.",
                             "studio/atlas, main branch. 128 stars and 16 forks. Three open issues, first number 37, Improve map contrast.")
        case "tool.git":
            return orbitText("feature/atlas dalında 3 dosya commit için hazır, 1 dosya değişti, 2 dosya izlenmiyor.",
                             "On feature/atlas, 3 staged files, 1 unstaged file and 2 untracked files.")
        case "tool.uptime":
            return orbitText("example.org yanıt veriyor, 120 milisaniye içinde yanıtladı. Son 24 aralıkta 22 kontrol yapıldı, biri hatalı.",
                             "example.org is responding and answered in 120 milliseconds. 22 checks in the last 24 intervals, 1 failed.")
        case "tool.terminal":
            return orbitText("Takvim, Aralık 2026.",
                             "Calendar for December 2026.")
        case "tool.revenue":
            return orbitText("Net gelir 75 lira. Brüt 100, iade 25 lira. Sütunlar 3 ile 17 Aralık arasını gösteriyor.",
                             "Net revenue 75 Turkish lira. 100 gross, 25 refunded. The columns run from December 3 to December 17.")
        case "25":
            return orbitText("Üç görevden biri tamamlandı. Sırada CC ve TM notlarını bitirmek var.",
                             "One of three tasks complete. Next, finish the CC and TM notes.")
        case "tool.reminders":
            return orbitText("Dört anımsatıcı. Sıradaki, yarın 16.00’da kitabı iade et. 18.30’da çiçekleri sula.",
                             "Four reminders. Next, return the book tomorrow at 4 PM. Water the plants at 6:30 PM.")
        case "tool.apps":
            return orbitText("Altı uygulama. Calendar, Notes, Music, Mail, Maps ve Photos.",
                             "Six apps. Calendar, Notes, Music, Mail, Maps and Photos.")
        case "tool.shortcut":
            return orbitText("Dört kestirme. Odak, Akşam, Not al ve Sunum.",
                             "Four shortcuts. Focus, Evening, Note and Present.")
        case "tool.clipboard":
            return orbitText("Üç metin. Tasarım taslağı, example.org ve yarın saat 10.00, atölye.",
                             "Three texts. Design draft, example.org and tomorrow at 10 AM, studio.")
        case "tool.dropZone":
            return orbitText("Üç dosya. Taslak.pdf, Deney.csv ve Kıyı.jpg.",
                             "Three files. Draft.pdf, Data.csv and Coast.jpg.")
        case "tool.dropTools":
            return orbitText("Uzun kenar 1200 piksele iniyor. Görsel 2400 çarpı 1800 pikselken 1200 çarpı 900 oluyor.",
                             "The longer side becomes 1200 pixels. The image goes from 2400 by 1800 to 1200 by 900.")
        case "tool.photos":
            return orbitText("12 fotoğrafın üçüncüsü. Gün batımında gölde bir yelkenli.",
                             "Photo 3 of 12. A sailboat on a lake at sunset.")
        case "tool.landscape":
            return orbitText("Gündüz ışığında bir kır evi. İstanbul 21 derece, parçalı bulutlu.",
                             "A cottage in daylight. Istanbul, 21 degrees Celsius and partly cloudy.")
        case "7":
            return orbitText("İşlemci yükü yüzde 76, bellek kullanımı yüzde 61, disk kullanımı yüzde 69, grafik işlemci yükü yüzde 41.",
                             "CPU load 76 percent, memory usage 61 percent, disk usage 69 percent and GPU load 41 percent.")
        case "12":
            return orbitText("Mira West, Sunlit. Toplam 3 dakika 29 saniyenin 1 dakika 16 saniyesi geçti.",
                             "Sunlit by Mira West. 1 minute and 16 seconds into a 3-minute, 29-second track.")
        case "14":
            return orbitText("Mac’in pili yüzde 87 ve şarj oluyor. Kulaklığın pili yüzde 72, farenin pili yüzde 58.",
                             "Mac battery at 87 percent and charging. Headphone battery at 72 percent and mouse battery at 58 percent.")
        case "tool.news":
            return orbitText("Kampüs Bülteni. Kış sergisi kapılarını açtı. Yeni dönem takvimi. Kütüphane saatleri. Spor salonu kayıtları açıldı.",
                             "Campus Bulletin. Winter exhibit opens today. New term calendar. Library hours. Gym sign-up opens.")
        case "tool.simpleClock":
            return orbitText("Saat ","") + OrbitFormat.current.time(date) + "."
        case "tool.note":
            return orbitText("Sergi afişini bitir. Baskı için iki renk seç. Cuma, provayı al.",
                             "Finish the poster. Pick two colors for print. Friday, collect the proof.")
        case "tool.folder":
            return orbitText("Stüdyo klasöründe üç dosya. Sunum.pdf, Atlas.png ve Notlar.txt. Atlas.png yeni.",
                             "Three files in the Studio folder. Slides.pdf, Atlas.png and Notes.txt. Atlas.png is new.")
        case "tool.trash":
            return orbitText("12 öğe.",
                             "12 items.")
        case "tool.pulls":
            return orbitText("studio/atlas. Üç açık PR, ikisi hazır. 48 numaralı Hafta görünümü hazır, 46 numaralı Saat dilimi taslak.",
                             "studio/atlas. Three open PRs, two of them ready. Number 48, Week view, is ready. Number 46, Time zone, is a draft.")
        case "tool.compare":
            return orbitText("İki fark. Buluşma saati 14.00 yerine 15.30. Süre bir saat yerine iki saat.",
                             "Two changes. The meeting moved from 2:00 to 3:30. The length changed from one hour to two hours.")
        case "tool.battery":
            return orbitText("Mac’in pili yüzde 87 ve şarj oluyor. Dolmasına 18 dakika kaldı.",
                             "Mac battery at 87 percent and charging. 18 minutes until full.")
        case "tool.disks":
            return orbitText("1 terabaytlık yerel diskte 309 gigabayt, 4 terabaytlık Arşiv’de 1,34 terabayt boş alan.",
                             "The local drive has 309 gigabytes free out of 1 terabyte. Archive has 1.34 terabytes free out of 4 terabytes.")
        case "tool.appTime":
            return orbitText("Bugün toplam 2 saat 15 dakika. Draft 1 saat 12 dakika, Sketch 45 dakika, Read 18 dakika.",
                             "2 hours and 15 minutes today. Draft, 1 hour and 12 minutes. Sketch, 45 minutes. Read, 18 minutes.")
        case "tool.water":
            let glasses=CardSamples.count(.water,on:date,at:date)
            let goal=CardSamples.options(.water,now:date)["goal"] ?? ""
            return orbitText("Bugün \(glasses) bardak su kaydedildi. Hedef \(goal) bardak.",
                             "\(glasses) glasses of water logged today. The goal is \(goal) glasses.")
        case "tool.calculator":
            return orbitText("200’e yüzde 10 eklenince sonuç 220.",
                             "Adding 10 percent to 200 gives 220.")
        case "tool.password":
            return orbitText("Sembol içeren 20 karakterlik parola örneği.",
                             "A sample 20-character password with symbols.")
        case "tool.stars":
            return orbitText("Gece gökyüzünde yıldızlar.",
                             "Stars in the night sky.")
        case "ink.battery":
            return orbitText("Pil yüzde 87 ve şarj oluyor. Yirmi hücrenin 17’si dolu.",
                             "Battery at 87 percent and charging. 17 of 20 cells are full.")
        case "ink.shuttle":
            return orbitText("Tarifeye göre Kadıköy servisi için çıkışa 12 dakika kaldı.",
                             "Scheduled time to leave for the Kadıköy shuttle is in 12 minutes.")
        case "ink.limits":
            return orbitText("Codex’te beş saatlik hakkın yüzde 68’i, haftalık hakkın yüzde 42’si kaldı. İki kaptaki su bu payları gösterir.",
                             "Codex has 68 percent of the five-hour allowance and 42 percent of the weekly allowance left. The water in two vessels shows both.")
        default:return ""
        }
    }

    /// The days and the first three plants of the table, from its own values.
    private static func pollen(_ format:OrbitFormat)->String {
        guard let reading=SourceExamples.reading(.pollen) else{return ""}
        let today=PlaceDay.today(PlaceExample.moment,in:reading.zone)
        return reading.plantDays.indices.map{column->String in
            let name=PlaceDay.name(reading.plantDays[column],first:reading.plantDays.first,today:today,long:true,format:format)
            let counts=reading.plants.prefix(3).compactMap{plant->String? in
                guard let amount=plant.amounts[column] else{return nil}
                return (format.english ? plant.labelEN:plant.labelTR).lowercased(with:format.locale)+" "+format.number(amount)
            }
            return name+(format.english ? ", ":" ")+counts.joined(separator:", ")+"."
        }.joined(separator:" ")
    }
}
