# Çalışma alanı, araçlar ve yerel veri

Katalogdan bir widget seç, masaüstüne yerleştir ve kartın üzerindeki kontrolleri kullan. Boyut, görünüm, konum ve silme işlemleri sağ tık menüsünde. Katalog önizlemeleri dosya okumaz, kamera açmaz, komut çalıştırmaz ve izin istemez.

**Kopyalama geri bildirimi.** Panoya kopyalarken başarı işareti yazım tamamlandığında görünür. Özel metinler için kullanılan pano işaretleri yazılamazsa parola kopyalanmaz.

## Seçki → Yeni

[Dosya İskelesi](Showcase/cards/dosya-iskelesi.md) Finder’dan bıraktığın en fazla 48 öğeyi geçici bir rafta bir araya getirir. Bir dosyayı önizleyebilir veya başka bir uygulamaya sürükleyebilirsin. Aşağıdaki iki işlem iskelenin menüsündedir. Klasik **Dosya rafı** kayıtlı dosyaları açmak için kullanılmaya devam eder.

- [PDF Paketi](Showcase/cards/pdf-paketi.md) ilk 16 uygun yerel görsel veya korumasız PDF’yi işler. Sınır dosya başına 24 MiB, toplamda 96 MiB ve çıktı için 120 sayfadır. Görselin ilk karesi en fazla 48 MP olabilir ve uzun kenar 2.400 piksele kadar işlenir. Yalnızca yeni bir PDF kaydedilir. Kaynak PDF’lerin görünen sayfaları aktarılır, form alanları ve ekler taşınmaz.
- [Palet](Showcase/cards/palet.md) seçtiğin görselden en fazla beş renk çıkarır. Bir renk seçip **HEX kopyala**’ya tıkla.

[Metin Merceği](Showcase/cards/metin-mercegi.md) ayrı bir karttır. Tek bir yerel görseli veya kopyalamaya izin veren bir PDF’yi bırak. Apple Vision görselleri ve taranmış sayfaları Mac’te okur. Metin katmanı olan bir PDF’de doğrudan sayfa metni kullanılır. Dosya en fazla 64 MiB, sayfa başına UTF-8 metni en fazla 512 KiB olabilir. Seçtiğin metni **⌘C** ile kopyala. PDF’de **Sayfayla kopyala** seçili metnin altına fiziksel sayfa numarasını ekler. Karttaki **Kopyala** geçerli sayfanın tüm metnini alır.

## Çalışma alanı

