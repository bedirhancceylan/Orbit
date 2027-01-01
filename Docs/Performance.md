# Orbit performans ölçümü

28 Aralık 2026 · Orbit 4.1.0 · Apple Silicon · macOS 27.3.1. Bu sayılar ölçüm yapılan Mac ve oluşturulan test verisi içindir. Gerçek servisler, canlı müzik ve kullanıcının düzeni ölçüme dahil edilmedi.

## Yerleşim ve sürükleme

Orbit 4.3.0 için [yerleşim hesabı](../Sources/Desk/Desktop/FreePlacement.swift) ayrıca ölçüldü. 2× ölçekte 3.840 × 2.160 puanlık alanda 500 sentetik engel kullanıldı. 252 × 118 puanlık tek kartta hazırlık 0,86 ms ve konum başına 0,62 µs, dört kartlık grupta hazırlık 2,63 ms ve konum başına 1,00 µs sürdü. Bunlar optimize edilmiş derlemede 100.000 sorguluk dokuz tekrarın ortancaları. Ölçüm Finder veya pencere çizim süresini içermez.

Bir ekran için her engel ve kart çifti geçersiz konum aralığı oluşturur. Bu aralıkların sayısı n olduğunda hazırlık en kötü durumda O(n²), imleç hareketi O(n log n) sürer. Ekran piksel sayısı kadar aday taranmaz. Geometri ekrana göre önbelleğe alınır. Fare hareketleri ekran yenilemesine göre birleştirilir, bırakma konumu ayrıca doğrulanır.

## Önceki sürümdeki darboğazlar

[İş yükü testi](../Tests/Desktop/PerformanceTests.swift) 96 kart oluşturur. Her kartın üç görev kaydı vardır. Bir alanı değiştirerek 14 kez diske yazar, ardından 80 ders sorgusu yapar. Her sorgu ve son kayıt doğrulanır. Aynı Debug testinin üç bağımsız çalıştırmasının ortanca toplam süreleri aşağıdadır. [Üç tekrarın ham ölçümleri](Reports/Workload.tsv)

| İşlem | Önce | Sonra | Süre azalması |
| --- | ---: | ---: | ---: |
| 80 arama | 94,71 ms | 7,60 ms | %92,0 |
| 14 kayıt | 100,19 ms | 51,86 ms | %48,2 |

- [Katalog araması](../Sources/Desk/UI/OrbitHub.swift) yalnızca ilgili kart türünde konu arıyor. [Kart](../Sources/Desk/Desktop/Tile.swift) görevlerin arama metnini saklıyor. Kaynak metin değişince yeniden çözümlüyor. Sabit uzunlukta başlıklar ve arama terimleriyle en kötü durumda kart sayısıyla doğrusal tarama sürüyor. Kazanç, aynı JSON’un tekrar tekrar işlenmemesinden geliyor.
- [Düzen dosyası](../Sources/Desk/Desktop/LayoutFile.swift) diskteki özgün baytları son doğrulanmış kopyayla karşılaştırıyor. Geçici dosya çözümlenince modeller doğrudan karşılaştırılıyor. Aynı veriyi karşılaştırma için tekrar kodlama kaldırıldı. Dosya boyutuyla orantılı okuma ve yazma, kilit, ayrı yedek, son anda çakışma kontrolü ve atomik taşıma korunuyor.
- [Durum paylaşımı](../Sources/Desk/Accounts/Community.swift) her zamanlayıcı vuruşunda bütün kartları taramıyor. Değişiklik veya evre sınırı yoksa periyodik kontrol O(1). Başlatma, durdurma, geri yükleme, uyanma ve evre değişiminde sayaçlar tekrar inceleniyor. Çakışan süreler tek kez toplanıyor.

## CPU ve bellek

[Ölçüm uygulaması](../Scripts/QA/OrbitBench.swift) ayrı geçici dizinde, yerel mimari için `-O` ve whole-module optimization ile çalışır. Beş görünür kart, 50 Hub açma ve kapama, 50 profil geçişi, 50 güncelleme, gizleme, gösterme ve yeniden yükleme sınanır. CPU süresi / geçen süre oranında %100 tek mantıksal çekirdeğin tamamıdır. Bellek, faz sonundaki resident set boyutudur. [Önce](Reports/Before.tsv) · [Sonra](Reports/After.tsv)

| Senaryo | CPU önce → sonra | Bellek önce → sonra | Süre önce → sonra |
| --- | ---: | ---: | ---: |
| Beş kart, boşta | %0,74 → %0,77 | 126,42 → 127,20 MiB | 3,05 → 3,05 sn |
| Hub açık | %0,81 → %0,71 | 131,28 → 132,16 MiB | 3,04 → 3,06 sn |
| 50 güncelleme | %28,35 → %27,78 | 128,88 → 129,73 MiB | 3,98 → 3,91 sn |
| 50 Hub çevrimi | %55,23 → %49,98 | 132,38 → 133,20 MiB | 6,32 → 5,66 sn |
| 50 profil geçişi | %36,86 → %35,86 | 130,64 → 131,36 MiB | 3,86 → 3,72 sn |
| Gizli, sayaç çalışıyor | %0,39 → %0,55 | 123,81 → 124,58 MiB | 3,06 → 3,07 sn |
| Gizli, sayaç yok | %0,72 → %0,57 | 123,59 → 124,28 MiB | 3,05 → 3,06 sn |

Tablo başlangıç ve son derleme için birer kısa çalışma gösteriyor. Ara ölçümde aynı beş kart boşta %0,61 CPU ve 126,41 MiB bellek kullandı. Test sabit beklemeler içerir. Boşta ve gizli sayaçta CPU biraz yükseldi. 50 Hub çevrimi 0,66 saniye daha kısa sürdü. Bellek farkı boşta +0,78 MiB oldu. Kalıcı enerji tüketimi, pil ömrü veya FPS hakkında bu değerlerden sonuç çıkarılamaz. Son ölçümde süreç tepe değeri 143,47 MiB oldu. Başlangıç ısınması dahil izlenen 366 eski pencere ve 376 hosting view serbest kaldı. Testin sonunda bekleyen kayıt, aktif sayaç veya zamanlayıcı döngüsü kalmadı. Bu kontrol tüm süreçte bellek sızıntısı olmadığını kanıtlamaz.

## Tekrar çalıştırma

```sh
swift test --filter PerformanceTests
Scripts/bench.sh
```

İkinci komutun en son sonuçları `.build/Benchmark/results.tsv` içinde yenilenir. Test sırasında makineyi boşta bırak. Büyük derlemeleri ve pencere testlerini ayrı çalıştır. Ölçüm, sistemdeki WindowServer ve GPU maliyetlerinin tamamını kapsamaz.

## Seçki hareketi · 29 Aralık 2026

Sayılar veri değiştiğinde güncellenir. Çiçek, ibre, ağ, plak, pil, servis, yağış ve kota çizimleri Core Animation üzerinde ilerler. Çiçek ve ibre saniyede en fazla 30 kareyle döner. Hareketi azaltma tercihi veya kartın görünmemesi animasyonu durdurur.

`bash Scripts/qa.sh ink-energy` görünür ve gizli sayacın güncellemelerini ölçer. `bash Scripts/qa.sh ink-motion .build/Review/Motion` sekiz örnek kartın aynı anda çalıştığı pencereyi kaydeder. Boş bir çıktı klasörü seç. Görüntüde değişen karelerin aralığı ile ekran saati geri çağrılarının sayısı farklı ölçümlerdir.
