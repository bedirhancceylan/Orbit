# Üç boyutlu görünümler ve veri kaynakları

Bu sayfa **3B ve görsel**, **Saat ve sayaç**, **Günlük**, **Sağlık**, **Finans** ve **Keyif** kategorilerindeki araçları anlatır. Katalogdaki büyük hava ve radar kartları için [konum seçimi ve tahminler](Forecast.md), finans ve oynatıcı kartları için [kişisel kartlar](Personal.md) rehberine bak.

## 3D

SceneKit sahneleri uygulamanın içinde geometriden üretilir. Kum saati, Mac’im ve Kır evi’nde imleci karta getirdiğinde veya Tab ile ulaştığında üstte döndürme sürgüsü belirir. VoiceOver modeli 15 derecelik adımlarla döndürür.

- **Kum saati** kalan süreyi solda büyük yazar, altında ne zaman biteceğini söyler. Süreye tıklayıp süreyi, adı ve alarmı değiştir. Sahneye tıklamak sayacı başlatır veya duraklatır. Hareketi Azalt, Düşük Güç Modu veya duraklatılmış harekette kum yüzde beşlik adımlarla iner. Kumun iki hazne arasındaki dağılımı sürenin ilerlemesini izler. Gerçek tanecik simülasyonu veya otomatik ters çevirme yok.
- **Mac’im** pilin yüzdesini, durumunu ve macOS’un bildirdiği kalan süreyi gösterir. Değerler yerel olarak okunur. Bilinmeyen değer yazılmaz. Pili olmayan Mac’te **Prizde** görünür. Bilgisayara tıklamak kapağı kapatır veya açar. Ara açılar için sürgüyü kullan. Bu stilize model gerçek duvar kâğıdını, donanım rengini, fiziksel kapak açısını veya tüm kabloları algılamaz.
- **Kır evi** ışığı Mac’in yerel saatine göre ayarlar. İstersen **Şehir seç** ile bir yer belirle. Işık artık o şehirdeki güneşe uyar ve henüz bir şey gönderilmez. **Bağlan** düğmesi yalnızca şehrin koordinatlarını Open-Meteo’ya gönderir, sıcaklığı ve gökyüzünü getirir. Yenileme başarısız olursa eski değer saatiyle birlikte kalır. Şehri değiştirmek veriyi siler. Gökyüzü bulutluluğu basitçe temsil eder. Canlı yağış parçacıkları yok.
- **Müzik sahnesi** için açık bir Music veya Spotify oynatıcısına bağlan. Alttaki kontroller [Müzik](Work.md) ile aynıdır. Sahne üzerindeki renkli çubuklar dekoratiftir. Ses analizi ve albüm kapağı alınmaz.

## Fiyat grafiğini okuma

<img src="Showcase/assets/cards/fiyat-artis.png" width="252" alt="Örnek hisse fiyatı 222,22 dolar. Yukarı ok yüzde 3,84 artışı gösteriyor."> <img src="Showcase/assets/cards/fiyat-dusus.png" width="252" alt="Örnek hisse fiyatı 211,40 dolar. Aşağı ok yüzde 1,22 düşüşü gösteriyor.">

*Hisse fiyatı kartının iki örnek görünümü · Temsili veriler*

**Hisse fiyatı** kartına bir sembol girip fiyatı getir. **Seans grafiği** kartında bir işlem seansındaki beş dakikalık kapanışları inceleyebilirsin. Önceki kapanış gelmezse değişim yüzdesi gösterilmez.

Örneğin 10.00 ve 10.10 ölçümleri gelirken 10.05 eksikse çizgi arada kesilir. Tek bir ölçüm nokta olarak kalır. **Kripto fiyatı** kartında 24 saatlik değişim için aradaki saatlik ölçümlerin de eksiksiz olması gerekir.

## Çevrimiçi veriler

Bu tablodaki kartlar önizlemede veya başlangıçta istek yapmaz. Önce kartı yerleştir. Hava durumu, Hava kalitesi, Polen ve Yağış radarı için [şehir seçiciyi](Forecast.md) aç. İstersen hazır şehirlerden birini kullan. Diğer kartlarda para birimi, sembol veya lig kodunu kontrol et. **Bağlan** düğmesine bas. Kır evi’nde şehir ve bağlantı kartın altındadır. Konum kendiliğinden saptanmaz.

