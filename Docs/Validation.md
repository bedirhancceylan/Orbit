# Orbit doğrulaması

## 1 Ocak 2027 · [Masaüstü kartları](Showcase/KartGuncellemesi.md)

**Kart görünümü.** macOS 27.3.1 üzerinde 116 kartın Türkçe ve İngilizce sürümlerini, ardından saatle değişen görünümleri aynı örnek veriler ve sabitlenmiş zamanla karşılaştırdık. Katalog ile masaüstü arasındaki 254 çiftin tamamı görsel eşikleri geçti. Bu testte canlı sağlayıcı hesapları kullanılmadı.

**İşlemci kullanımı.** On kartın her birini görünür ve gizli durumda, standart hareketle ve Hareketi Azalt açıkken ölçtük. Tablodaki değerler her koşul için ikişer saniyelik üç örneğin ortancasıdır. %100, bir işlemci çekirdeğinin tamamına karşılık gelir.

| Kart | Görünür | Gizli | Hareketi Azalt açık, görünür | Hareketi Azalt açık, gizli |
| --- | ---: | ---: | ---: | ---: |
| Nova | %1,03 | %0,04 | %0,42 | %0,01 |
| Pil | %0,01 | %0,03 | %0,01 | %0,02 |
| İşlemci | %0,13 | %0,01 | %0,12 | %0,01 |
| Ağ | %0,12 | %0,01 | %0,13 | %0,02 |
| AI limitleri, örnek veri | %0,01 | %0,01 | %0,01 | %0,01 |
| Müzik | %0,33 | %0,01 | %0,37 | %0,01 |
| Plak | %0,39 | %0,01 | %0,39 | %0,02 |
| Kaset | %5,19 | %0,02 | %0,44 | %0,02 |
| Yağış | %0,02 | %0,02 | %0,01 | %0,02 |
| Hava durumu | %0,01 | %0,03 | %0,01 | %0,02 |

Pil ve işlemci kartları gizlendikten sonraki ilk örnekte sırasıyla %10,63 ve %9,86 ölçüldü. Sonraki iki örnek %0,03 veya altında kaldı. Ölçüm tek kartı barındıran test sürecini kapsar. GPU yükü, ekranın kare hızı ve gerçek hesaplarla açık bir masaüstünün toplam tüketimi ayrıca ölçülmelidir.

Tekrar ölçmek için macOS üzerinde proje kökünde `ORBIT_QA_CARD_ENERGY=repeat python3 -IB Tools/check.py qa ink-energy` çalıştır.

**Windows.** Taşınabilir paketin 58 test programı, paket içi öz sınaması ve önizleme denetimi geçti. Türkçe görev uyarısı, uzun ay adları ve saatin hareketli önizlemesi bu denetime dahil.

## 30 Aralık 2026 · Son karşılaştırma

**Orbit 4.4.0 (15)** · 116 Mac ve 47 Windows görünümü [kart rehberinde](Showcase/KartGorunumleri.md) yer alır. Son Mac kaynaklarıyla 668 XCTest ve güncelleme yardımcısının 19 testi geçti. Her iki sürüm karşılaştırılırken aynı örnek veriler ve geçici uygulama klasörleri kullanıldı.

| Denetim | Kapsam ve sonuç |
| --- | --- |
| Katalog çizimleri | 116 görünüm × iki dil × iki yoğunluk × başlangıç ve vurgu kareleri. 928 görüntüdeki 124.723.200 piksel eşleşti. |
| Arama, favoriler, ayrıntı | İki dilde 19’ar örnek. İlk geçişin farklı anlarına rastlayan çekimler, görünüm yerleştikten sonra tekrarlandı. 114 görüntü eşleşti. |
| Ayrıntı pencereleri | 2.784 yerleşim ayrılan alana sığdı. Altı küçük önizlemede metin ve simgeler yeniden dizildi. Bu 72 örneğin dışındaki 2.712 görünüm eşleşti. Değişen saatler aynı dakika içinde karşılaştırıldı. |
| Paketleme | Uygulama simgesinin on boyutu ve ICNS dosyası önceki çıktıyla bayt düzeyinde aynı. Paket kimliği hesabı artık çalıştırılabilir dosyayı bloklar halinde okuyor. |
| Windows | 35 test programı ve taşınabilir paketin öz sınaması, önizlemesi ve ZIP denetimi geçti. Temizlik öncesi ve sonrası 1.226 kare eşleşti. Son ilerleme halkası düzeltmesinde 1.128 kareden yalnızca iki dilde üç ölçekteki altı vurgu karesi değişti. |

