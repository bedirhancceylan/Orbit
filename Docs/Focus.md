# Orbit • Sayaç ve Ders Odak

Klasik Timer'da süreyi dakika veya `mm:ss` olarak yazıp doğrula. Örneğin 90 dakika için `90` veya `90:00` kullan. 1×1 ve 2×1, önayarlar, etiket, ses ve çalma süresi aynı sayaca bağlıdır. Ses ile macOS bildirimi ayrı tercihlerdir. İlk bildirim izni yalnız ayardan istenir. Reddedilse de sayaç çalışır. Bildirimde ders adı veya başka özel veri gösterilmez. Sistem bildirimine ikinci bir ses eklenmez. Uygulama tamamen kapalıyken alarm zamanlanmaz.

Klasik sayaç, işlem açıkken uyku dahil geçen süreyi Swift ContinuousClock üzerinden izler. Saat ileri veya geri taşınırsa kayıtlı bitişi düzeltir. Uygulamanın kapalı olduğu aralıkta yalnız kayıtlı bitiş tarihi kullanılabilir. O aralıkta sistem saati de değişmişse gerçek geçen süre garanti edilemez. Açılışta önceden çalmış alarm veya eski bitiş tekrar çalınmaz.

## Ders Odak

1. Timer ayarlarından **Ders Odak** modunu seç. Masaüstündeki kartın rakamlarına veya **Özel** düğmesine tıkla.
2. Konunu yaz. Saat simgesinden en son kullanılan 20 farklı konuya ulaşabilirsin. Süreleri doğrudan gir veya odak / mola seçimlerinden birini kullan. 25/5, 50/10 ve 90/15 dakika çiftleri hazırdır. `26:20` girişi 26 dakika 20 saniyedir.
3. **Odaklan** ile başlat. Duraklama sırasında **Devam et** aynı turu sürdürür. Sıfırladığında o ana kadar çalıştığın süre geçmişte kalır. Mola ve sonraki tur elle başlar. Widget görünmese de sayaç çalışmaya devam eder.

[Ders Odak](Showcase/cards/02-ders-odak.md) · [Timer ayarları](Showcase/Arayuz.md)

<img src="Showcase/assets/screens/kart-gorunumu-m102.webp" width="320" alt="Ders Odak kartında serbest odak için 25 dakika hazır. Altta Başlat düğmesi var.">

## Konular ve geçmiş

Girdiğin konu, kartla birlikte saklanır. Çalışmaya başladığında turun kaydına yazılır. Nova’da konu yazmak isteğe bağlıdır. Ad vermediğin süre geçmişte ve grafikte **Sınıflandırılmamış** görünür.

Tur sürerken yeni konuyu yazıp Enter’a bas. O ana kadar çalıştığın süre önceki konuda kalır. Sonraki süre yeni konuya eklenir. Tur duraklatılmışsa yeni konuya süre eklenmesi çalışmaya devam ettiğinde başlar. Molada veya tur bittikten sonra yazdığın konu bir sonraki çalışma için geçerlidir. Sayacı sıfırlaman gerekmez. Nova’da ise biten turun başlığındaki etiket o tura ad verir.

Örneğin 25 dakikalık tek turda 10 dakika Fizik, 5 dakika Matematik ve 10 dakika Kimya çalışabilirsin. Arada iki dakika duraklatsan da toplam çalışma süren 25 dakika kalır.

Önceki sürümde ad verilmeden başlayıp sonradan konu girilmiş ve hâlâ açık olan bir çalışma ilk yeniden yüklemede bu konuyu alır. Eski sürümlerde kaydedilmiş, tamamlanmış isimsiz turların konusu kendiliğinden tahmin edilmez.

Kataloğun solundaki **Günlük çalışma** bölümüne gir. Dar pencerede **… → Günlük çalışma** kullan. Orbit menüsü, Hub, Çalışıyorum kartının **Bugün** göstergesi ve Ders Odak ayarlarındaki **Geçmiş** düğmesi de aynı pencereyi açar. Grafikte günlere tıkla, oklarla birer gün gez veya tarihe basıp takvimden istediğin günü seç. **Bugün** son yedi güne geri döner.

