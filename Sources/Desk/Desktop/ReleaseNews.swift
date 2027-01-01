import Foundation

/// What changed for the person who uses Orbit, newest first. The publishing
/// job puts the same lines on the release page, so an older version can ask
/// for the lines it does not know yet. Each line holds Turkish | English.
enum ReleaseNews {
    static let text = """
    Mac’te pil, sıcaklık, işlemci, ağ, hava, müzik, çalışma, Nova ve AI limitleri kartları yeni, sade bir görünüm ve canlı geçişler kazandı | On the Mac, the battery, temperature, processor, network, weather, music, study, Nova and AI limits cards have a new calm look and lively transitions
    Nova’da artık 2 saat 30 dakikaya kadar süre seçebiliyorsun, zaman şeridi 4 saati gösteriyor | In Nova you can now choose up to 2 hours 30 minutes, and its band shows 4 hours
    Mac’te bir karttaki düğmeye tıkladıktan sonra yazdıkların öndeki uygulamaya gitmeye devam ediyor | On the Mac, what you type keeps going to the app in front after you click a button on a card
    Windows’ta bütün kartlar aynı sade renkleri, yazı boylarını ve geçişleri kullanıyor | On Windows, all cards now share the same calm colours, type sizes and transitions
    Mac’te Günün akışı kartı daha sakin hareket ediyor ve işlemciyi yarı yarıya daha az yoruyor | On the Mac, the Day Progress card moves more calmly and asks about half as much of the processor
    Windows’ta güncelleme bildirimi büyürken artık zıplamıyor ve alçak ekranlarda başlığı da görünür kalıyor | On Windows, the update notice no longer jumps while it grows, and its heading stays in sight on low screens
    Mac’te klavyeyle kullanırken Geri al veya Devam et gibi bir düğme kaybolunca odak kartta kalıyor | On the Mac, the keyboard focus stays on the card when a button like Undo or Resume goes away
    Kart ararken adı yazdığına uyan kartlar önce geliyor, örneğin Windows’ta saat yazınca önce saatler çıkıyor | Card search puts matching names first, so on Windows “clock” lists the clocks before the timers
    Mac’te Sıradaki ve teslimler, seçtiğin ödevi teslim zamanından sonra 15 dakika daha gösteriyor | On the Mac, Upcoming & Deadlines shows homework you turned to for 15 more minutes after its deadline
    Mac’te masaüstü kartlarının hareketleri aynı görünüyor ama işlemciyi belirgin biçimde daha az yoruyor | On the Mac, the cards on the desktop move as before but ask clearly less of the processor
    Windows’ta Unix zamanı kartı şehri ve UTC farkını sade dille yazıyor, müzikte geçen ve kalan süre birbirini tutuyor | On Windows, the Unix time card names the city and its UTC offset, and played and remaining time of a song add up
    Çalışma kartında geri gidiş artık ilk kaydının haftasında bitiyor, boş haftalarda kaybolmuyorsun | In the study card, going back now ends at the week of your first record instead of endless empty weeks
    Windows’ta kronometrenin tur listesi açıkken toplam süre listenin üstünde akmaya devam ediyor | On Windows, the stopwatch keeps its total running above the list while you look at your laps
    Windows’ta aylık harcamada oklarla önceki aylara geçebilir, unuttuğun gideri o aya ekleyebilirsin | On Windows, use the arrows in monthly spending to open earlier months and add what you forgot there
    Mac’te Sıradaki ve teslimler, seçtiğin kaydı o bitene kadar gösteriyor ve nereden geldiğini ipucunda söylüyor | On the Mac, Upcoming & Deadlines stays on the entry you chose until it ends, and its tooltip names the source
    Mac’te mola hatırlatıcısında Molayı aldım dediğin anda o molanın yeni süresi başlıyor | On the Mac, Break taken in Break Reminder starts that break’s next interval right away
    Mac’te Time Machine kartı, yedek diski hiç seçilmemişse bunu açıkça yazıyor | On the Mac, the Time Machine card says so when no backup disk was ever chosen
    Mac’te Yerel Git durumu kartı, klasöre ulaşamadığında bunu yazıyor ve erişim dönünce kendiliğinden sürüyor | On the Mac, the Local Git status card says when its folder can’t be reached and goes on by itself once it can
    Mac’te Fotoğraflar kartı, kopan ağ diski geri gelince fotoğrafı kendiliğinden yeniden gösteriyor | On the Mac, the Photos card shows your photo again by itself when a lost network disk comes back
    Mac’te dosyan yanıt vermeyen bir ağ diskindeyse masaüstü donmuyor, kart dosyaya ulaşılamadığını söylüyor | On the Mac, the desktop no longer freezes when a file lies on a network disk that does not answer, and the card says so
    Mac’te Birim çevirici, Pano geçmişi, Parola, Uyku, Uygulama süresi ve AI halkaları sadeleşti, seyrek işler menüde | On the Mac, the unit converter, clipboard, password, sleep, app usage and AI ring cards are simpler, rare actions wait in a menu
    Mac’te Güneş kartı gün batımına ya da doğumuna kalan süreyi büyük yazıyor, Ay ve Dünya haritası daha kolay okunuyor | On the Mac, the Sun card shows the time left to sunset or sunrise, and the Moon and world map are easier to read
    Mac’te kronometrede ilk turu kaydedince süre ve düğmeler yerinden oynamıyor, parolanın uzunluğu değişince yenisi üretiliyor | On the Mac, the first lap no longer moves the stopwatch, and a new password length makes a new password at once
    Mac’te Dosya rafı, sen karta gelmeden dosyalarını açmıyor, yanıt vermeyen ağ diskini söylüyor | On the Mac, the file shelf opens no file before you reach the card and says when a network disk does not answer
    Mac’te AI limitleri eski ölçümün gününü de yazıyor, dünkü saat bugünkü gibi görünmüyor | On the Mac, AI limits also name the day of an old reading, so yesterday’s time no longer looks like today’s
    Mac’te Hava, Hava kalitesi, İşlemci, AI limitleri, Ortak Saat, Git, Mola ve Dosya araçları kartları tek bakışta okunuyor | On the Mac, the weather, air, processor, AI limits, shared hours, Git, break and file tool cards read at a glance
    Mac’te Dosya rafı teslimden önce biçimi, dosya sayısını ve boyutu kontrol ediyor, dosyalarını değiştirmiyor | On the Mac, the file shelf checks format, number and size before you hand something in, and never changes your files
    Mac’te yağış kartı, yağmur yağarken sonraki saatlerin en sakinini söylüyor | On the Mac, the rain card names the calmest coming hour while it rains
    Mac’te Ağ trafiğinde alınan ve gönderilen veri çizginin biçimiyle de ayrılıyor, sıkıştırılan tepe belli oluyor | On the Mac, received and sent traffic also differ in the form of their lines, and the chart shows where a peak is compressed
    Windows’ta çalışma ritmi kartı yenilendi: seçili gün, hedefi ve haftası tek bakışta, eski haftalar oklarla açılıyor | On Windows, the study rhythm card is new: the chosen day, its goal and its week at a glance, with earlier weeks behind the arrows
    Windows’ta AI limitleri, Zamanlayıcı, Takvim, Ay evresi, Hava, Ders odağı ve Aylık harcama kartları sadeleşti | On Windows, the AI limits, timer, calendar, moon, weather, study focus and monthly spending cards are simpler
    Orbit bozuk bir kayıttan sonra son sağlam kopyayı koruyor, Windows’ta bekleyen çalışma süresi yeniden kaydedilebiliyor | Orbit keeps the last good copy after a damaged file, and on Windows study time that is waiting can be saved again
    Mac’te Bugünkü çalışma kartı sadeleşti: tek büyük sayı, hedefin yanında, haftan ve konuların altında | On the Mac, the study card is simpler: one large number, your goal beside it, your week and topics below
    Mac’te genel ölçek ve stil artık bütün kartlara uygulanıyor, kendi ölçeğini seçtiğin kart onu koruyor | On the Mac, the general scale and style now reach every card, and a card with a scale of its own keeps it
    Windows’ta telefon fotoğrafları dik duruyor, takvimde ok tuşları çalışıyor, sıcaklık kartı doğru sensörün adını yazıyor | On Windows, phone photos stand upright, the calendar follows the arrow keys and the heat card names the right sensor
    Mac’te yağış kartı her gün aynı ölçeği kullanıyor, AI limitlerinde yüzdenin kalan hak olduğu yazıyor | On the Mac, the rain card keeps one scale every day, and AI limits say that the percentage is what is left
    Mac’te kronometre turları ve kaldırılan şehir Geri al ile dönüyor, mola uyarısı 5 dakika ertelenebiliyor | On the Mac, Undo brings back stopwatch laps and a removed city, and a break reminder can be snoozed for 5 minutes
    Bozuk bir kayıt artık masanı kapatmıyor, okunabilen kartlar açılıyor ve eski dosya saklanıyor | One damaged part no longer closes your desk, every readable card opens and the old file is kept
    Yakınlar’da kapattığın paylaşım, kayıt yapılamasa da hemen duruyor ve kayıt yeniden deneniyor | Sharing that you turn off in Close Friends stops at once, even if saving fails, and saving is tried again
    Mac’te sunumdan önce not, takvim, görev ve kişi kartlarını tek işlemle ört, sayaçlar açık kalsın | On the Mac, cover notes, calendar, tasks and people with one action before you present, while timers stay in view
    Mac’te rakamlar değişirken bellek artık birikmiyor, uzun süre açık kalan masa daha hafif | On the Mac, changing numbers no longer pile up memory, so a desk that stays open for long is lighter
    Mac’te görevine tahmini süre yaz, Nova boş zamanına sığanı ya da uzun işin ilk bölümünü önersin | On the Mac, give a task an estimated time and Nova offers what fits your free time, or the first part of a longer one
    Mac’te kampüs servisi yetişemeyeceğin sefer yerine sıradakini gösteriyor | On the Mac, the campus shuttle skips a departure that you can no longer reach
    Mac’te yedi günden eski takvim dosyası Sıradaki kartında tarihiyle görünüyor, basınca yenisini seçiyorsun | On the Mac, Upcoming shows the date of a calendar file older than seven days, and a press lets you choose the new one
    Mac’te Dünya saatleri, Günün akışı ve Ortak Saat, Windows’ta Dünya saati Ankara, Pekin, Münih gibi şehirleri kendi adıyla buluyor | The world clock, and on the Mac Day Progress and Time Overlap too, find cities like Ankara, Beijing or Munich by their own names
    Mac’te hava, borsa, haber, not, dosya ve geliştirici kartları baştan çizildi, en önemli bilgi ilk bakışta okunuyor | On the Mac, the weather, money, news, note, file and developer cards are drawn anew, and what matters most is read at a glance
    Mac’te kartlar aynı hareketi çok daha az işlemciyle çiziyor, en çok Ağ trafiği, Nova, Geri sayım ve AI limitleri | On the Mac, cards draw the same motion with far less processor time, most of all Network Traffic, Nova, Countdown and AI limits
    Windows’ta dosya rafı her dosyanın kendi simgesini gösteriyor ve yerinde olmayanı söylüyor | On Windows, the file shelf shows the icon of every file and tells you which one is no longer in its place
    Windows’ta Metin karşılaştır bütün farkları buluyor, oklarla birinden diğerine geçiyorsun | On Windows, Compare text finds every difference and the arrows take you from one to the next
    Windows’ta şehir, renk, birim ve tarih kartın üstünde seçiliyor, listeden kaldırdığını Geri al ile geri getirebiliyorsun | On Windows you choose cities, colors, units and dates on the card itself, and Undo brings back what you removed from a list
    Mac’te yanıt vermeyen tek bir simge artık diğer dosya ve uygulama simgelerini bekletmiyor | On the Mac, a single icon that does not answer no longer keeps the other file and app icons waiting
    Mac’te güncelleme artık yarıda kalmıyor. Yeniden açılınca eski sürüm gelirse bu sürümü bir kez Orbit.dmg ile kur, sonrakiler Orbit içinden kurulur | Updates on the Mac no longer stop halfway. If the old version comes back, install this one once from Orbit.dmg, later ones install inside Orbit
    Her sürümün artık kendi numarası var, güncelleme kurulamazsa Orbit nedenini söylüyor | Every version now has a number of its own, and Orbit tells you why if an update could not be installed
    Windows’ta emoji ve Japonca, Korece, Çince adlar boş kutu yerine doğru görünüyor, harfler her ekran ölçeğinde düzgün aralıklı | On Windows, emoji and Japanese, Korean or Chinese names appear instead of empty boxes, and letters are evenly spaced at every display scale
    Mac’te Orbit artık macOS’un widget galerisinde, Nova’yı masaüstündeki widget’tan da başlatabilirsin | On the Mac, Orbit is now in the widget gallery of macOS and Nova also starts from a widget on the desktop
    Çalıştığın konuyu yaz, haftalık grafikte her gün konularının renklerine ayrılsın | Say what you work on and each day of the study chart splits into the colors of its topics
    Orbit kaç kurulumda açık olduğunu sayıyor, ad ve cihaz kimliği göndermiyor, Ayarlar → Gizlilik’ten kapatabilirsin | Orbit counts how many installations are open, sends no name or device number, and lets you turn it off in Settings → Privacy
    Pil azaldıkça sarıya ve kırmızıya dönüyor, %10’da ve %5’in altında açıkça uyarıyor | The battery turns yellow and red as it empties, with clear warnings at 10% and below 5%
    Günün akışında hayvanlar nehre yürüyerek geliyor, su içiyor ve uzaklaşıyor | Animals walk to the river in Day Progress, drink and leave again
    Müzik kartı şarkı geçişinde ve kısa kesintide hata göstermiyor, eksik kapakları alabiliyor | Music cards survive song changes and short interruptions, and can load missing covers
    Yeni sürüm bildirimi yenilikleri kartın içinde gösteriyor | The update notice shows what is new right in the card
    Bugünkü çalışmada saatler, haftanın toplamı ve günlük hedef | Hours, week totals and a daily goal in Study Today
    Kaset makaraları gerçek bir teyp gibi hızlanıyor, uzun atlamada sarıyor | Tape reels speed up like a real deck and wind through long jumps
    Taşırken kartlar birbirinin kenarına ve eşit boşluğa oturuyor | Cards settle on shared edges and equal distances while you move them
    Bütün kartlar iki ortak boyda, yan yana tam hizalanıyor | Every card has one of two sizes and lines up with the next
    Yapay zekâ limitleri canlı bir sıvıyla doluyor, ayrıntılar imlecin altında | AI limits fill with a living liquid, with details under the pointer
    Ağ trafiğinde 60 saniye, bağlantı türü ve Gbps | Sixty seconds, the connection type and Gbps in Network Traffic
    Nova çalışan sayacı zaman çizgisinde gösteriyor | Nova shows the running counter on its timeline
    Güncelleme Mac parolası istemiyor ve her zaman en yeni sürümü kuruyor | Updates need no Mac password and always install the newest version
    Pil, işlemci ve grafik sıcaklığı | Battery, processor and graphics temperature
    Claude limitleri tarayıcı açmadan kartta | Claude limits on the card without opening a browser
    """

