# Orbit widget kataloğu

[Seçki](Showcase/README.md) dört bölümde 16 kart içerir. Her kartı tek başına ekleyebilirsin.

| Bölüm | Kartlar |
| --- | --- |
| Çalışma | Bugünün Üçü, Ders Odak, Sıradaki ve Teslimler, Bugünkü çalışma |
| Yeni | [Nova](Showcase/cards/boslugum.md), [Dosya İskelesi](Showcase/cards/dosya-iskelesi.md), [Metin Merceği](Showcase/cards/metin-mercegi.md), [Ortak Saat](Showcase/cards/ortak-saat.md) |
| Günlük | Sayaç, Yağış tahmini, Müzik, Kampüs servisi |
| Sistem | CPU ve Bellek, Ağ etkinliği, Pil, AI Limitleri |

**Çalışma → Dördünü ekle** ile ilk dört kartı birlikte yerleştirebilirsin. Onaydan sonra yalnızca etkin profilde eksik olanlar eklenir. Yer yetmezse düzen değişmez. [PDF Paketi](Showcase/cards/pdf-paketi.md) ve [Palet](Showcase/cards/palet.md) Dosya İskelesi’nin kendi menüsünde yer alır.

Katalogda, ayrıntı penceresinde ve sürüklerken gördüğün kart, masaüstüne eklenen kartın kendisidir. Yalnızca ölçeği değişir. Seçtiğin görünüm (Koyu, Cam, Saydam) katalogda da uygulanır.

Önizlemede örnek veriler kullanılır. Bunlar kartın kaydına yazılmaz ve kart ağa, dosyalarına veya izinlere erişmez. [Masaüstünde](Showcase/Masaustu.md) görevler ve takvim boş başlayabilir. Ders Odak’ta tur başlayana kadar çiçek sabit kalır. **Net ders** yalnızca günlük ders aralıklarını, **Tüm sayaçlar** çakışmaları birleştirerek bütün sayaçları gösterir. Geçmişe geçmek için Bugünkü çalışma kartını aç.

Mac kataloğunda 27 ana kart, 73 araç ve 16 Seçki görünümüyle toplam 116 seçenek var. [Timer](Focus.md) ve [AI Limitleri](Limits.md) ana kartlardandır. Ana kartlarla diğer araçlar aynı işlevin farklı görünümlerini sunabilir. Örneğin CPU History ve CPU & Memory aynı `activity` anahtarını kullanır. Kaynak kodda toplam 75 [işlev türü](../Sources/Desk/UI/Catalog.swift) bulunur.

Orbit 4.1’de Ders Masam kartı, Yaşayan Masa modu ve dosyadan token sayan eski araç kaldırıldı. Normal [Desk](Desk.md), [Bugünün Üçü](Study.md) ve [Ders Odak geçmişi](Focus.md) kullanılmaya devam eder. Eski düzeninde kaldırılan bir kart veya favori varsa ilk kayıtta özgün düzenin bir kopyası `layout.json.pre-4-1` adıyla aynı klasörde tutulur. Eski 24 numarası başka bir karta atanmadı.

**… → Klasik düzen → Beş kartı ekle** önceki beş kartlık seçimi açar. Bir Ink kartını klasik görünümüne döndürmek için kart ayarlarından **Klasik** seç. Ink görünümlerinin yıldızları ayrı tutulur. Ders Odak’ı aramak veya Favoriler’den eklemek, klasik Timer’ın yıldızını değiştirmez.

## Kategori rehberi

**Kategoriler** içindeki 12 bölüm önce önerilen tasarımları gösterir. Kategorinin sonundaki **Diğer görünümler** ile alternatifleri açabilirsin. Arama, Favoriler ve kayıtlı masaüstleri bu filtreden etkilenmez.

Önizlemeyi veya kart adını masaüstüne sürükle. Yıldız favorilere ekler. ⌘F ile kartları Türkçe ya da İngilizce ara. **Masaüstünde** bölümünde arama, yerleştirdiğin kartlarla sınırlıdır. Bu bölümde **Düzenle**’yi seçerek kartları birlikte taşıyabilirsin.

Bu tablo 73 araç görünümünün [katalogda](../Sources/Desk/UI/CatalogEntry.swift) nerede bulunduğunu gösterir. **Ders** ve **Kampüs** sık kullanılan araçlara kısayollar içerir. Kum saati ayrıca **3B ve görsel**, Sahne **Keyif**, Ses aygıtları ise **Sistem** altında da bulunur. Aynı tasarımı hangi kategoride yıldızlarsan yıldızla, **Favoriler**’e tek kez eklenir.