Denetimler sentetik verilerle yürütüldü. Katalog çiziminin eşleşmesi tüm gerçek donanım, canlı sağlayıcılar, Windows masaüstü ve erişilebilirlik uygulamalarıyla denendiği anlamına gelmez. Bir güncelleme bekliyorsa etkin veya duraklatılmış oturum korunur. [Teslim durumunu kontrol et](../Scripts/DeveloperUpdate/README.md).

## 30 Aralık 2026 · Kartlar ve masaüstü

**macOS** · Katalogda 116 farklı seçim var. Her ayrıntı iki dil, iki genişlik, iki sistem teması ve üç kaplamada ayrılan alana sığdı. Bu, 2.784 yerleşim kontrolüdür. Arama, favoriye alma ve ayrıntı açma için her dilde ayrıca 19 kart seçildi. [Görünümleri ve hareket örneklerini incele](Showcase/KartGorunumleri.md).

- Birleşik çalışma sürümü 663 XCTest ve 32 sentetik tasarım örneğinden geçti. Test verileri geçici dizinlerde tutuldu.
- Hesap akışları için 40, paylaşım durumları için 20, limitler için 18, dosya araçları için 20 sentetik pencere üretildi. Gerçek hesap, kişisel dosya, takvim veya canlı kota sorgusu bu denetimin parçası değildi.
- İnci ve Gece üzerindeki sahne başlıkları, geniş ve dar zamanlayıcılar, duraklatmada ders adı ve döviz önizlemesi ayrıca incelendi. Sesli etiketler programatik olarak kontrol edildi. Gerçek VoiceOver oturumu ve farklı donanımlar ayrıca denenmeli.

**Windows** · 41 kart türü ile 6 ek Ink görünümü için Java 17 hedefli taşınabilir paket üretildi. 35 test programı, paket içinden öz sınama ve önizleme ile ZIP bütünlük kontrolü geçti. Swing çizimleri macOS üzerinde alındı. Windows masaüstünde yerleştirme, ölçeklendirme, gerçek sistem izinleri ve bağımsız EXE bu sonuçlara dahil değil.

Tekrar için `Scripts/QA/ShellReview.sh` betiğine boş bir çıktı klasörü ve `--r17 --art` ver. İngilizce karşılıkları için `--english`, 2× için `--retina`, hareketin vurgulu karesi için `--peak` ekle. Örnek verilerle çalışır. Her koşu için ayrı klasör kullan.

## 29 Aralık 2026 · Orbit 4.4.0 · Derleme 15

[4.4.0 doğrulama raporu](Reports/Orbit-4.4.0.md) geçici Mac paketinin, 308 XCTest’in, kart hareketinin ve Windows için 13 Java test programının sonuçlarını içerir. Aşağıdaki 4.3.3 ve daha eski sürümlerin sayıları yalnızca o tarihteki kapsamı gösterir.

## 29 Aralık 2026 · Orbit 4.3.3 · Ink 01 (önceki sürüm)

Orbit 4.3.3 için karşılama, Seçki ve Çalışma düzeni ayrı test profillerinde üretildi. Katalog örnekleri ile masaüstündeki kullanıcı verileri birbirinden ayrıldı. Windows önizlemesi taşınabilir paketin JAR dosyasından alındı.