    struct Entry: Equatable, Hashable {
        let turkish: String
        let english: String
        var text: String { orbitText(turkish, english) }
    }

    static let included = entries(text)

    static func entries(_ text: String) -> [Entry] {
        text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, parts.allSatisfy({ (1...160).contains($0.count) }) else { return nil }
            return .init(turkish: parts[0], english: parts[1])
        }
    }

    /// The release page lists the lines once per language. Anything else on
    /// the page is ignored and nothing on it is ever followed or run.
    static func published(_ page: String) -> [Entry] {
        var lists: [[String]] = [[], []], current: Int?
        for line in page.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("#") {
                current = line.hasSuffix("Yenilikler") ? 0 : line.hasSuffix("What’s new") ? 1 : nil
            } else if let current, line.hasPrefix("- ") {
                lists[current].append(String(line.dropFirst(2)))
            }
        }
        guard lists[0].count == lists[1].count, lists[0].count <= 40 else { return [] }
        return zip(lists[0], lists[1]).filter { (1...160).contains($0.count) && (1...160).contains($1.count) }
            .map { .init(turkish: $0, english: $1) }
    }

    /// Lines that the reader has not had yet.
    static func since(_ known: String?, in entries: [Entry]) -> [Entry] {
        guard let known, let end = entries.firstIndex(where: { $0.english == known }) else { return [] }
        return Array(entries[..<end])
    }

    private struct Page: Decodable { let body: String? }
    static func page(_ data: Data) -> [Entry] {
        published((try? JSONDecoder().decode(Page.self, from: data))?.body ?? "")
    }

    /// Asked only when a person opens the list. Sends nothing about Orbit's user.
    static func fetch(build: Int) async throws -> [Entry] {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 15
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/bedirhancceylan/Orbit/releases/tags/orbit-mac-\(build)")!)
        request.setValue("Orbit-macOS", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 256 * 1024 else { throw URLError(.badServerResponse) }
        let known = Set(included)
        return page(data).filter { !known.contains($0) }
    }
}