| Kategori | Araçlar |
| --- | --- |
| Ders | Pomodoro, Kronometre, Kum saati, Not, Okuma listesi, Anımsatıcılar, Molalar, Hesap makinesi |
| Kampüs | Anımsatıcılar, Takvim, Dünya haritası, Polen, Not |
| Günlük | Takvim, Anımsatıcılar, Hava durumu, Hava kalitesi, Yağış radarı, Haberler, Akıllı ev |
| [Saat ve sayaç](Showcase/assets/screens/katalog-saat-ve-sayac.webp) | Kronometre, Pomodoro, Kum saati, Geri sayım, Kartlı saat, Sade saat, Kelime saati, Dünya saati, Saat, Dönem ilerlemesi, Günün akışı |
| Çalışma alanı | Not, Okuma listesi, Uygulamalar, Kestirmeler, Pano, Dosya rafı, Klasör, Çöp Sepeti, Web sayfası |
| [Geliştirme](Showcase/assets/screens/katalog-gelistirme.webp) | GitHub, Git projesi, Pull request’ler, Yerel sunucular, Site yanıtı, Terminal, Metin karşılaştır |
| Sistem | Sistem, İşlemci yükü, Pil, Pil gücü, Sıcaklık, Giriş aygıtları, Kamera ve mikrofon, Ağ etkinliği, Diskler, USB ve ekranlar, Time Machine, Uygulama süresi, Hız testi |
| Sağlık | Molalar, Nefes, Su, Polen |
| Finans | Döviz, Hisse, Kripto, Gelir |
| Araçlar | Hesap makinesi, Birim çevirici, Parola üreteci, Araç kutusu, Dosya araçları |
| Keyif | Müzik, Ses aygıtları, Fotoğraflar, Futbol, Günün sözü |
| 3B ve görsel | Kır evi, Bilgisayarım, Sahne, Dünya haritası, Ay, Güneş, Yıldızlar, Ayna |

## 27 ana kart

Galeride Timer ilk sıradadır. Aşağıdaki tablo [PanelID](../Sources/Desk/Desktop/PanelID.swift) sırasıyla masaüstüne eklenen kartları anlatır. Galeri önizlemeleri örnek içerik gösterebilir. Kartın seçeneklerine sağ tık menüsünden ulaşabilirsin. Denenen özellikler ve izin gerektiren işlemler için [doğrulama raporuna](Validation.md) bak.