- **Konular** aynı konuya ait turları toplar. Büyük/küçük harf ve fazladan boşluk farkları gruplamayı etkilemez. Büyük harfler Türkçede ve İngilizcede farklı yazıldığı için I, ı, İ ve i aynı harf sayılır. Bunun dışındaki her fark ayrı konudur. **CS 301** ile **CS301** iki satırda görünür. Günlük satırlar saat, dakika, saniye biçimindedir. Gece yarısını geçen süreler günlere bölünür.
- **Oturumlar** seçili günle kesişen turları listeler. Tek konulu bir turda kalemle konuyu veya süreyi düzelt ve **Kaydet** seç. Konu alanını boşaltırsan tur sınıflandırılmamış olur. Devam eden çalışma için kartın konu alanını kullan.
- Birden fazla konuyla çalıştıysan turun yanındaki oku seç. Bir bölümün adını değiştirdiğinde diğer bölümlerin adı ve süresi korunur. **Süreyi değiştir** ile turu sonundan kısaltabilirsin. **Devam** ile hangi bölümlerin kısalacağını veya silineceğini incele. Son adımda onaylayana kadar kayıt aynı kalır.
- Örneğin 15 dakika Matematik ve ardından 10 dakika Kimya çalıştın. Toplamı 12 dakikaya indirirsen yalnız 12 dakika Matematik kalır. Düzenleme, gece yarısını geçen bir turun iki güne yayılan tüm bölümlerini kapsar.
- Konular, gün dökümü ve oturum geçmişi bu Mac’te kalır. [Yakınlar](Showcase/cards/yakinlar.md) ile hesap açmadan çalışma veya mola durumunu paylaşabilirsin. [Özel sunucu hesabında](Accounts.md) paylaşımı açarsan onayladığın arkadaşların bugünkü toplam süreni de görür.

[Haftalık çalışma grafiğini incele](Showcase/cards/04-bugunku-calisma.md)

### Konuların renkleri

Bir konu ilk çalıştığın an bir renk alır ve onu korur. Kart, geçmiş penceresi ve Nova aynı rengi kullanır. Konusuz süre mavidir. Renk kayıtlara yazılmaz, her açılışta geçmişinden yeniden bulunur. Bu yüzden eski bir turun konusunu geçmişte değiştirirsen renkler yeniden dağılabilir.

Sekiz renk var. Dokuzuncu konudan itibaren aynı renkler çerçeve olarak kullanılır, böylece on altı konu birbirinden ayrılır. Yeni konu, boş olan veya iki aydır çalışmadığın bir konudan kalan ilk rengi alır. Hepsi doluysa en uzun süredir çalışmadığın konununkini alır. Eski konuya dönersen o da yeni bir renk alır. Renk tek başına bilgi taşımaz, adını ve süresini her zaman yazıyla da görürsün.

### Tek turda üç konu

Saat 14.00’te Fizik, 14.10’da Matematik çalışmaya başladın. 14.15’te duraklatıp 14.17’de Kimya ile devam ettin ve 14.27’de bitirdin. **Oturumlar** listesinde **3 konu · 25 dk** görürsün. İki dakikalık ara bu toplama girmez.

- Son bölümde Biyoloji çalıştıysan 14.17–14.27 satırını seç, adını düzelt ve **Kaydet**’e bas. Yalnız o bölüm değişir.
- Toplam çalışma süresini düzeltmek için **Süreyi değiştir**’i seç. `0:12:00` yazıp **Devam**’a bas. Matematikten 3 dakika ve son bölümün tamamı çıkarılacak. Onaylarsan aynı turda 10 dakika Fizik ve 2 dakika Matematik kalır. **Vazgeç** ile 25 dakikalık kaydı koruyabilirsin.

### Bir saniyeden kısa çalışmalar

[Nova](Showcase/cards/boslugum.md) kartında 0,4 saniye çalışıp turu bitirirsen geçmişte **<1 sn** görürsün. Kayıtta 0,4 saniye korunur. Ayrı zamanlarda 0,6 ve 0,7 saniye çalıştıysan toplam 1,3 saniyedir ve ekranda **1 sn** görünür. Hiç çalışma süresi geçmediyse yeni kayıt oluşmaz.

### Duraklatırken konuyu değiştirmek

Fizik çalışırken 10. dakikada duraklatıp konuya Kimya yazdın. **Oturumlar** ayrıntısında 10 dakika Fizik görünür. Kimya, devam ettiğinde başlayacak konudur. Bu sırada ayrıntıyı okuyabilir, sonraki konuyu karttan değiştirebilirsin.

Üç dakika daha çalışırsan aynı turda 10 dakika Fizik ve 3 dakika Kimya kaydedilir. Devam etmeden turu bitirirsen geçmişte yalnızca 10 dakika Fizik kalır.

### Uzun bir kaydı incelemek

Aynı konuya birkaç kez döndüysen doğru bölümü başlangıç ve bitiş saatlerinden bul. Konu adı uzun olduğunda alt satıra geçer. Seçtiğin satırı çerçevesinden ve kalem simgesinden tanıyabilirsin.

Süreyi kısaltırken değişecek bölümlerin listesini sonuna kadar kaydır. Makas simgesi kısalacak bölümü, çöp kutusu silinecek bölümü gösterir. **Vazgeç** ile düzenlemeden çıkabilir, son adımda **Süreyi değiştir** ile işlemi onaylayabilirsin.

Ekran okuyucu için salt okunur her aralıkta konu, başlangıç ve bitiş saati ile süre tek metinde yer alır. Kısaltmayı onaylamadan önce eski ve yeni süreyi birlikte inceleyebilirsin. Düzenleme alanlarının erişilebilir adları **Çalışma konusu** ve **Tur süresi** olarak ayırt edilir.