| Denetim | Sonuç |
| --- | --- |
| Swift ve AppKit | 272 XCTest geçti. İlk açılış, hesap ve yedek denetimleri, yetersiz alan, tur ve mola geçişleri, iki kez yeniden açma, salt okunur düzen ve ayrı favoriler sınandı. |
| `bash Scripts/qa.sh ink` | 12 Ink görünümü çizildi. Dörtlü ekleme aynı kartları çoğaltmadı. Tek kart ekleme kilitli kartı oynatmadı. Karşılama açıldıktan sonra gelen yedek yerel başlangıcı engelledi. |
| Yerleşim ve görüntü | 27 ana kart üçer görünümde tıklama ve sürükleme testinden geçti. Paket içinden alınan 40 görüntünün bölge ölçümleri uyarı vermedi. Bu kontrol metin doğruluğunu ölçmez. |
| Windows | ZIP içindeki JAR ile dokuz Java test grubu, `--self-test` ve `--preview` geçti. Altı Ink görünümü, özgün 39 kart, bağımsız favoriler ve iki kez açma macOS üzerinde headless modda sınandı. |
| Sunucu | Depodaki sunucu kodu ile `node --test Server/service.test.mjs` komutunda 13 Node.js testi geçti. |
| Dağıtım | Universal uygulama ve DMG içindeki kopya eşleşti. Yerel ad hoc imzalar doğrulandı. |
| Geliştirici güncellemesi | `/usr/bin/python3 -IB Scripts/DeveloperUpdate/test_update.py` ile 18 test geçti. Kuyruk önceliği, özdeş kaynaklar, oturum koruması, imzalar, kesinti ve geri alma sınandı. |

### Yerel teslim ve kurulu kopya

[Developer Setup 1.2](../Scripts/DeveloperUpdate/README.md) yalnızca geliştiricinin açıkça kaydettiği çalışma ağacından teslim alır. Yardımcı Apple Silicon için, içindeki Orbit uygulaması Apple Silicon ve Intel için hazırlandı. Standart DMG bu görevi yüklemez.

Geçici test profilinde aynı derleme numarasıyla değişen paket bir kez uygulandı. Tekrar teslim ve staging işlemi yeni kurulum başlatmadı. Hatalı dağıtım reddedildi. Testler Git geçmişini yerel bir depoda karşılaştırdı ve servis çağrılarını taklit etti. Canlı kurulum ayrı yapıldı. Kurulu geliştirme kopyasının imzası, canlı devir desteği ve uygulama içeriği `local.py status` ile doğrulandı.

### Sayaçların çizim hızı

`bash Scripts/qa.sh ink-energy` görünür bir 320 × 168 pt AppKit panelindeki gerçek Canvas çizimlerini sayar. Her durum için 0,35 saniye bekler, ardından iki saniye ölçer. CPU değeri test sürecinin kullanıcı ve sistem zamanını kapsar. %100 bir mantıksal çekirdeğe karşılık gelir.

| Durum | Çizim hızı · 1. ölçüm | CPU · 1. ölçüm | Çizim hızı · tekrar | CPU · tekrar |
| --- | ---: | ---: | ---: | ---: |
| Ders Odak çiçeği | 14 fps | %2,72 | 14 fps | %5,23 |
| Gizlendikten sonra yeniden görünür | 14,5 fps | %2,68 | 14,5 fps | %4,30 |
| Timer ibresi | 14,5 fps | %2,05 | 14 fps | %3,84 |
| Hazır | 0 fps | %0,20 | 0 fps | %0,23 |
| Gizli | 0 fps | %0,08 | 0 fps | %1,84 |
| Duraklatılmış | 0 fps | %0,03 | 0 fps | %0,04 |
| Reduce Motion | 1 fps | %0,32 | 1 fps | %0,30 |