| ID | Kart ve işlev anahtarı | İlk görünüm ve veri kaynağı | Etkileşim ve sınır |
| --- | --- | --- | --- |
| 01 | Air Quality · `air` · Kare | Konum seçimiyle CAMS ve Open-Meteo. | Saatte bir hava kalitesi ve kirleticiler. UV ve polen kapsamı değişir. |
| 02 | Countdown · `countdown` · Yatay | Yerel saat, ilk hedef gelecek yılbaşı. | Başlık ve hedef tarih değişebilir. Bir gün 24 saat sayılır. Hedefte sıfırda kalır, alarm çalmaz. |
| 03 | Clock · `clock` · Yatay | Yerel saat veya seçilen saat dilimi. | Analog ibreler ve sayısal saat birlikte ilerler. 12 veya 24 saat biçimi seçilebilir. |
| 04 | Files · `dropZone` · Yatay | Boş raf ve seçilen dosyalar. | Dosya seç veya sürükle. Üç kayıtlık sayfalar. Kaldırma yalnızca bağlantıyı siler. |
| 05 | Timer · `timer` · Yatay | Yerel, başlangıçta 5 dakika. | Bağımsız sayaçlar, etiket, elle süre girişi, duraklatma, sıfırlama ve bitiş alarmı. Uyku ve kapalı uygulama sınırları aşağıda. |
| 06 | Day Progress · `day` · Kare | Yerel veya seçilen saat diliminde gün uzunluğu. | Yüzde ve kalan süre yaz saatine uyar. Profil konumuyla güneş yayı yerel olarak hesaplanır. Konum yoksa saat yayı gösterilir. |
| 07 | System · `system` · Yatay | İki saniyede bir yerel ölçüm. | Mach sayaçları, donanım sunarsa GPU, yaklaşık RAM ve başlangıç diski. |
| 08 | Currency · `currencies` · Yatay | ECB günlük referans kurları. | TRY, EUR, USD, GBP, CHF. Üç çapraz kur. Tek sefer veya altı saatte bir kontrol. |
| 09 | CPU History · `activity` · Yatay | Mach işlemci sayaçları. | Saniyede bir çekirdek ortalaması. En fazla 60 örnek bellekte kalır. |
| 10 | Audio Device · `audio` · Yatay | Varsayılan Core Audio çıkışı. | Düzey değişikliği ayrı onay ve sürgü etkileşimi gerektirir. Desteklemeyen çıkışta kontrol kapalıdır. |
| 11 | Stock · `stocks` · Yatay | Sembol seçimiyle Yahoo Finance. | Son fiyat, değişim ve grafik. Tek sefer veya 15 dakikada bir sorgu. Hizmet erişimi değişebilir. |
| 12 | Now Playing · `music` · Yatay | Music veya Spotify masaüstü uygulaması. | [Parça denetimi](Personal.md) için Otomasyon izni gerekir. Süre çubuğuna tıklayabilir veya sürükleyebilirsin. Müzik’ten gelen kapak yerel olarak gösterilir. Spotify kapakları ayrı onayla çevrimiçi alınır. |
| 13 | Weather · `weather` · Kare | Konum seçimiyle Open-Meteo. | 15 dakikada bir güncellenir. Saat seçimi, haftalık tahmin, yağış ve gün ışığı. |
| 14 | Batteries · `battery` · Yatay | 30 saniyede bir yerel pil verisi. | Mac ve yüzde bildiren HID aygıtları. Birden fazla sayfa desteklenir. |
| 15 | Network Activity · `network` · Yatay | Yerel arayüzlerdeki bayt sayaçları. | Alma ve gönderme hızı. Karta tıklayarak son 30 saniyenin ortalamasını ve en yüksek hızını incele. Harici sunucuya bağlanmaz. |
| 16 | Desk · `mac` · Kare | Sistem saati ve IOKit. | Pil bilgisi, yerel saat ve güç kaynağı. [Kahve buharı ve pencere yansıtma](Desk.md) isteğe bağlıdır. |
| 17 | Rain Radar · `radar` · Kare | Konum seçimiyle RainViewer ve Apple Haritalar. | 10 dakikada bir yenilenir. Yakın geçmişteki kareleri, zamanlarını ve kapsama durumunu gösterir. Tahmin değildir. |
| 18 | Storage · `disks` · Yatay | On saniyede bir yerel birimler. | Çubuk doluluğu ve metin boş alanı gösterir. Diske tıklayınca Finder açılır. |
| 19 | CPU & Memory · `activity` · Kare | Üç saniyede bir işlemci, bellek ve işlemler. | Çekirdek yükü, bellek kullanımı ve en yoğun üç işlem. Ok Etkinlik Monitörü’nü açar. |
| 20 | Calendar · `calendar` · Kare | Yerel Gregoryen takvim, pazartesi başlangıcı. | Gün ve ay seçimi, bugüne dönüş. **Sıradaki ve Teslimler** modunda el ile kayıt, yerel ICS dosyası ve izinli EventKit okuma var. |
| 21 | Clipboard · `clipboard` · Yatay | Başlangıçta kapalı. | Onaydan sonra kopyalanan son iki metin bellekte tutulur. Durdurunca silinir. Hassas içerik filtresi her metni tanıyamaz. |
| 22 | Devices · `ports` · Kare | Bu Mac’te güç, USB, ekran ve bağlı birimler. | 10 saniyede bir veya elle yenileme. Dörtten fazla kayıt için sayfalama. Fiziksel boş port sayısı tahmin edilmez. |
| 23 | Caffeine · `toolbox` · Yatay | Başlatma bekler. | Onayla IOKit üzerinden 1–720 dakika boşta sistem uykusunu önler. Ekran uyuyabilir. Yeniden başlatıldığında kilit alınmaz. |
| 25 | Bugünün Üçü · `reminders` · Kare | Boş yerel görev listesi. İsteğe bağlı Anımsatıcılar. | Üç etkin görev sınırı, sıra, tamamla, geri al, geçmiş ve Ders Odak. Harici yazma izin gerektirir. [Kullanım](Study.md) |
| 26 | Kampüsten Çıkış · `clock` · Yatay | Güzergâh seçilmesini bekler. Yerel tarife ve özel günler. | Yürüme süresi ve güvenlik payı, ters yön, süre kontrolü, isteğe bağlı tek bildirim. [Geçerlilik ve kapsam](Campus.md) |
| 27 | Çalışıyorum · `clock` · Kare | Çalışan sayaçların durumu ve [günlük süre](Focus.md). | Mevcut sayaçları izler. Yeni sayaç oluşturmaz. Kişisel çalışma özeti yerel hesapla da kullanılabilir. [Yakınlar](Showcase/cards/yakinlar.md) hesap gerektirmez. [Özel sunucu](Accounts.md) ayrıca bağlanabilir. |
| 28 | [AI Limitleri](Limits.md) · `aiLimits` · Kare | **Geliştirme** kategorisinden veya arama sonuçlarından eklenir. | İmzalı Codex aracı kuruluysa **ChatGPT ile giriş yap** seçeneğini kullan. Kart görünürken hesabın bildirdiği kalan yüzdeleri ve yenilenme saatlerini dakikada bir günceller. Claude için **Claude Code ile giriş yap** seçeneğini kullan. Limitler iki dakikada bir okunur. Cursor ve GitHub Copilot için kullanım sayfası tarayıcıda açılır. |

