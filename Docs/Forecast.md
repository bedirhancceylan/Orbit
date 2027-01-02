# Hava ve radar

**Saatlik hava.** Üstte şu anki sıcaklık ve gökyüzünün resmi, altında yağışın bir cümlesi durur: kuruysa **22:00’ye kadar yağmur yok**, değilse ilk yağışın saati ve miktarı. Resim sakince hareket eder, kart örtülünce durur. Sağ tık menüsündeki **Hareketi durdur** onu sabit tutar. **Saatler**, **7 gün** ve **Güneş** düğmeleri hemen altlarındaki grafiği değiştirir. Kart son seçtiğin görünümü hatırlar. Saatler görünümünde çizgi sıcaklığı, mavi sütunlar yağışı gösterir. Yağış beklenmiyorsa sütun çizilmez. İnce dikey çizgi ve yeşil nokta şimdiyi gösterir. Bir saate tıkladığında üstteki değerler o saate geçer, aynı saate yeniden tıkladığında şimdiye döner. Sol ve sağ ok tuşları da saat seçer.

**Hava kalitesi.** Üstteki sayı Avrupa hava kalitesi endeksidir, yanındaki sözcük havanın ne kadar iyi olduğunu söyler. Bu bölüm yerinde kalır. Altındaki **Saatler** ince tozun (PM₂.₅) 24 saatlik tahminini, **Kirleticiler** dört maddenin ölçümünü, **UV ve polen** güneş ve üç polen türünü gösterir. Bir sütuna tıkladığında o saatin değeri grafiğin üstünde yazar.

**Gece yarısından sonra.** Şehirde saat 23.00 iken ertesi günün 01.00 saatini seç. Sıcaklık aralığı ertesi güne, yağış değeri seçtiğin saate aittir. O günün aralığı gelmediyse kart önceki günün değerlerini taşımaz. Verinin güncellenme saatini ve kaynağı kartın altında görebilirsin.

## Konum seçimi ve veri bağlantısı

1. **Bağlantılar → Hava ve radar → Şehir ara** menüsünü aç. Şehir, ilçe veya posta kodunu yazıp **Ara** düğmesine ya da Return tuşuna bas. Hazır şehirler yazdıkça bu Mac’te süzülür ve arama yapmadan seçilebilir.
2. Aynı isimli şehirleri ayırt etmek için sonuçların altındaki bölge ve ülke bilgisine bak. Şehir adından sonra ülke veya eyalet ekleyebilirsin. Örneğin *Paris, France* ve *Paris, Texas* farklı yerleri bulmana yardım eder. İki karakterli adlarda tam eşleşme, üç ve üzerinde adın başından eşleşme aranır. İlk 15 sonuç gösterilir.
3. Sonucu seçip **Konumu bağla** düğmesine bas. Bu profilin mevcut ve yeni **Saatlik hava**, **Yağış tahmini**, **Hava kalitesi** ve **Yağış radarı** kartları seçilen konumu kullanır. Erişim durumları Bağlantılar penceresinde görünür.
4. Tek kart için doğrudan kartın üzerindeki **Şehir ara → Bağlan** yolunu kullan. Bağlı bir kartın sol üstündeki yer adına tıklayarak konumu değiştir. Katalogda **Eklenince bağlan** ile konum önceden seçilebilir. **Koordinatla seç** yalnızca istediğinde kullanabileceğin ek bir seçenektir.
5. Sağ üstteki ok veriyi yeniler. **İçerik ayarları… → Bağlantıyı kes** kartın isteklerini iptal eder ve kartın konumunu siler. Profilin tamamı için **Bağlantılar → Hava bağlantılarını kes** yolunu kullan. Bu yol, kendi şehrini tutan **Hava özeti**, **Hava kirleticileri**, **Radar geçmişi**, **Polen tahmini** ve **Kır evi** kartlarının bağlantısını da keser ve şehirlerini siler.

[Sağlık → Polen ve 3B ve görsel → Kır evi](Data.md) de aynı seçiciyi kullanır. Güneş, Ay ve dünya haritası araçlarında yerel saat hesabı için yalnızca macOS’un tanıdığı saat dilimine sahip sonuçlar listelenir.

## Veriler ve gizlilik