İlk denemede sürekli çalışan SwiftUI animasyon zaman çizelgesiyle çiçek %112,62 CPU kullandı. [InkFrames](../Sources/Desk/Ink/InkFace.swift) kareler arasında uyur ve görünürlük kaybolunca çizimi durdurur. Süre gerçek bitiş zamanından hesaplanır. [Ölçüm](../Scripts/QA/InkEnergy.swift) çizilen karelerde kalan sürenin azaldığını, gizli turda sürenin ilerlediğini ve duraklatıldığında sabit kaldığını denetler. Reduce Motion testinde bileşene azaltılmış hareket seçeneği verildi. Saniye değeri değişti, animasyon fazı sabit kaldı.

Ölçümler tek Mac’te kısa örneklerdir. Gerçek Windows ve Explorer etkileşimi, canlı hesaplar, takvim izinleri ve sistemin Reduce Motion ayarını değiştirme bu turda denenmedi.

## 29 Aralık 2026 · Masaüstü yerleşimi

[Yerleşim](Placement.md) testlerinde otomatik kaydırma hem yeni hem de eski düzenlerde varsayılan olarak kapalı kaldı. İki platformun her birinde 10 kartla 100 klasör hareketi ve 50 yeni dosya simüle edildi. **Hiçbir kartın konumu değişmedi.** Kart kimlikleri, içerikleri ve çalışan sayaç korundu. macOS’ta simge güncellemeleri ek kayıt başlatmadı ve `layout.json` bayt düzeyinde aynı kaldı.

### Kök neden ve aynı test verisiyle karşılaştırma

| Platform | Önce · `39817e4` | Düzeltmeden sonra |
| --- | --- | --- |
| [macOS](../Tests/Desktop/FinderStabilityTests.swift) | Tek Finder yanıtı `obstaclesChanged()` üzerinden `reflowDesktop()` ve `DeskPanel.arrange()` çağrılarını tetikledi. Kilitli kart 28 pt sola kaydı. `tile.origin` ve `tile.spot` değişince `scheduleSave()` yeni konumu karta ve profile yazdı. | Aynı 12 pt örtüşmede kayma 0 pt. Pencere, kart, profil ve disk kaydı aynı kaldı. [Finder gözlemleri](../Tests/Desktop/FinderIconsTests.swift) yerleştirme önizlemesini hemen güncelliyor. Otomatik kaydırma açıkken hareket için eksiksiz ve kararlı konumlar gerekiyor. |
| [Windows](../Windows/tests/orbit/PlacementTest.java) | `receivedIcons()` simge listesi değişince `reflow()` çağırdı. `show()` kartın kayıtlı `point` değerini değiştirdi ve `owner.changed()` kaydı tetikledi. Kart (345, 320) konumundan (345, 396) konumuna kaydı. | Varsayılan ayarda kart (345, 320) konumunda kaldı. Otomatik kaydırma açıkken yalnızca çakışan, kilidi açık kart geçici olarak (345, 396) konumuna geçti. Kayıt değişmedi ve engel kalkınca kart geri döndü. |

### Çalıştırılan kontroller

| Komut | Sonuç |
| --- | --- |
| `swift test` | 252 XCTest geçti. Eksik, boş, geç ve farklı sıradaki Finder yanıtları, izin kaybı, gizleme, uyku ve uyanma olayları, profil değişimi, kilitli yığın, Undo ve yeni bir Desktop örneğinde diskten geri yükleme sınandı. |
| `bash Scripts/placement.sh --layout-only` | AppKit pencerelerinde kartlar arasında 6 pt, simgelerle 16 pt mesafe, önizleme ve bırakma, grup taşıma, Esc, elle çakışma çözümü ve geri alma geçti. |
| `bash Scripts/qa.sh controls` | Otomatik kaymış bir kartı elle yeniden taşıma, yeni konumu kaydetme ve üç ölçekte sürgü etkileşimleri geçti. |
| `bash Windows/portable.sh` | Java 17 hedefli 8 test programı macOS’ta geçti. Taşınabilir ZIP’ten çıkarılan JAR için `--self-test` ve `--preview` başarılı oldu. |
| `bash Scripts/build.sh` ve `bash Scripts/verify.sh` | Universal macOS paketi oluşturuldu. arm64 ve x86_64 kesitleri, imza, SHA-256 özetleri ve paket içeriği doğrulandı. DMG’deki uygulama derlenen Orbit.app ile eşleşti. |