Bütün kartlar 320 pt genişliktedir. Yatay kartlar 168 pt, kare kartlar 320 pt yüksekliktedir. Ders Odak yatay boyuttadır.

**Ek modlar** kart ayarlarından veya sağ tık menüsünden açılır. Timer’da [Ders Odak](Focus.md) ile çalışma ve mola sürelerini, Calendar’da [Sıradaki ve Teslimler](Campus.md) ile yaklaşan ders ve teslim tarihlerini takip edebilirsin.

Bağlantılar ekranında seçilen konum, kartın ayarları ve isteğe bağlı yenileme tercihi yerel olarak saklanır. Eski tek seferlik sorgular otomatik bağlantı izni oluşturmaz. Yeni bir kartta veri eksikse bağlanma, tekrar deneme veya kullanılabilirlik durumu görünür.

Ayrıntılar [hava ve radar](Forecast.md), [sistem ölçümleri](Meter.md) ve [tarih, dosya, fiyat ve medya](Personal.md) belgelerinde yer alır.

### Timer ve Pomodoro

- **Timer** üzerinde rakamlara tıkla. `90`, `90:00` ve `1:30:00` aynı 90 dakikayı verir. Tek sayı dakikadır. `0:30` otuz saniyedir. Klavye girişi 1 saniye ile 24 saat arasını, dolayısıyla 1–120 dakikanın tamamını kapsar. **90 dk** kısayolu da vardır.
- Geniş görünümdeki 1, 3, 5, 10 ve 25 düğmeleri boşta süre seçer. Başlatmak için ▶ düğmesine bas. Çalışan veya duraklatılan turda yazılan yeni süre sıfırlama ya da bitişten sonra geçerli olur.
- 14 macOS sesi ve **Sessiz** seçeneği vardır. Timer bir kez, 10 saniye, 30 saniye veya durdurana kadar çalabilir. Çalarken karta tıkla veya menüden **Alarmları sustur** seç.
- Kalan süre kayıtlı bitiş zamanından hesaplanır. Mac uyurken, kapalıyken veya uygulama çalışmazken ses çıkmaz. Uyanma ya da uygulamayı yeniden açma sırasında en fazla 60 saniye gecikmiş bir bitiş alarmı başlatılır. Daha eski bitişler sessiz kalır. Önceden başlatılmış alarm tekrar çalmaz. Açık uygulamada monotonik saat kullanılır. Uygulama kapalıyken değişen duvar saati geri yüklemeyi etkileyebilir.
- **Saat ve sayaç → Pomodoro** için odak, mola ve uzun mola süreleri aynı biçimde yazılır. Devam eden döngüyü önce sıfırla. Geçiş sesi seçilebilir. Uygulama, kartın üstü kapalıyken de etkin aşamanın bitişini izler. Uyku sırasında kaçan geçişler sırayla çalmaz.

## İşlevler ve veri kaynakları