- Orbit konum servislerini açmaz. Yalnızca **Ara** veya Return ile gönderdiğin sorgu, arayüz dili ve sonuç seçenekleri [Open-Meteo Geocoding](https://open-meteo.com/en/docs/geocoding-api) servisine gider. Yer verisi [GeoNames](https://www.geonames.org/) kaynaklıdır. Arama geçmişi diske yazılmaz. Arama metnini değiştirmek veya seçiciyi kapatmak bekleyen isteği iptal eder.
- Bir tahmin kartını bağladığında seçilen koordinatlar ilgili sağlayıcıya, radarın harita bölgesi Apple Haritalar’a iletilir. Elle verdiğin özel etiket gönderilmez. Seçilen ad ve koordinatlar uygulama düzeninde saklanır. Önceki sürümde bir defa veri almak için yazılan koordinatlar düzenli bağlantı başlatmaz. Galeri önizlemesi otomatik olarak ağa çıkmaz.
- Dünya çapında yer araması, ölçümlerin her bölgede mevcut olduğu anlamına gelmez. Kapsam sağlayıcıya göre değişir. Ticari dağıtımdan önce [Open-Meteo kullanım koşullarını](https://open-meteo.com/en/pricing) ve aşağıdaki radar koşullarını incele. Bu sürüm kişisel kullanım için herkese açık sunucuları kullanır.

## Kartlar

| Kart | Güncelleme | Görüntülenen veriler |
| --- | --- | --- |
| Air Quality | 60 dk | [CAMS ENSEMBLE ve Open-Meteo](https://open-meteo.com/en/docs/air-quality-api) kaynaklı Avrupa hava kalitesi endeksi, 24 saate kadar saatlik tahmin, dört kirletici, UV ve üç polen türü. Eksik ölçümler çizgiyle gösterilir. |
| Weather | 15 dk | [Open-Meteo](https://open-meteo.com/en/docs) hava modeline göre sıcaklık, hissedilen sıcaklık, gün doğumu, gün batımı ve önceki saatin yağışını saymadan 11 saate kadar toplam tahmini yağış. On bir saatlik seçim ve sonraki yedi gün için ortak sıcaklık ekseni. Saatler seçilen konuma göre gösterilir. |
| Rain Radar | 10 dk | [RainViewer](https://www.rainviewer.com/api/weather-maps-api.html) tarafından sağlanan en son 13 kareye kadar geçmiş radar görüntüsü ve kapsama bilgisi. Alttaki noktalardan kare seç. Üstte kare üretim zamanı Mac’in yerel saatine göre görünür. |

Hava verileri [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) kapsamında özetlenir. Bunlar model tahminleridir. Bazı bölgelerde polen veya UV bilgisi bulunmayabilir. [RainViewer kullanım koşulları](https://www.rainviewer.com/api.html) kişisel ve eğitim amaçlı kullanımı kapsar. [Geçerli radar API’si](https://www.rainviewer.com/api/transition-faq.html) geçmiş görüntü sağlar. Radar gelecekteki yağış tahminini göstermez.

## Radarın okunması

[MapKit](https://developer.apple.com/documentation/mapkit/mkmapsnapshotter) konum merkezli bir harita üretir. Yağış katmanı ve harita aynı Mercator alanını kullanır. Alttaki küçük bilgi bölgesi harita atfı için ayrılmıştır. Harita alınamazsa ölçüm nötr zemin üzerinde kalır. Kapsama maskesine göre merkez kapsama dışındaysa veya maske alınamadıysa kart bunu belirtir. Kapsama belirsizken boş bir görüntüden yağmur yağmadığı sonucu çıkarılamaz.

## Yenileme ve doğrulama

Kartın görünür kopyaları bir indirme oturumu paylaşır. Son görünür kopya kapandığında veya tamamen örtüldüğünde bekleyen yenileme ve ağ isteği durur. Tekrar görünür olduğunda süre geçtiyse yenilenir. Son başarılı sonuç aynı oturumda ve aynı konumda korunur. Hata durumunda uyarı simgesi belirir ve üç dakika sonra tekrar denenir. Konum değiştiğinde eski değerler gösterilmez. Radarın zaman çizelgesinde tekrar kullanılan kareler bellekte tutulur.

`Tests/Weather/ForecastTests.swift` ve `Tests/Weather/ForecastLiveTests.swift` örnek JSON ve yerel PNG üretimiyle veri ayrıştırma, geçersiz yanıtlar, görünürlük, izin tercihi, konum değişikliği, radar kapsamı ve bellekteki karelerin tekrar kullanımını denetler. Testler kişisel konum göndermez. Sağlayıcıların anlık erişilebilirliği ve gerçek bölgelerdeki kapsama, yerel yanıt örnekleriyle doğrulanamaz.

[GlobalPlaceTests](../Tests/Weather/GlobalPlaceTests.swift) çevrimdışı yanıtlarla çok dilli arama, özel karakterler, aynı adlı şehirler, geçersiz veriler, aramanın iptali, yerel seçim ve çevrimdışı hata yönetimini denetler.