Finder ve Explorer için sentetik simge alanları kullanıldı. Gerçek masaüstü dosyaları taşınmadı. Uyku ve ekran değişiklikleri testlerde simüle edildi. Fiziksel monitör söküp takma, farklı DPI değerleriyle gerçek çoklu ekran kullanımı, Finder Yığınları, canlı izin değişiklikleri ve Windows üzerinde Explorer etkileşimi bu turda doğrulanmadı.

## 28 Aralık 2026 · Önceki doğrulama sonuçları

Aşağıdaki test sayıları ve otomatik kayma örnekleri düzeltme öncesindeki sürüme aittir.

28 Aralık 2026 · macOS 27.3.1 · Apple Silicon · Swift 6.4.4 · Node.js 24.18.0. Uygulama adı tüm dağıtımlarda Orbit. Dahili sürüm 4.3.3, derleme 14. Mac derlemesinin SHA-256 özetleri `dist/SHA256SUMS` dosyasına yazılır. Bu sayfadaki hesap, ders ve görsel örnekler test verisidir.

### Kontrol kapsamı

| Denetim | Sonuç ve sınır |
| --- | --- |
| Swift | 238 XCTest geçti. Süreler, uyku ve yeniden açma hesapları, kayıtlar, bozuk veri, çakışma, konu geçmişi ve widget mantığı dahil. |
| [Katalog](Catalog.md) | 12 kategori, 27 ana kart ve 73 araç görünümü. 100 tasarımın benzersiz kimliği, araçların doğru türe açılması, Türkçe ve İngilizce arama, aynı işleve sahip iki tasarımın ayrı favorileri ve eski kayıtlar sınandı. |
| Sunucu | 13 Node.js testi geçti. İzinler, davet, sıfırlama, scrypt saklama, oturum iptali, arkadaş onayı, bekleme ve durum yenileme dahil. |
| Swift istemci ve sunucu | Aynı Mac’te iki sentetik hesap. Yerel bağlantıda kayıt, hata, istek, kabul, çalışma, mola, çevrimdışı, oturum iptali ve arkadaş çıkarma. E-posta ve Google dış servisi taklit edildi. |
| Yerleştirme | 27 ana kart × 3 görünüm. Her birinde 77 iç ve 4 dış nokta ile 5 sürükleme başlangıcı. Alttaki test penceresine geçen tıklama 0. Çalışıyorum ve Saat ve sayaç → Pomodoro için katalogdan sürükleyip bırakma, yeniden taşıma, Esc, sağ tık, kilit, son konum ve profil geri yükleme kontrol edildi. Çalışıyorum ve Timer etkileşimleri canlı kontrollerle, diğer kartların içeriği izole verilerle sınandı. |
| [Masaüstü yerleşimi](Placement.md) | 1.280 konum isteği tek kart ve grup için tüm mümkün pikseller taranarak karşılaştırıldı. Finder kapalıyken 252 × 118 pil kartı x=48 konumundan x=142 konumuna kaydı. Gerçek AppKit penceresinde sürükleme, bırakma ve kayıt kontrol edildi. Boş veya kısmi Finder yanıtı, temsili simge alanı, imleç dışına kayan önizleme, ekran kenarı, sonradan gelen simge, diğer widget’lar, yetersiz alan ve yeniden yükleme sınandı. |
| Seçim | Düzenleme modunun gerçek AppKit yüzeyinde yerel olaylarla ters yönde seçim kutusu, ⌘ ile ekleme, kilit, iki kartın beraber kayması, aralarındaki serbest alan, Esc, kalıcılık ve tek geri alma geçti. Gerçek Finder üzerinde bir kişisel dosya taşınmadı. |
| Etkileşim | 3B sahne, bilgisayar, manzara ve kum saati pencerelerinde %75, %100 ve %125 ölçekte sürgü, seçili ve kilitli kart, ⌥ ile taşıma ve not alanı sınandı. Yapay klasör konumu ekranın ortasına taşındığında gerçek Bilgisayarım penceresi 16 puan açıklık bıraktı. |
| Kota yenilemesi | İki görünür Codex kartı için sentetik servisle tek istek 60,001 saniyede başladı. Son kart kaldırılınca yenileme durdu. Canlı hesap ve kota sorgusu yapılmadı. |
| Arayüz | Üç görünümde panel, ölçü ve menü. Küçültme, Hub, kapatma ve arka planda çalışan Timer. Odak alanı, konu kaydı, 50/10 ve 90/15, geçmiş gün seçimi ve kayıt düzenleme. |
| Medya | 8 test. Kapak biçimi, izin ve adres kısıtları, eski kapağı temizleme, parça kimliği, çift komut önleme, konuma atlama ve hata bildirimi. Apple Music’in yerel sözlüğüyle olay kodları karşılaştırıldı. Gerçek müzik çalınmadı. |
| Yerel okumalar | Önceki derlemede CPU, bellek, GPU, ağ arayüzü sayaçları, pil, başlangıç diski, ekran, bağlı birim ve varsayılan ses çıkışı bu Mac’te salt okunur kontrol edildi. |
| AI Limitleri | Kurulu imzalı Codex aracı geçici hesap dizininde, ağ kapalıyken başlatıldı. Oturum açılmadığı doğrulandı. Ayrı bir yerel kontrolde, HOME ile CODEX_HOME aynı test dizini olduğunda macOS varsayılan anahtar zincirini bulamadı (−25307). HOME, Mac kullanıcısının ana klasörü olduğunda sorgu başarılı oldu. Anahtar zinciri kayıtları okunmadı veya değiştirilmedi. Ayrı çalışma dizini ve persist_failed hata durumu test edildi. Yüzde, yenileme ve hata akışlarında sentetik yanıtlar kullanıldı. |
| İlk açılış | Paketin ayrı kimlikle imzalanmış kopyası normal çıkışta giriş tamamlanmadan hesap veya düzen yazmadı. 24 kartlı eski test düzeninin kimlikleri iki açılışta da korundu. Özgün dosya yedeği bayt düzeyinde eşleşti. |
| Paket içeriği | [Dağıtım kontrolü](../Scripts/QA/DistributionPrivacy.swift) imzalı Mac paketinde yalnızca çalıştırılabilir dosya, simge, kullanıcı kılavuzu, Info.plist ve imza kaydı bulunduğunu denetler. Dosyalarda kullanıcı klasörü veya derleme dizini yolu saptanırsa doğrulama durur. |
| Paket | arm64 ve x86_64 kesitleri, macOS 15 alt sınırı, ad hoc imza, sıkıştırılmış imaj, Finder yerleşimi, arka plan ve Applications bağlantısı doğrulandı. İmajdaki kopya ile dist/Orbit.app eşleşti. |
| Güncelleme | Önceki sürümde izole bir kurulum kopyasında atomik değişimden hemen sonra hata oluşturuldu. Eski uygulamanın bütün dosyaları geri geldi. Başarılı ikinci denemede ve aynı paketin tekrarında da içerik karşılaştırıldı. Bu sürümde kurulu Orbit normal çıkışla kapandı ve derleme 10’dan 11’e yerinde güncellendi. Yeniden açılan /Applications/Orbit.app ile dist/Orbit.app eşleşti. İmza geçerli ve sonraki kontrol güncelleme gerektirmiyor. |

