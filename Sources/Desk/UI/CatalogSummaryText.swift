import SwiftUI

/// Spoken descriptions for the local examples. Only the summary body is
/// combined. Close, favorite, and add remain independent accessibility targets.
extension CatalogSummaryGroup {
    static func spokenResult(_ entry:CatalogEntry,at date:Date = .now)->String {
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
            return orbitText("Rettenberg, 28 derece. İlk yağış tahmini saat 13.00’te 0,4 milimetre.",
                             "Rettenberg, 28 degrees Celsius. First rain expected at 1 PM, 0.4 millimeters.")
        case "17":
            return orbitText("İstanbul’da saat 14.20 için yağış görüntüsü.",
                             "Rainfall over Istanbul at 2:20 PM.")
        case "19":
            return orbitText("İşlemci yükü yüzde 76. 16 gibibayt belleğin 9,8 gibibaytı kullanımda.",
                             "CPU load 76 percent. Using 9.8 of 16 gibibytes of memory.")
        case "21":
            return orbitText("Göl kenarında saat altıda. İkinci öğe example.org.",
                             "See you at 6 by the lake. Second item, example.org.")
        case "23":
            return orbitText("Uyanık kalma süresinin bitmesine 24 dakika var.",
                             "24 minutes of awake time remaining.")
        case "26":
            return orbitText("Kampüsten Kadıköy’e servis 18.30’da kalkıyor. Çıkış 12 dakika sonra, saat 18.17’de.",
                             "The shuttle from campus to Kadıköy departs at 6:30 PM. Leave in 12 minutes, at 6:17 PM.")
        case "27":
            return orbitText("Bugün 1 saat 35 dakika çalışma. Paylaşım kapalı. Ada çalışıyor, Deniz molada.",
                             "1 hour and 35 minutes of study today. Sharing is off. Ada is working. Deniz is on a break.")
        case "28":
            return orbitText("Beş saatlik hakkın yüzde 68’i kaldı. Saat 16.40’ta yenilenir. Yedi günlük hakkın yüzde 42’si kaldı. Cuma günü yenilenir.",
                             "68 percent of the five-hour allowance remains. It resets at 4:40 PM. 42 percent of the seven-day allowance remains. It resets on Friday.")
        case "tool.calendar":
            return orbitText("30 Aralık Çarşamba, saat 14.30. Grup sunumu, Salon B.",
                             "Wednesday, December 30 at 2:30 PM. Group presentation in Room B.")
        case "tool.home":
            return orbitText("Gece sahnesi. Masa ve perde.",
                             "Night scene. Desk and curtain.")
        case "tool.stopwatch":
            return orbitText("Geçen süre 31 saniye. Üçüncü tur 9 saniye.",
                             "31 seconds elapsed. Lap three took 9 seconds.")
        case "tool.pomodoro":
            return orbitText("Dört turun ilki. 25 dakika odak, 5 dakika mola.",
                             "Round one of four. 25 minutes of focus and a 5-minute break.")
        case "tool.hourglass":
            return orbitText("25 dakikadan 14 dakika 36 saniye kaldı.",
                             "14 minutes and 36 seconds left out of 25 minutes.")
        case "tool.world":
            return orbitText("İstanbul’da saat 05.39. New York’ta bir önceki gün 21.39.",
                             "5:39 AM in Istanbul. 9:39 PM the previous day in New York.")
        case "tool.reading":
            return orbitText("İki yazı. Gün ışığında renk ve Kent çizimleri.",
                             "Two articles. Color in daylight and City sketches.")
        case "tool.system":
            return orbitText("İşlemci yükü yüzde 76. Bellek kullanımı yüzde 61.",
                             "CPU load 76 percent. Memory usage 61 percent.")
        case "tool.activity":
            return orbitText("En çok işlemci kullanan uygulama Draft, yüzde 82.",
                             "Draft uses the most CPU at 82 percent.")
        case "tool.energy":
            return orbitText("Pile 21,5 watt güç aktarılıyor.",
                             "21.5 watts flowing into the battery.")
        case "tool.temperature":
            return orbitText("Pil sıcaklığı 32,4 derece. Sistem durumu normal.",
                             "Battery temperature, 32.4 degrees Celsius. System status nominal.")
        case "tool.cameraMic":
            return orbitText("Kamera ve mikrofon kapalı.",
                             "Camera and microphone off.")
        case "tool.breaks":
            return orbitText("Göz molası 20 dakikada bir. Ayağa kalkma hatırlatıcısı 50 dakikada bir.",
                             "Eye break every 20 minutes. Stand reminder every 50 minutes.")
        case "tool.toolbox":
            return orbitText("Mac 30 dakika uyanık kalır. Ekran uyuyabilir.",
                             "The Mac stays awake for 30 minutes. The display can sleep.")
        case "tool.music":
            return orbitText("Mira West, Sunlit. Toplam 3 dakika 29 saniyenin 1 dakika 16 saniyesi geçti.",
                             "Sunlit by Mira West. 1 minute and 16 seconds into a 3-minute, 29-second track.")
        case "tool.concert":
            return orbitText("Mira West’in Sunlit parçası, iki hoparlörlü sahne.",
                             "Sunlit by Mira West, shown with two speakers.")
        case "tool.map":
            return orbitText("İstanbul’da saat 05.39. New York’ta bir önceki gün 21.39.",
                             "5:39 AM in Istanbul. 9:39 PM the previous day in New York.")
        case "tool.moon":
            return orbitText("İstanbul’da küçülen şişkin ay, yüzde 80 aydınlık. 7 Ocak yeni ay, 22 Ocak dolunay.",
                             "Istanbul, waning gibbous, 80 percent illuminated. New moon on January 7 and full moon on January 22.")
        case "tool.sun":
            return orbitText("İstanbul’da gün doğumu 08.28, gün batımı 17.44. Gündüz 9 saat 16 dakika.",
                             "Istanbul, sunrise at 8:28 AM and sunset at 5:44 PM. Daylight lasts 9 hours and 16 minutes.")
        case "ink.tasks":
            return orbitText("Üç görevden biri tamamlandı. Sırada raporu yazmak var.",
                             "One of three tasks complete. Next task, write the report.")
        case "ink.study":
            return orbitText("Fizik için 14 dakika 36 saniye kaldı.",
                             "14 minutes and 36 seconds left for Physics.")
        case "ink.timer":
            return orbitText("25 dakikadan 14 dakika 36 saniye kaldı.",
                             "14 minutes and 36 seconds left out of 25 minutes.")
        case "ink.music":
            return orbitText("Mira West, Sunlit. Toplam 3 dakika 29 saniyenin 1 dakika 16 saniyesi geçti.",
                             "Sunlit by Mira West. 1 minute and 16 seconds into a 3-minute, 29-second track.")
        case "ink.shelf":
            return orbitText("Üç dosyadan ikincisi, Zirve.heic.",
                             "File 2 of 3, Summit.heic.")
        case "ink.gap":
            return orbitText("30 dakika boş. Odak süresi 25 dakika.",
                             "30 minutes free. The focus session lasts 25 minutes.")
        case "ink.lens":
            return orbitText("Tasarım taslağı, 1. sayfa. 47 kelime okundu. Metinde “Yarın saat 10.00” yazıyor.",
                             "Design draft, page 1. 47 words recognized. The text reads “Tomorrow at 10 AM”.")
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
            return orbitText("Node, yerel 3000 numaralı bağlantı noktası. Python, 8080.",
                             "Node on local port 3000. Python on port 8080.")
        case "tool.network":
            return orbitText("Saniyede 1 megabayt alınıyor, 0,3 megabayt gönderiliyor.",
                             "Receiving 1 megabyte per second and sending 0.3 megabytes per second.")
        case "tool.pollen":
            return orbitText("Rettenberg’de metreküp başına en yüksek polen sayıları. " +
                             "25 Aralık’ta huş 38, çimen 6, kızılağaç 0. 26 Aralık’ta huş 34, çimen 4, kızılağaç 0. " +
                             "27 Aralık’ta huş 22, çimen 8, kızılağaç 0.",
                             "Peak pollen counts in Rettenberg, in grains per cubic meter. " +
                             "December 25, birch 38, grass 6, alder 0. December 26, birch 34, grass 4, alder 0. " +
                             "December 27, birch 22, grass 8, alder 0.")
        case "tool.currencies":
            return orbitText("18 Aralık kuru ile 2,50 avro, 2,85 ABD doları.",
                             "At the December 18 exchange rate, 2 euros and 50 cents is 2 US dollars and 85 cents.")
        case "tool.stocks":
            return orbitText("EX, 24,20 ABD doları. Önceki kapanıştan bu yana yüzde 5,22 artış.",
                             "EX, 24 dollars and 20 cents. Up 5.22 percent since the previous close.")
        case "tool.crypto":
            return orbitText("EX-USD, 26,40 ABD doları. Son 24 saatte yüzde 10 artış.",
                             "EX-USD, 26 dollars and 40 cents. Up 10 percent in 24 hours.")
        case "tool.convert":
            return orbitText("1 metre yaklaşık 3,281 fit.",
                             "1 meter is approximately 3.281 feet.")
        case "tool.football":
            return orbitText("Atlas, Bora’yı 2’ye 1 yendi. Nova ile Arda saat 19.30’da oynuyor.",
                             "Atlas beat Bora 2 to 1. Nova plays Arda at 7:30 PM.")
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
            return orbitText("Yeni yıla 1 gün, 18 saat ve 21 dakika kaldı.",
                             "1 day, 18 hours and 21 minutes until New Year.")
        case "tool.flip":
            return orbitText("30 Aralık Çarşamba, saat 05.39.",
                             "Wednesday, December 30 at 5:39 AM.")
        case "tool.word":
            return orbitText("Saat sabah beş otuz dokuz.",
                             "Five thirty-nine AM.")
        case "tool.clock":
            return orbitText("30 Aralık Çarşamba, saat 05.39. ISO takviminde 53. hafta.",
                             "Wednesday, December 30 at 5:39 AM. ISO week 53.")
        case "tool.year":
            return orbitText("Yılın yüzde 99,5’i, ayın yüzde 94,3’ü, haftanın yüzde 31,9’u ve günün yüzde 23,5’i geçti.",
                             "99.5 percent of the year, 94.3 percent of the month, 46.2 percent of the week and 23.5 percent of the day have passed.")
        case "tool.day":
            return orbitText("Günün yüzde 24’ü geçti. 18 saat 21 dakika kaldı.",
                             "24 percent of the day has passed. 18 hours and 21 minutes remain.")
        case "tool.breathe":
            return orbitText("Kutu nefesi. Nefes alma aşaması 4 saniye.",
                             "Box breathing. The inhale lasts 4 seconds.")
        case "ink.upcoming":
            return orbitText("Fizik dersi saat 14.30’da. 30 dakika kaldı.",
                             "Physics at 2:30 PM. 30 minutes left.")
        case "ink.today":
            return orbitText("Net ders süresi 1 saat 35 dakika. Tüm sayaçlarda 2 saat 5 dakika.",
                             "1 hour and 35 minutes of study. 2 hours and 5 minutes across all timers.")
        case "ink.rain":
            return orbitText("İlk yağış tahmini 10.00’da 0,3 milimetre. Saat 14.00’te 3,2 milimetre bekleniyor.",
                             "First rain expected at 10 AM, 0.3 millimeters. 3.2 millimeters expected at 2 PM.")
        case "9":
            return orbitText("İşlemci yükü yüzde 76.",
                             "CPU load is 76 percent.")
        case "15":
            return orbitText("Saniyede 1 megabayt alınıyor, 0,3 megabayt gönderiliyor.",
                             "Receiving 1 megabyte per second and sending 0.3 megabytes per second.")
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
            return orbitText("Time Machine son yedeği 29 Aralık saat 14.32’de aldı. Yeni yedeklemenin yüzde 63’ü tamamlandı.",
                             "Last Time Machine backup on December 29 at 2:32 PM. Current backup 63 percent complete.")
        case "tool.speedTest":
            return orbitText("İndirme hızı saniyede 82,4 megabit, yükleme hızı 18,7 megabit. Gecikme 16 milisaniye.",
                             "Download speed 82.4 megabits per second. Upload speed 18.7 megabits per second. Latency 16 milliseconds.")
        case "tool.audio":
            return orbitText("Kulaklığın ses düzeyi yüzde 62, dahili mikrofonun giriş düzeyi yüzde 45.",
                             "Headphone volume 62 percent, internal microphone input 45 percent.")
        case "tool.mac":
            return orbitText("Mac’in pili yüzde 74 ve şarj oluyor.",
                             "Mac battery at 74 percent and charging.")
        case "tool.mirror":
            return orbitText("Kamera kapalı.",
                             "Camera off.")
        case "ink.cpu":
            return orbitText("İşlemci yükü yüzde 43. 16 gigabayt belleğin 10 gigabaytı kullanımda.",
                             "CPU load 43 percent. 10 of 16 gigabytes of memory in use.")
        case "ink.network":
            return orbitText("Saniyede 8 megabit alınıyor, 2 megabit gönderiliyor.",
                             "Receiving 8 megabits per second and sending 2 megabits per second.")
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
            return orbitText("example.org, Kıyı atölyesi, Aralık 2026.",
                             "example.org, Coast studio, December 2026.")
        case "tool.github":
            return orbitText("studio/atlas, main dalı. 128 yıldız, 16 fork. 37 numaralı Harita kontrastı.",
                             "studio/atlas, main branch. 128 stars and 16 forks. Number 37, Improve map contrast.")
        case "tool.git":
            return orbitText("feature/atlas dalında 3 dosya commit için hazır, 2 dosya izlenmiyor. Bir çakışma var.",
                             "On feature/atlas, 3 staged files, 2 untracked files and 1 conflict.")
        case "tool.uptime":
            return orbitText("example.org en son 14.05’te kontrol edildi. Yanıt 200 OK. Boşluklar veri olmadığını gösterir.",
                             "example.org, last checked at 2:05 PM. Response 200 OK. Gaps indicate missing data.")
        case "tool.terminal":
            return orbitText("cal komutunun son çıktısı 14.05’te. Ocak 2027 takvimi.",
                             "Last output from cal at 2:05 PM. January 2027 calendar.")
        case "tool.revenue":
            return orbitText("Aralık 2026. 100 lira brüt, 25 lira iade, 75 lira net.",
                             "December 2026. 100 Turkish lira gross, 25 refunded and 75 net.")
        case "25":
            return orbitText("Üç görevden biri tamamlandı. Sırada CC ve TM notlarını bitirmek var.",
                             "One of three tasks complete. Next, finish the CC and TM notes.")
        case "tool.reminders":
            return orbitText("29 Aralık Salı. Saat 16.00’da kitabı iade et, 18.30’da çiçekleri sula.",
                             "Tuesday, December 29. Return the book at 4 PM and water the plants at 6:30 PM.")
        case "tool.apps":
            return orbitText("Üç uygulama. Çizim, Kamera ve Ses.",
                             "Three apps. Sketch, Camera and Audio.")
        case "tool.shortcut":
            return orbitText("Dört kestirme. Odak, Akşam, Not al ve Sunum.",
                             "Four shortcuts. Focus, Evening, Note and Present.")
        case "tool.clipboard":
            return orbitText("Tasarım taslağı, example.org ve yarın saat 10.00.",
                             "Design draft, example.org and tomorrow at 10 AM.")
        case "tool.dropZone":
            return orbitText("Üç dosya. Taslak.pdf, Deney.csv ve Kıyı.jpg.",
                             "Three files. Draft.pdf, Data.csv and Coast.jpg.")
        case "tool.dropTools":
            return orbitText("Yüzde 50 ölçekte 2400 çarpı 1800 pikselden 1200 çarpı 900 piksele.",
                             "At 50 percent scale, 2400 by 1800 pixels becomes 1200 by 900.")
        case "tool.photos":
            return orbitText("12 fotoğrafın üçüncüsü. Gün batımında gölde bir yelkenli.",
                             "Photo 3 of 12. A sailboat on a lake at sunset.")
        case "tool.landscape":
            return orbitText("Çam ağaçları arasında, gölet kıyısında bir ev.",
                             "A cottage among pine trees beside a pond.")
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
            return orbitText("Kampüs Bülteni. Kış sergisi kapılarını açtı. Yeni dönem takvimi. Kütüphane saatleri.",
                             "Campus Bulletin. Winter exhibit opens today. New term calendar. Library hours.")
        case "tool.simpleClock":
            return orbitText("Saat ","") + OrbitFormat.current.time(date) + "."
        case "tool.note":
            return orbitText("Atölye notları. Sergi afişini bitir. Baskı için iki renk seç.",
                             "Studio notes. Finish the poster. Pick two colors for print.")
        case "tool.folder":
            return orbitText("Stüdyo klasöründe üç dosya. Sunum.pdf, Atlas.png ve Notlar.txt.",
                             "Three files in the Studio folder. Slides.pdf, Atlas.png and Notes.txt.")
        case "tool.trash":
            return orbitText("12 öğe.",
                             "12 items.")
        case "tool.pulls":
            return orbitText("studio/atlas. 48 numaralı Hafta görünümü açık. 46 numaralı Saat dilimi taslak.",
                             "studio/atlas. Number 48, Week view, is open. Number 46, Time zone, is a draft.")
        case "tool.compare":
            return orbitText("8. satırda bir değişiklik. size değeri 12’den 16’ya çıktı.",
                             "One change on line 8. The value of size changed from 12 to 16.")
        case "tool.battery":
            return orbitText("Mac’in pili yüzde 87 ve şarj oluyor. Dolmasına 18 dakika kaldı.",
                             "Mac battery at 87 percent and charging. 18 minutes until full.")
        case "tool.disks":
            return orbitText("Yerel diskte 309 gigabayt, Arşiv’de 1,34 terabayt boş alan.",
                             "309 gigabytes free on the local drive and 1.34 terabytes free on Archive.")
        case "tool.appTime":
            return orbitText("Bugün toplam 2 saat 15 dakika. Draft 1 saat 12 dakika, Sketch 45 dakika, Read 18 dakika.",
                             "2 hours and 15 minutes today. Draft, 1 hour and 12 minutes. Sketch, 45 minutes. Read, 18 minutes.")
        case "tool.water":
            return orbitText("Bugün 5 bardak su kaydedildi.",
                             "5 glasses of water logged today.")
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
            return orbitText("Pil yüzde 74 ve şarj oluyor.",
                             "Battery at 74 percent and charging.")
        case "ink.shuttle":
            return orbitText("Tarifeye göre Kadıköy servisi için çıkışa 12 dakika kaldı.",
                             "Scheduled time to leave for the Kadıköy shuttle is in 12 minutes.")
        case "ink.limits":
            return orbitText("Beş saatlik hakkın yüzde 68’i, yedi günlük hakkın yüzde 42’si kaldı.",
                             "68 percent of the five-hour allowance and 42 percent of the seven-day allowance remain.")
        default:return ""
        }
    }
}
