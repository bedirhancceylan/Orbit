# Orbit’te takvim ve kampüs servisi

## Sıradaki ve Teslimler

Takvim kartının bağlam menüsünden **Sıradaki** modunu seç. Soldaki takvim simgesi ay görünümüne döner. **+** ile ayrıntıları aç. Büyük sayı sıradaki kayda kalan süredir. Bugünün saatli kayıtları altında tek bir çizgide durur, ince dik çizgi şimdiki zamandır. Ders, sınav, ödev ve görüşme filtreleri bağımsız çalışır. Başlık, başlangıç, saat dilimi ve isteğe bağlı salon gir. Teslim saati bilinmiyorsa **Saat yok** seç. Tüm gün etkinliğinde son günün bitişi, sonraki günün başlangıcıdır. Saati geçmiş bir ödev **Teslim zamanı geçti** ifadesiyle görünür. Bu durum ödevin teslim edilip edilmediğini göstermez.

- **Takvimleri göster** düğmesine bastığında macOS erişim isteyebilir. [Apple, EventKit ile etkinlik okuma için tam erişim gerektiriyor.](https://developer.apple.com/documentation/eventkit/accessing-the-event-store) Orbit, takvim adlarını seçim için listeler. Sadece seçilen takvimden önümüzdeki 120 gün için en fazla 2.000 etkinlik okur. **Kısmi takvim** uyarısı varsa eksik etkinlikler için kaynağı kontrol et. Orbit takvime yazmaz. **Bağlantıyı kes** geçici etkinlikleri temizler.
- SUCourse hesabında [Moodle takvim dışa aktarımı](https://docs.moodle.org/503/en/Calendar_export) açıksa dosyayı tarayıcıdan indir. **Takvim dosyası seç (.ics)** ile yerel kopyasını al. Bu işlem abonelik oluşturmaz. Apple Takvim’de zaten bağlı bir aboneliği yukarıdaki takvim seçicisinden seçebilirsin. Orbit portal girişi, parola veya gizli bağlantı istemez.
- Aynı dosyayı tekrar seçmek mevcut kaynağı günceller. Dosya taşındıysa veya yeni bir adla indirdiysen önce ilgili kaydın **Yenile** düğmesine bas. Aynı kaynaktaki UID ve varsa özgün RECURRENCE-ID eşleşir. Ayrı kaynaklardaki aynı adlı etkinlikler ayrı kalır. Kısmi güncellemede açıkça iptal edilmemiş ve aktarımda hiç yer almayan bağımsız kayıtlar korunur. Kopyayı tümüyle değiştirmek istersen **Kaldır** ile Orbit’ten silip yeniden ekle. Asıl dosya değişmez. Yedi günden uzun süre önce okunan kopya, kaydı gösteren kartta **Eski veri** ve okuma tarihiyle belirtilir. [Yazıya basınca dosyayı yeniden seçersin.](Showcase/cards/03-siradaki-ve-teslimler.md#eski-kopya) Okuma başarısız olursa önceki kopya ve tarihi kalır.
- UTF-8 VEVENT içeren dosyalar en çok 2 MB, kartın yerel kayıtları toplam 1.500 etkinlik olabilir. Günlük, haftalık, aylık ve yıllık tekrarlar başlangıçtan iki yıl ileriye kadar açılır. Desteklenmeyen tekrar seçenekleri ve tanınmayan saat dilimleri içe aktarımı durdurur. Önceki kopya korunur. Saat dilimi yoksa dosyadaki genel bölge, o da yoksa aktarım sırasındaki yerel bölge kullanılır.
- İçe aktarılan kayıt ve elle girdiğin alanlar Orbit’in yerel ayarlarında saklanır. Dosya yolu ile ham etkinlik kimliği yerine bunların özetleri kullanılır. EventKit etkinlikleri kalıcı kopyaya eklenmez. Türü yanlış görünen bir dış kaydı, ayarlarda **Tür** menüsünden düzeltebilirsin. **Varsayılan** ile otomatik sınıflandırmaya dönersin. Bu seçim kaynak takvime yazılmaz.

**Takvimde serbest** olarak işaretli bir etkinliği ajandada görebilirsin. Bu etkinlik [Nova](Showcase/cards/boslugum.md) kartındaki çalışma aralığını kapatmaz. Teslim saati bilinmeyen bir ödevde yalnız tarih ve **Saat belirtilmedi** ifadesi görünür.

### Ödevden yerel görev oluştur

Ödevin altında **Görev oluştur**’u seç. Başlığı ve teslim zamanını kontrol ettikten sonra işlemi onayla. [Bugünün Üçü](Study.md) kartında bir görev oluşur. Üç iş zaten seçiliyse bu görevi **Diğer görevler** içinde bulursun. Aynı teslimde yeniden **Göreve git**’i seçtiğinde mevcut görev açılır.

Etkinlik kaynaktan kaldırılsa da oluşturduğun görev kalır. **Orbit’te tamamlandı**, yalnız yerel görevi anlatır. Orbit ödevi okula göndermez.

## Kampüsten Çıkış

Karta tıkla, favori güzergâhı ve yönünü seç. Kalkış durağını, tarife dönemini ve son kontrolü ayrıntılardan doğrula. **Yönü değiştir** aynı güzergâhın varsa ters yönünü yükler. Çıkış anı, kalkıştan yürüyüş süresi ile güvenlik payının çıkarılmasıyla hesaplanır. Saatler Europe/Istanbul bölgesine bağlıdır. Ara durak varışlarını kalkış gibi kullanma.

Güvenlik payı bittiğinde kart **Payın azaldı** der. Yürüyüş süresi de artık yetmiyorsa yetişebileceğin sıradaki sefere geçer ve öncekine yetişemeyeceğini saatiyle yazar. O gün yetişebileceğin başka sefer kalmadıysa **Bugün başka sefer yok** ifadesini görürsün. [Nova](Showcase/cards/boslugum.md) için seçtiğin sefer kaçıyorsa Nova bunu söyler, senin yerine başka bir sefer seçmez.

Gömülü dönem kopyası [Sabancı Üniversitesi’nin resmî servis tarifesinden](https://www.sabanciuniv.edu/tr/kampus-shuttle-seferleri) 28 Aralık 2026’da kontrol edildi. 30 Ekim–30 Aralık 2026 aralığı için 4. Levent, Kadıköy, Kurtköy Metro, Viaport, İçmeler Marmaray ve Çekmeköy yönleri kayıtlıdır. Gece seferlerinin rezervasyon koşullarını ve olası duyuruları üniversitenin sayfasından kontrol et. Uygulama araç takibi, bilet veya rezervasyon işlemi yapmaz.

- Dönem bittikten sonra otomatik tahmin veya uyarı yapılmaz. Kart son geçerli günü yazar, **Güncel saatleri bul** ayarları açar ve resmî bağlantı en üstte durur. Resmî bağlantıdan doğrulanan tarihleri ve kalkışları **Elle tarife ekle** ile gir. Saatleri boşlukla ayır, sefer olmayan günleri boş bırak.
- **Tatil veya özel gün** seçilen tarihte haftalık programın yerine geçer. Boş liste o gün servisi kapatır. **Geri al** haftalık tarifeyi geri getirir. Değişiklikler yereldir. Sunucudan otomatik tarife ve tatil güncellemesi yoktur.
- **Bu sefer için çıkışta bir kez bildir** seçeneği paketlenmiş Orbit.app içinde sistem bildirim izniyle çalışır. Tekrarsız ve sessizdir. Düzenleme, kartı kaldırma veya **Kapat** bekleyen uyarıyı iptal eder. Sonraki seferler için tekrar seçmek gerekir.

## Kontrol

`swift test --filter CampusTests` sentetik verilerle izin kararını, hassas alanların elenmesini, saat dilimi ve yaz saati değişimini, gün sonunu, çakışmaları, tekrarlı aktarımı, iptali, özel günleri, gece yarısını ve eski tarifeyi denetler. Gerçek takvim içeriğini okumaz, bildirim izni istemez. Sistem izninin çalışma sırasında geri alınması, gerçek dosya seçici ve bildirimin ekranda teslimi ayrıca kullanıcı izniyle doğrulanmalıdır.