[Güncel kart örnekleri](Showcase/KartGorunumleri.md) · [Geometri ölçümü](Reports/Geometry.txt) · [Performans](Performance.md)

[Paketin görüntü kontrolünde](../Scripts/QA/Capture.sh) 12 kategori dahil 40/40 görüntü güncel paketten alındı. Timer ve 23 bölgeli üç yüzeyin geometrisi ve kontrastı için ölçümler eşik uyarısı vermedi. Büyük Timer cam konturu 296 × 138 piksel, hedef 296 × 139 pikseldi. Ölçüm eşikleri görselin her pikselinin aynı olduğu anlamına gelmez. Katalogdaki 73 ek seçeneğin her biri için gerçek hizmetlerle ayrı bir uçtan uca test yapılmadı.

### Tekrarlama

```sh
Scripts/build.sh
ORBIT_TEST_CODEX="$(command -v codex)" Scripts/check.sh
bash Scripts/qa.sh quota-clock
Scripts/smoke.sh --local-readings
Scripts/bench.sh
```

İmzalı Codex CLI kurulu değilse ortam değişkeni olmadan çalıştır. O durumda yalnızca bu isteğe bağlı kontrol atlanır. [Tam kontrol betiği](../Scripts/check.sh) görüntü alan testleri sıraya koyar. Ekran kilitliyken veya başka bir pencere test bölgesini kapatırken yerleştirme sonucuna güvenilmez. Yeni görüntü alınamadığında önceki testin görüntüsü geçerli sayılmaz. Bazı XCTest tekrarlarında sistemin `contactsd` XPC servisinden 4097 uyarısı geldi. Testler kişi bilgisi kullanmıyor. Kişiler erişimi istenmedi.

