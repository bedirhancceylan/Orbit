# Orbit · Bu Mac’in verileri

**System**, **CPU History**, **Batteries**, **Network Activity**, **Storage**, **CPU & Memory** ve **Devices** masaüstüne eklendiğinde bu Mac’in değerlerini okur. Önceki sürümden kalan kartlarda eski örnek seçimi geçersizdir. Kartları yeniden eklemene veya ayarlarda bir anahtar aramana gerek yok. Katalogdaki küçük resimler ve görsel karşılaştırma sahneleri sabit veriler kullanır.

Sağ tıklayıp **İçerik ayarları** ile kaynağı ve yenileme aralığını görebilirsin. Bu kartlar internete istek göndermez. Yerel disk adları, bağlı aygıtlar, işlem listesi ve ölçümler düzen dosyasına kaydedilmez. Kartı kaldırmadan okumaları durdurmak için kartı gizleyebilirsin. Aynı kart Hızlı erişim’de veya ayarlarda hâlâ görünüyorsa ortak ölçüm sürer.

## Kartlar

| ID | Kart | Sıklık | Kullanım ve sınırlar |
| --- | --- | --- | --- |
| 07 | System | 2 sn | CPU, GPU, yaklaşık RAM kullanımı ve başlangıç diskinin kullanılan yüzdesi. GPU değerini donanım macOS’a bildirirse görebilirsin. Çizgi eksik veriyi belirtir. |
| 09 | CPU History | 1 sn | Mach işlemci sayaçlarından ortalama yük ve en fazla 60 ölçüm. Her görünür oturum kendi geçmişini oluşturur. |
| 14 | Batteries | 30 sn | Dahili pil ve macOS’a pil yüzdesi bildiren HID aygıtları. Yalnızca Mac pili varsa güç durumu ve sağlanan ek bilgiler de görünür. Üçten fazla aygıtta karta tıklayarak ilerle. Bazı Bluetooth kulaklıklar pil bilgisini bu arayüzden paylaşmaz. |
| 15 | Network Activity | 1 sn | [Ağ etkinliği](System.md#ağ-etkinliği) iki yönün hızını aynı ölçekte gösterir. Karta tıklayarak son 30 saniyedeki en yüksek hızı ve ölçülen sürenin ortalamasını incele. Uyku ve bağlantı kesintileri ortalamaya katılmaz. |
| 18 | Storage | 10 sn | Bağlı yerel birimlerde metin ve çubuklar boş alanı gösterir. Bir diske tıkla, kapasitesini incele ve istersen **Finder’da aç**’ı seç. |
| 19 | CPU & Memory | 3 sn | Çekirdek yükü, yaklaşık bellek kullanımı ve en yoğun üç işlem. İşlemleri listenin üstündeki **CPU** veya **RAM** düğmesiyle sırala. Bir satıra tıkladığında o ölçüm listenin yerinde açılır. Bir işlemin yükü %100’ü aşabilir. **Yoğun işlemler** başlığı Etkinlik Monitörü’nü açar. |
| 22 | Devices | 10 sn veya elle | Güç kaynağı, ekranlar, USB aygıtları, bağlı yerel birimler ve başlangıç diski. Dört satırdan fazla kayıtta alttaki sayfa noktalarıyla ilerle. Sağ üstteki ok taramayı tekrarlar. |
| 23 | Caffeine | Elle | Süreye tıklayıp 1–720 dakika seç. Alttaki **Başlat** düğmesine basıp onayla. Mac bu süre boyunca boşta uyumaz. Ekran yine uyuyabilir. Durdurma, son görünümün kaldırılması ve çıkış güç isteğini sonlandırır. macOS’a da süre sınırı verilir. Yeniden açılışta oturum otomatik başlamaz. |

Devices ekranındaki USB hızı bağlantı sınıfıdır. Bir disk imajı da macOS’ta bağlı birim olarak görünebilir. Tek aygıt hem USB bağlantısı hem de bağlı disk olarak listelenebilir. Boş fiziksel port sayısı bu ölçümlerden güvenilir biçimde hesaplanamaz. Güç adaptörünün watt değeri kapasiteyi belirtir.

## Veri akışı ve maliyet

Aynı kartın masaüstü, Hub ve ayrıntı görünümleri tek bir ölçüm döngüsünü paylaşır. Son görünüm kapandığında veya tamamen örtüldüğünde döngü iptal edilir. CPU ve ağ hızları iki ölçüm gerektirdiğinden ikinci okuma yaklaşık 450 ms sonra yapılır. Sonraki ölçümler tabloda belirtilen aralıklarla arka planda çalışır. Bu süreler macOS yüküne göre uzayabilir.

- CPU okuması çekirdek sayısıyla, ağ okuması arayüz sayısıyla doğrusal büyür. Grafik başına en çok 60 nokta tutulur.
- En yoğun üç işlem tek geçişte seçilir. Seçim n işlem için O(n) sürede yapılır ve en fazla dört aday saklar. İşlem listesinin kendisi O(n) bellek kullanır.
- Bellek toplamı ve dağılımı aynı Mach ölçümünden hesaplanır. Caffeine için ayrı bir süre sınırı kullanılır.
- Bağlı aygıtlar ve diskler macOS’un sunduğu bilgilerle sınırlıdır. Eksik okumalar örnek değerlerle tamamlanmaz.

## Depolama ve disk kullanımı

<img src="Showcase/assets/cards/depolama.png" width="252" alt="Yerel diskte 309 GB, Arşiv’de 1,34 TB boş yer var."> <img src="Showcase/assets/cards/sistem-ozeti.png" width="252" alt="Sistem özeti, başlangıç diskinin yüzde 69’unun kullanıldığını gösteriyor.">

*macOS · Örnek ölçümler*

Yeni bir dosya için ne kadar yer kaldığını **Depolama** veya **Diskler** kartından kontrol et. **Boş alan** çubuğu, diskte yer açtıkça uzar. Örnekte yerel diskin yaklaşık %31’i boş.

**Sistem özeti**’ndeki **Disk kullanımı**, başlangıç diskinin dolu kısmını gösterir. Aynı örnekte bu değer %69’dur.

## Testler

[MeterLocalTests](../Tests/System/MeterLocalTests.swift) eski mod ayarını, eksik ve sıfır ölçümlerin ayrımını, USB hızlarını, disk kapasitesini, süreç sıralamasını, elle yenileme sırasında ortak oturumu ve Caffeine’in kendiliğinden başlamamasını denetler. [MeterTests](../Tests/System/MeterTests.swift) ile [OrbitSharingTests](../Tests/Desktop/OrbitSharingTests.swift) sabit görsel verileri ve sınırlı geçmişi ayrıca kontrol eder. Test girdileri sentetiktir. Donanım uyumluluğu, Finder’da açma ve gerçek uyku engelleme ayrıca fiziksel doğrulama gerektirir.
