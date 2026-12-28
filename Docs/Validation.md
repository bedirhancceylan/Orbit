# Orbit doğrulaması

28 Aralık 2026 · macOS 27.3.1 · Apple Silicon · Swift 6.4.4 · Node.js 24.18.0. Uygulama adı tüm dağıtımlarda Orbit. Dahili sürüm 4.3.3, derleme 14. Mac derlemesinin SHA-256 özetleri `dist/SHA256SUMS` dosyasına yazılır. Bu sayfadaki hesap, ders ve görsel örnekler test verisidir.

## Kontrol kapsamı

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

[Konum seç](Previews/Placement.png) · [Timer örneği](Previews/Window-Timer-A.png) · [İki boyut](Previews/Window-Timer-Pair.png) · [Odak geçmişi](Previews/FocusHistory.png) · [Katalog](Previews/Window-Gallery.png) · [Geometri ölçümü](Reports/Geometry.txt) · [Performans](Performance.md)

[Paketin görüntü kontrolünde](../Scripts/QA/Capture.sh) 12 kategori dahil 40/40 görüntü güncel paketten alındı. Timer ve 23 bölgeli üç yüzeyin geometrisi ve kontrastı için ölçümler eşik uyarısı vermedi. Büyük Timer cam konturu 296 × 138 piksel, hedef 296 × 139 pikseldi. Ölçüm eşikleri görselin her pikselinin aynı olduğu anlamına gelmez. Katalogdaki 73 ek seçeneğin her biri için gerçek hizmetlerle ayrı bir uçtan uca test yapılmadı.

## Tekrarlama

```sh
Scripts/build.sh
ORBIT_TEST_CODEX="$(command -v codex)" Scripts/check.sh
bash Scripts/qa.sh quota-clock
Scripts/smoke.sh --local-readings
Scripts/bench.sh
```

İmzalı Codex CLI kurulu değilse ortam değişkeni olmadan çalıştır. O durumda yalnızca bu isteğe bağlı kontrol atlanır. [Tam kontrol betiği](../Scripts/check.sh) görüntü alan testleri sıraya koyar. Ekran kilitliyken veya başka bir pencere test bölgesini kapatırken yerleştirme sonucuna güvenilmez. Yeni görüntü alınamadığında önceki testin görüntüsü geçerli sayılmaz. Bazı XCTest tekrarlarında sistemin `contactsd` XPC servisinden 4097 uyarısı geldi. Testler kişi bilgisi kullanmıyor. Kişiler erişimi istenmedi.

Önceki bir denemede eşzamanlı iki pencere testi çakıştı. Bir diğerinde test, asenkron Codex hata durumunu beklemeden kontrol etti. Bunlar için sıralı çalışma ve yanıt bekleme eklendi. Geçici sunucu veritabanı proje içindeyken bir davet testi dosyayı açamadı. Test dizini işletim sisteminin özel geçici alanına taşındı ve ilgili 12 test art arda beş kez geçti. Dosya izinleri, sembolik bağlantılar ve birden çok dosya bağlantısı için ek test yapıldı. Asıl veritabanı denetimleri korunuyor.

## Windows

Java 17 hedefiyle derlenen Windows istemcisinde yedi test programı macOS üzerinde çalıştırıldı. Ayrıca gerçek Swing pencerelerinde katalog, iki sayaç, sürükleme iptali, çakışma ve konum kayıtları kontrol edildi. [İki ayrı Windows profilinde](../Windows/tests/orbit/BoardTest.java) ilk profilin çalışma konusu, kartları ve favorileri ikincide görülmedi. Taşınabilir arşivden çıkarılan JAR da sınandı. Katalog görüntüsü Java tarafından üretildi. Windows çalışma ortamı içeren ZIP için Windows üzerinde `Windows/build.ps1` ile derleme gerekir. Explorer, WinRT, Windows bildirim alanı ve gerçek Windows kullanıcı oturumu bu Mac’te doğrulanmadı.

## Doğrulanmayan ortamlar

Fiziksel Intel Mac, gerçek uyku ve yeniden başlatma, farklı bir macOS hesabındaki izinler, başka bir ağdaki arkadaş cihazı, canlı OAuth, gerçek Apple Music ve Spotify parçaları, sağlayıcı kota ve hava yanıtları bu turda sınanmadı. Arkadaş hesabı ve paylaşım için özel HTTPS sunucusu gerekir. Yerel hesap sunucudan bağımsızdır. Apple notarization ve Developer ID yoktur. Kurulu uygulama yeniden imzalandığında macOS bazı izinleri yeniden isteyebilir.