## Çalışıyorum kartı

Kart mevcut sayaçları izler. Timer, Kum saati, Kronometre veya bir Ders Odak ya da Pomodoro çalışma turu başlattığında üstte **Çalışıyorsun** görünür. Duruma tıklamak ilgili sayacı açar. Altında bugünkü toplam süren büyük yazılır. Kart başka sayaç oluşturmaz ve mevcut sayacın süresini değiştirmez.

Etkin bir çalışma yoksa devam eden mola **Moladasın** olarak görünür. Duraklatılmış, sıfırlanmış ve alarm çalan sayaçlar süreye eklenmez. Yakınlar’da son etkin sayaç durduğunda çalışma durumu kaldırılır. Özel sunucu hesabında paylaşım açıksa, etkin tur olmadığında arkadaşların seni çevrimiçi görür. Mac uyuduğunda, oturum kilitlendiğinde veya Orbit’ten çıkıldığında durumun **Dışarıda** olur.

**Bugün · Tüm sayaçlar** arşivdeki saat dilimine göre o günün net toplamını gösterir. Aynı saniyede çalışan sayaçlar bir kez sayılır. Ders Odak dışındaki sayaçların yalnızca o günkü etkin zaman aralıkları yerel düzenle kaydedilir. Mola, uyku, kilitli oturum ve Orbit’in kapalı kaldığı süre otomatik toplama dahil edilmez. **Günlük çalışma** ve **Ders Odak · Son 7 gün** konu geçmişine dayanır. Diğer sayaçlar bu geçmişe otomatik ders kaydı eklemez.

Arkadaş eklemediysen kartın ortasında Ders Odak’ın son yedi günü sütunlarla görünür. Arkadaşların olduğunda her biri adı ve durumuyla bir satır alır. Yakınlar’da eşleştiklerin önce, özel sunucudakiler sonra gelir. Üç kişiden fazlası için sağ alttaki oka bas. Alttaki satır kaç kişiye izin verdiğini, bekleyen istekleri veya bağlantının kesildiğini söyler. Özel sunucuya ulaşılamadığında oradaki kişilerin yanında **Güncel değil** yazar.

Örneğin 30 dakika Timer çalıştırıp bunun son 10 dakikasında Ders Odak ile fizik çalışırsan **Bugün · Tüm sayaçlar** 30 dakika, **Günlük çalışma → Konular** fizik için 10 dakika gösterir.

## Çalışma süresi nasıl hesaplanır?

Ders Odak turları otomatik kaydedilir. Klasik Timer ve bağımsız Pomodoro otomatik olarak günlük döküme eklenmez.

Odakta SuspendingClock ile yalnız cihazın uyanık olduğu süre ölçülür. Duraklama, uyku ve mola süreleri çalışmaya eklenmez. Normal çıkışta, uykuya geçince ve oturumu kilitlediğinde Ders Odak duraklar. Beklenmedik kapanışta son kalıcı kontrol noktasından duraklatılmış halde açılır. Kontrol noktası aralığı yaklaşık 10 saniyedir. Kapanmadan hemen önceki kaydedilememiş süreyi **Günlük çalışma → Oturumlar** bölümünden düzeltebilirsin.

Hızlı panelde Bugün ve Son 7 gün, arşivde yazan saat dilimine göre hesaplanır. Çakışan saniyeler ilk başlayana, aynı anda başlayan aralıklar ders adı sırasına göre tek kez yazılır. **Oturumlar** sekmesinde durmuş veya tamamlanmış kaydın etiketini ve süresini düzenleyip onayla. Duraklatılmış oturumun düzeltilen süresi hedeften küçük olmalıdır. Kalan süre buna göre güncellenir. Süre kısaltılırsa sondan kesilir, uzatılırsa son aralık genişler.

## Klasik Timer ile çalışmayı kaydetme

Sayaç bitince alarmı kapatıp **Çalışma olarak kaydet** seçeneğini kullan. Orbit aynı turu bir kez ekler. Elle kayıtta toplam süre, bitişten geriye doğru tek bir aralık olarak işlenir. Sayacı duraklattıysan veya Mac uyuduysa sürenin günler arasındaki dağılımı yaklaşık olabilir.

## Doğrulama

`swift test --filter FocusTests` ve `swift test --filter TopicHistoryTests` sahte saat ve bildirim katmanları kullanır. O06–O10 için çift tıklama, reset, bağımsız sayaçlar, uyku, kurtarma, 15 dakika net çalışma, takvim sınırları, 23 saatlik gün, çakışma, yinelenen kayıtları önleme, arşiv düzeltme ve saat sıçramalarını sınar. `Scripts/focus.sh` uygulamanın kendi test pencerelerinde konu ve süre girişi, gün seçimi, kalemle düzenleme ve kayıt işlemini sınar. Ekran görüntüleri sentetik verilerle üretilir. Fiziksel uyku ve izinli macOS bildirimi bu testlerin dışında kalır.