| Widget | Kullanım ve sınırlar |
| --- | --- |
| Not | Doğrudan yaz. 60 karaktere kadar olan ilk satır başlık olur. **+** yeni not ekler, alttaki ad sonraki notu gösterir. Üç nokta menüsünde not listesi, beş renk, dört yazı tipi, dört boyut ve onay isteyen silme var. Metinler düzen dosyasında düz metin olarak tutulur. |
| Günün sözü | Yerel hazır cümlelerin arasında tıklayarak ilerle. Günlük, saatlik veya elle değişim seç. Üç nokta menüsündeki **Sözleri düzenle** ile satır başına bir söz yazabilirsin. |
| Fotoğraflar | **Seç** ile bir görsel veya klasör seç. Klasörün ilk düzeyindeki görseller ad sırasıyla gösterilir. Elle veya 10, 30, 120 saniyelik geçiş seç. Klasör listesini yenilemek için yeniden seç. |
| Uygulamalar | **+** ile ekle veya Finder’dan sürükle, simgesine tıklayarak aç. Simgeler sayıya göre büyür. Dokuzdan fazlası sayfalara bölünür. Yeşil nokta çalışan uygulamaları gösterir ve macOS bir uygulamanın açıldığını ya da kapandığını bildirdiğinde değişir. Sağ tık ve üç nokta menüsü **Finder’da göster**, **Yeniden seç** ve **Listeden çıkar** seçeneklerini sunar. Çıkardığını altı saniye içinde **Geri al** ile yerine koyabilirsin. |
| Kestirmeler | Üç nokta menüsünden veya **Ekle** ile Kestirmeler’deki tam adı yaz. En fazla 12 ad aynı anda görünür. Bir ada tıklayınca üst satırda soru çıkar, kestirme ancak **Çalıştır**’a bastığında başlar. Aynı adda birden fazla kestirme varsa hiçbiri çalışmaz. Kart kestirmenin tamamlanıp tamamlanmadığını gösterir. Simge addan seçilir, bir aygıtın durumunu göstermez. |
| Akıllı ev | En fazla 6 sahneyi mevcut Kestirmeler üzerinden, aynı soruyla çalıştırır. Bu kestirmelerin işlemleri ve olası veri aktarımları kendi yapılandırmana bağlıdır. Home Assistant bağlantısı veya canlı cihaz durumu yok. |
| Git projesi | Güvendiğin çalışma klasörünü seç. Yerel `git status` ve `git log` dakikada bir çalışır. Branch, stage durumu, izlenmeyen öğeler, çakışmalar, upstream farkları ve dört commit okunur. Fetch yok. Alt modüller atlanır, izlenmeyen klasörler tek kayıt sayılabilir. Büyük çıktıda 256 KB sınırı bildirilir. Bir depo için aynı anda tek `git` çalışır. 12 saniyede yanıt vermeyen `git` sonlandırılır. Klasöre erişilemiyorsa kart bunu yazar ve erişim dönünce kendiliğinden sürer. |
| Okuma listesi | Artı düğmesiyle bir http/https adresi ekle veya bağlantıyı karta bırak. Üstteki büyük satır sıradaki yazıdır. **Aç** tarayıcıyı açar, **Okundu** bağlantıyı listeden çıkarır ve 6 saniye boyunca geri alınabilir. Bekleyen bir bağlantıyı açınca o yukarı çıkar. Başlık adresin son bölümünden okunur, sayfa başlığı veya önizlemesi indirilmez. |

Notlar, sözler, dosya yolları, bağlantılar ve kestirme adları uygulamanın yerel düzen dosyasında saklanır. Gizli anahtar içeren bir bağlantıyı okuma listesine ekleme. Bir yolu kaldırmak ilgili dosyayı silmez.

## Araçlar