Kaynaklar IP adresini ve gönderdiğin sorguyu görebilir. Özel bilgi, parola veya anahtar girme. Son yazılan sorgu bu Mac’teki düzene kaydedilir. Alınan sonuçlar oturum belleğinde kalır. **Oto** seçeneği o oturum boyunca 15 dakikada bir yeniler. **Kapat** yenilemeyi durdurur. Başarısız yenilemede eski bir sonuç görünüyorsa üstteki saat son başarılı indirmeyi gösterir.

| Kart | Girdi ve kaynak | Gösterilenler ve sınırlar |
| --- | --- | --- |
| Hava durumu | Şehir seçimi · [Open-Meteo Forecast](https://open-meteo.com/en/docs) | Anlık sıcaklık, hissedilen, hava simgesi, günlük en düşük ve yüksek değerler ile mevcutsa en yüksek yağış olasılığı. Yağış bildirimi yok. Tarih sırası ay ve gün. |
| Hava kirleticileri | Şehir seçimi · [CAMS, Open-Meteo](https://open-meteo.com/en/docs/air-quality-api) | EU AQI ve mevcutsa PM₂.₅, PM₁₀, O₃, NO₂ ve UV. Sensör yerine model çıktısıdır. |
| Polen tahmini | Şehir seçimi · [CAMS, Open-Meteo](https://open-meteo.com/en/docs/air-quality-api) | Altı bitki türünün üç günlük en yüksek tahminleri. Bölge veya mevsim için veri gelmezse boş değerler sıfır sayılmaz. |
| Radar geçmişi | Şehir seçimi · [RainViewer](https://www.rainviewer.com/api/weather-maps-api.html) | Son altı ölçüm zamanını incele. Eksik karelerde önceki görüntü tekrarlanmaz. Ölçek seviyesi 7. Kapsama dışı alan ile yağış olmayan alan aynı görünebilir. Altlık haritası, ileri tahmin veya resmî uyarı yok. |
| Döviz çevir | Örnek `TRY` · [ECB günlük referans kurları](https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml) | EUR bazlı kur tablosundan seçilen para birimine göre hesaplanır. Tutarı üst kutuda değiştir. ECB’ye tutar ve baz para gönderilmez. |
| Seans grafiği | Örnek `AAPL` · Yahoo Finance v8 chart | Bir seansın beş dakikalık kapanışları, son değer ve önceki kapanışa göre değişim. Resmî destek garantisi olmayan uç nokta erişimi kısıtlayabilir. |
| Kripto fiyatı | Örnek `BTC-USD` · [Coinbase Exchange](https://docs.cdp.coinbase.com/api-reference/exchange-api/rest-api/products/get-product-candles) | En fazla 168 saatlik mum. Son 25 kapanışın her biri birer saat arayla kaydedildiyse 24 saatlik değişim gösterilir. |
| Maçlar | Örnek `bl1` · [OpenLigaDB](https://www.openligadb.de/) | Seçili ligde maçın durumunu, varsa skoru veya yerel başlangıç zamanını gör. Ertelenen maçların ve henüz açıklanmayan skorların durumu ayrı gösterilir. Puan tablosu ve favori sıralaması yok. |

Open-Meteo ve CAMS tahminleri yerelleştirilip özetlenir. Veri atfı [Open-Meteo](https://open-meteo.com/) ve [Copernicus Atmosphere Monitoring Service](https://atmosphere.copernicus.eu/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Fiyatlar ve dış veri gecikebilir. Canlı servis yanıtları bu teslimde denenmedi. Her servisin kullanım şartları dış dağıtım öncesinde ayrıca değerlendirilmeli.

[Haberler, Hız testi, GitHub, Pull request’ler, Erişilebilirlik ve Web sayfası](System.md) için ilgili kartların ayrı veri ve onay kuralları var. [Yerel CSV’den gelir özeti](Work.md) ağ kullanmaz. [AI Limitleri](Limits.md) için sağlayıcı hesabını kullanabilirsin.