Önceki bir denemede eşzamanlı iki pencere testi çakıştı. Bir diğerinde test, asenkron Codex hata durumunu beklemeden kontrol etti. Bunlar için sıralı çalışma ve yanıt bekleme eklendi. Geçici sunucu veritabanı proje içindeyken bir davet testi dosyayı açamadı. Test dizini işletim sisteminin özel geçici alanına taşındı ve ilgili 12 test art arda beş kez geçti. Dosya izinleri, sembolik bağlantılar ve birden çok dosya bağlantısı için ek test yapıldı. Asıl veritabanı denetimleri korunuyor.

### Windows

Java 17 hedefiyle derlenen Windows istemcisinde yedi test programı macOS üzerinde çalıştırıldı. Ayrıca gerçek Swing pencerelerinde katalog, iki sayaç, sürükleme iptali, çakışma ve konum kayıtları kontrol edildi. [İki ayrı Windows profilinde](../Windows/tests/orbit/BoardTest.java) ilk profilin çalışma konusu, kartları ve favorileri ikincide görülmedi. Taşınabilir arşivden çıkarılan JAR da sınandı. Katalog görüntüsü Java tarafından üretildi. Windows çalışma ortamı içeren ZIP için Windows üzerinde `Windows/build.ps1` ile derleme gerekir. Explorer, WinRT, Windows bildirim alanı ve gerçek Windows kullanıcı oturumu bu Mac’te doğrulanmadı.

### Doğrulanmayan ortamlar

Fiziksel Intel Mac, gerçek uyku ve yeniden başlatma, farklı bir macOS hesabındaki izinler, başka bir ağdaki arkadaş cihazı, canlı OAuth, gerçek Apple Music ve Spotify parçaları, sağlayıcı kota ve hava yanıtları bu turda sınanmadı. Arkadaş hesabı ve paylaşım için özel HTTPS sunucusu gerekir. Yerel hesap sunucudan bağımsızdır. Apple notarization ve Developer ID yoktur. Kurulu uygulama yeniden imzalandığında macOS bazı izinleri yeniden isteyebilir.

## 29 Aralık 2026 · Kart köşeleri

Kartın dışını görmek için `bash Scripts/qa.sh ink-corners .build/Review/Corners` çalıştır. Araç yalnızca kendi test penceresini ve onun arka planını alır. Ders Odak için tüm yüzeyleri, diğer Seçki kartları için camı üç ölçekte denetler. Seçim açıkken ve kapalıyken sürekli köşe çizgisinin dışındaki pikselleri karşılaştırır. Ekranın desteklemediği yoğunluklar için pencere yerine ekran dışı çizim kullanır.