- **Pano** yalnızca **İzlemeyi başlat** sonrasında değişen metinleri tutar. Son 20 benzersiz metin bellekte kalır. Bir satıra tıkladığında metni kopyalarsın. **…** menüsündeki **Durdur, liste kalsın** yalnızca yeni metinleri almayı bırakır, **Sürdür** ile devam edersin. **Listeyi sil** bütün metinleri siler. Mac kilitlenince, uyuyunca, kullanıcı değişince, kart gizlenince veya kaldırılınca ve Orbit kapanınca liste silinir ve izleme durur. 64 KiB üzerindeki metinleri ve bazı gizli veya geçici pano türlerini atlar. Her uygulama hassas içeriği etiketlemez.
- **Dosya rafı** dosyaları iki tahtada, sayfa başına altı tane gösterir. Simgeye tıklamak dosyayı açar, simgeyi çekmek bir kopyasını başka bir uygulamaya bırakır. Üç nokta menüsündeki **Raftan çıkar** yalnızca raftaki yeri siler ve altı saniye boyunca geri alınabilir. Raf dosyanın kopyasını oluşturmaz. **Teslim kontrolü…** ile beklenen biçimi, dosya sayısını ve dosya başına üst sınırı yazarsan başlık sonucu söyler ve sorun dosyanın altında görünür. Kontrol bu Mac’te yapılır: dosyanın adı, boyutu ve ilk baytları, ZIP ve Office dosyalarında arşivin sonundaki liste okunur. Okunamayan dosya uygun sayılmaz. Kurallar kartla birlikte düzen dosyasında, sonuçlar yalnızca bellekte tutulur. [Ayrıntılar](Showcase/DosyaRafi.md#teslimden-önce-kontrol-et).
- **Klasör** seçilen tek klasörün ilk düzeyini yaklaşık 5 saniyede bir günceller. Gizli dosyalar gösterilmez. Tıklama varsayılan uygulamayı açar, simge dışarı sürüklenir. Yeni gelen dosyalar sen karta bakıp ayrılana kadar **Yeni** diye işaretlenir. İşaretler saklanmaz. Klasöre ulaşılamazsa son liste saatiyle birlikte soluk kalır ve klasör dönünce kendiliğinden yenilenir. **Klasörü değiştir** üç nokta menüsündedir.
- **Çöp Sepeti** öğe sayısını Finder’dan yalnızca **Öğeleri say** veya **Yeniden say** düğmesine bastığında, Otomasyon izniyle sorar. Sayının yanında ne zaman sayıldığı yazar. Finder yanıt vermezse son sayı kalır. Sayı saklanmaz. Kart çöpü boşaltmaz veya boyutunu taramaz.
- **Hesap makinesi** ile bir ifade yaz veya tuşları kullan. Örneğin 200’e yüzde 10 eklemek için `200 + 10%` yaz. Sonuç 220 olur. `200 × 10%` ise 200’ün yüzde 10’unu, yani 20’yi verir. Birden fazla tutar için [Sütun topla](#sütun-topla) seçeneğini kullan.
- **Birim çevirici** uzunluk, kütle, sıcaklık, hız, alan, hacim, zaman, veri ve oranları dönüştürür. Ölçüyü kartın başlığından, birimleri sayıların yanındaki düğmelerden seç. Alttaki satır sonucu bütün basamaklarıyla yazar. Özel birim tanımlama yok.
- **Parola üreteci** yalnızca **Üret** ile sistemin rastgele sayı üretecini kullanır. Uzunluk 8 ile 32 karakter arasındadır, eksi ve artı ile değişir. Semboller **…** menüsünden açılıp kapanır. Ürettikten sonra uzunluğu veya sembolleri değiştirirsen kart hemen yeni bir parola üretir. Kopyalama, gizli ve geçici işaretli sistem panosuna yazar. **Parolayı unut** panoya daha önce yazılmış metni silmez. Uygulama parolayı düzen dosyasına yazmaz.
- **Araç kutusu** bir süre boyunca veya durdurana kadar boşta uyumayı önlemek için IOKit assertion kullanır. Ekranı açık tutmak isteğe bağlıdır. Kalıcı enerji tercihlerini değiştirmez. Sistem anahtarları veya diski çıkarma işlemi yok.
- **Dosya araçları** PNG, JPG ve HEIC dönüştürme, küçültme, tek PDF sayfasını görsele aktarma, Vision ile metin veya QR okuma ve metinden QR PNG oluşturma sunar. Toplu PDF dışa aktarımı yok. Tam çözünürlükte dönüştürme 48 megapiksel ile sınırlı. Kaynak dosya değiştirilmez. Kayıt için yeni dosya adı seç.
- **Sistem komutları** dokuz soruya yanıt verir: Tarih ve saat, Açık kalma süresi, macOS sürümü, İşlemci türü, Disk alanı, Bellek durumu, Çekirdek sayısı, Pil durumu, Takvim. Soruyu seçince salt okunur komutu bir kez çalışır. Üç nokta menüsünden 5, 15 veya 60 saniyelik tekrarı seçebilir ve komutun tam çıktısını görebilirsin. Kart görünmezken tekrar bekler. Ekran kilitlenince sonuç silinir. Serbest shell, pipe veya ek argüman desteklenmez.
- **Metin farkı** satır veya sözcük bazında ekleme ve çıkarmaları komşularıyla gösterir, satırın değişen bölümünü işaretler. Aynı kalan uzun bölümler katlanır, tıklayınca açılır. Sözcük modunda boşluk farklarını yok sayar. Metinler bellektedir. Toplam 1.600 satır veya sözcük ve 128 KiB altındaki girdiler desteklenir.

## İsteğe bağlı bağlantılar

**Anımsatıcılar** erişim istendiğinde EventKit kullanır. Sıradaki kayıt tarihi ve iki işlemiyle büyük görünür, diğerleri altında son tarihe ya da önceliğe göre sıralanır. Geciken tarihler kırmızıdır. Kilit, uyku ve oturum değişiminde liste bellekten silinir, izin değişmez. Görevi bitirme veya yarına taşıma ancak onaydan sonra Anımsatıcılar’a kaydedilir. İlgili hesabın kendi eşzamanlama kuralları geçerlidir.

**Keyif → Müzik** bağlandığında açık Apple Music veya Spotify uygulamasıyla Apple Events üzerinden haberleşir. Başlık ve sanatçı görünür. Oynat, duraklat, önceki ve sonraki düğmelerini kullanabilirsin. Bu görünüm kapak görseli indirmez. Albüm kapağı ve parça içinde ileri ya da geri gitmek için **Tümü → [Now Playing](Personal.md)** kartını kullan.

<img src="Showcase/assets/cards/ayna.png" width="264" alt="Ayna önizlemesi, kamera kapalı.">

*Mac kataloğunda kamera kapalıyken görünen örnek · [İngilizce görünüm](Showcase/assets/cards/ayna-en.png)*

**Ayna** kartını masaüstüne ekle. Görüşmeden önce kadrajını kontrol etmek için **Kamerayı aç**’a bas ve macOS kamera iznini ver. Kart görüntüyü yerel olarak gösterir. Ses almaz ve video dosyası kaydetmez. **Yuvarlak** seçeneğiyle görüntünün şeklini değiştirebilirsin.

Kamerayı durdurmak için **Kapat**’a bas. Kart tamamen gizlendiğinde, Mac uyuduğunda veya kullanıcı değiştiğinde kamera durur. Kısmen görünen bir kart açık kalabilir. Yeniden başlatmak için **Kamerayı aç**’a tekrar bas.

## AI Limitleri

Kartı **Geliştirme** kategorisinden veya ⌘F ile arayarak ekle. **Codex → ChatGPT ile giriş yap** seçeneği, bu Mac’te kurulu imzalı Codex aracını kullanır. Tarayıcıda giriş yaptığında Codex CLI, Orbit için ayrı bir oturum açar. Kod editöründeki oturumun ayrı kalır. Kart görünürken hesabın sunduğu kalan kullanım yüzdelerini ve yenilenme saatlerini dakikada bir günceller. Dairesel okla elle yenileyebilirsin.

**Claude → Claude Code ile giriş yap** seçeneği aynı düzeni imzalı Claude Code ile kurar. Oturum, haftalık ve varsa modele özel limitlerin kalan yüzdesi iki dakikada bir okunur.

Cursor ve GitHub Copilot için **Tarayıcıda aç** düğmesi sağlayıcının kullanım sayfasına gider. Bu hizmetlerin limitleri kartta gösterilmez. Codex aracı bulunamadığında da tarayıcıdan kullanım sayfasına ulaşabilirsin. [Giriş, limitler ve oturumu kapatma](Limits.md) hakkında ayrıntılı bilgi alabilirsin.

## Sütun topla

1. Her satırda bir sayı olacak şekilde değerleri kopyala. **Hesap makinesi**’nde **Sütun topla**’ya bas. Kart o andaki pano içeriğini bir kez okur.
2. Okunamayan bir değer varsa toplam bekler. Örnekte üçüncü satırdaki metni **Düzenle** ile aç, 5 yazıp **Tamam**’a bas. Dört satırın toplamı 65 olur. Aynı satırı **Hariç tut** ile çıkarırsan toplam 60 olur.
3. Satırları kontrol ettikten sonra **Onayla**’ya bas. **Vazgeç** ile işlemi iptal edebilirsin.

<img src="Showcase/assets/cards/sutun-kontrol.png" width="286" alt="Dört satırdan üçü okundu. Üçüncü satır düzenlenebilir veya hariç tutulabilir."> <img src="Showcase/assets/cards/sutun-sonuc.png" width="286" alt="Üçüncü satır 5 olarak düzeltildi. Dört satırın toplamı 65 ve Onayla düğmesi etkin.">

Kart en fazla 2.000 satır okur. Boş satırları atlar ve diğer satırların özgün numaralarını korur. Her satıra tek bir sayı yaz. Örneğin 10 + 3 ifadesini önce hesaplayıp 13 olarak gir.

## Yerel CSV’den gelir özeti

**CSV seç**’e basıp yerel dosyanı aç. Üç nokta menüsündeki **Yeniden oku** aynı dosyayı tekrar okur, **Dosyayı kapat** oturumdaki seçimi bırakır. Yeniden okuma başarısız olursa önceki sonuç ve dosya kartta kalır. Dosya yolu ve sonuçlar düzen dosyasına kaydedilmez. UTF-8 ve en fazla 32 MiB desteklenir.

**CSV gelir özeti** yerel CSV’den brüt tutar, eksi değerlerden iade tutarı ve farkı hesaplar. Satırdaki tutar ana para biriminde olmalı. Kuruş veya cent aktarımlarını önceden dönüştür. Farklı para birimleri birleştirilmez. Sütunlar paranın ne zaman geldiğini gösterir. 31 güne kadar gün, 24 aya kadar ay, daha uzun sürede yıl olarak ayrılır. Yukarı çıkan sütun brüt, aşağı inen sütun iadedir. İşlem sayıları, tarih aralığı ve atlanan satırlar için alttaki dosya satırına tıkla. Desteklenen başlık örneği aşağıda.

```csv
date,currency,amount
2026-12-03,TRY,40
2026-12-09,TRY,35
2026-12-14,TRY,25
2026-12-17,TRY,-25
```

<img src="Showcase/assets/screens/kart-gorunumu-m082.webp" width="320" alt="Net gelir 75 lira. Brüt 100 lira, iade 25 lira. Sütunlar 3 ile 17 Aralık arasını gösteriyor.">

*Örnek dosyanın özeti · [İngilizce görünüm](Showcase/assets/screens/katalog-ornek-m082-en.webp)*

**Tümü** seçiliyken üç ödemenin toplamı olan 100 TL brüt ve 25 TL iade görürsün. Net tutar 75 TL’dir. Dosyada ikinci bir para birimi varsa üstte para birimi menüsü çıkar. Gün ve ay düğmelerinde dosyanın okunduğu tarih görünür. Bu dosyayı aralığın son günlerinde açıp gün düğmesini seçersen o gün işlem bulunmaz. **Ara 2026**’yı seçersen aylık toplamı görürsün.

### Ay değiştiğinde

Aynı dosyada 1 Ocak tarihli 7 TL’lik bir işlem daha olduğunu ve dosyayı 31 Aralık’ta açtığını düşün. Gece yarısı geçtiğinde aralık toplamı 75 TL olarak kalır. **Yeniden oku**’yu seçtiğinde kart aynı dosyayı yeniden okur ve ocak ayındaki 7 TL’lik işlemi gösterir.

Birden fazla tarih sütunu varsa soldan ilk tanınan sütun kullanılır. Saat dilimi belirtilmeyen bir zaman damgası, seçilen sütun **created (utc)** ise UTC olarak, diğer durumlarda Mac’in yerel saatine göre okunur. ISO 8601 biçiminde açıkça yazılan saat farkı korunur.

`tarih;para birimi;tutar` başlığı ve ondalık virgül de kullanılabilir. Para birimi üç Latin harfi olmalı. Binlik ayırıcı kullanma. Virgüllü dosyada **1,234**, noktalı virgüllü dosyada **1.234** iki anlama gelebilir. Dosyadaki başka bir tutar bunu açıklamıyorsa satır hesaba katılmaz ve atlanan satırlarda görünür. Tarihsiz satırlar yalnızca **Tümü** görünümüne dahil edilir. En fazla 100.000 veri satırı, 256 sütun ve toplam bir milyon sütun ayracı desteklenir. Bağlı mağaza API’si, bakiye veya müşteri sayımı yok.

## Test kapsamı

`Tests/Tools/WorkTests.swift` yapay girdilerle ifade çözümleme, birim dönüşümü, metin farkı, Git durum ayrıştırma, sınırlı komut listesi, CSV özetleri ve PNG biçiminde QR üretimini denetler. Kişisel dosyalar, parola üretimi, aygıtlar, izinler ve diğer uygulamaların otomasyonu bu testlerde kullanılmaz.