İlk [katalog araştırması](https://bettermacwidgets.de/widgets) dokuz gruptaki 77 başlığı ve [Timer](https://bettermacwidgets.de/widgets/timer) tasarımını ele aldı. Bu tablo 73 aracın işlevlerini araştırmadaki gruplara göre özetler. Güncel kenar çubuğu için yukarıdaki kategori rehberini kullan.

| İşlev grubu | Araç sayısı | Orbit’teki kapsam ve sınırlar |
| --- | --- | --- |
| [3D](Data.md) | 4 | **Kum saati** süreyi iki hazneyle gösterir. **Kır evi** yerel ışığı ve isteğe bağlı hava verisini kullanır. **Bilgisayarım** pil durumunu gösterir. **Sahne** açık oynatıcıyı denetler. SceneKit modelleri stilizedir. Parçacık fiziği ve ses analizi yok. |
| Everyday | 10 | [Saat, Sade saat, Takvim](Clock.md), [Anımsatıcılar, Müzik](Work.md), [Hava durumu, Hava kalitesi, Yağış radarı](Data.md), [Haberler ve Ses aygıtları](System.md). Takvim ve Anımsatıcılar EventKit izniyle, oynatıcı Apple Events ile çalışır. Core Audio cihaz ve düzey seçimi sunar. Uygulama başına ses mikseri yoktur. |
| [System and monitoring](System.md) | 14 | **Sistem, İşlemci yükü, Pil, Pil gücü, Sıcaklık, Giriş aygıtları, Kamera ve mikrofon, Ağ etkinliği, Diskler, USB ve ekranlar, Time Machine, Uygulama süresi, GitHub, Hız testi.** Pil gücü net batarya gücüdür. Sıcaklık kartı Mac’in paylaştığı pil, işlemci ve grafik sensörlerini gösterir. Uygulama süresi takip başlatıldıktan sonrasını sayar. Fan hızı sıcaklık kartının ayrıntısındadır. |
| [Workspace](Work.md) | 9 | **Not, Günün sözü, Fotoğraflar, Uygulamalar, Kestirmeler, Akıllı ev, [Web sayfası](System.md), Git projesi, Okuma listesi.** Ev sahneleri mevcut Kestirmeler üzerinden çalışır. Git yerel durumu okur. Web görünümünde JavaScript ve gezinme kapalıdır. |
| [Clocks and timers](Clock.md) | 8 | **Kronometre, Pomodoro, Geri sayım, Kartlı saat, Kelime saati, Dünya saati, Dönem ilerlemesi, Günün akışı.** Kronometre turları CSV’ye aktarır. Kelime saati Türkçe ve İngilizce yazar. Dünya saati 12 bölgeye kadar destekler. |
| [Wellbeing](Clock.md) | 4 | **Molalar, Nefes, Su ve [Polen](Data.md).** İlk üçü kullanıcının başlattığı yerel oturumlardır. Sağlık hizmetlerinden veri almazlar. Polen tahmini konuma ve mevsime bağlıdır. |
| [Tools and data](Work.md) | 15 | **Pano, Dosya rafı, Klasör, Çöp Sepeti, Hesap makinesi, Birim çevirici, [Döviz, Hisse, Kripto](Data.md), Parola üreteci, Araç kutusu, Dosya araçları, Gelir, Terminal, Metin karşılaştır.** Pano takibi en fazla 20 benzersiz metin tutar. Çöp yalnızca sayılır. Gelir yerel CSV’den okunur. Terminal dokuz salt okunur komutla sınırlıdır. |
| [For developers](System.md) | 3 | **Yerel sunucular, Pull request’ler ve Site yanıtı.** Kullanıcının yerel TCP dinleyicileri, herkese açık GitHub PR’ları ve HTTPS HEAD sonuçları desteklenir. |
| [Ambient and visuals](Clock.md) | 6 | **Dünya haritası, Ay, Güneş, [Futbol](Data.md), Yıldızlar ve [Ayna](Work.md).** Dünya haritası şematiktir. Gök hesapları yaklaşıktır. Futbol OpenLigaDB maçlarını gösterir. Ayna, kamera izniyle yerel önizleme açar ve kayıt yapmaz. |

Orbit’in masaüstü panelleri uygulama çalışırken görünür. macOS’un kendi galerisinde ayrıca [altı Orbit widget’ı](Showcase/MacosWidgetlari.md) var. Kilit ekranı, serbest widget editörü ve Kestirmeler uygulamasından sayaç başlatma bulunmuyor. [Doğrulama notu](Validation.md) hangi davranışların test edildiğini açıklar.
