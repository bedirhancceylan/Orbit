# Üç boyutlu görünümler ve veri kaynakları

Bu sayfa **3B ve görsel**, **Saat ve sayaç**, **Günlük**, **Sağlık**, **Finans** ve **Keyif** kategorilerindeki araçları anlatır. Katalogdaki büyük hava ve radar kartları için [konum seçimi ve tahminler](Forecast.md), finans ve oynatıcı kartları için [kişisel kartlar](Personal.md) rehberine bak.

## 3D

SceneKit sahneleri uygulamanın içinde geometriden üretilir. Kum saati, Mac’im ve Kır evi’nde imleci karta getirdiğinde veya Tab ile ulaştığında üstte döndürme sürgüsü belirir. VoiceOver modeli 15 derecelik adımlarla döndürür.

- **Kum saati** kalan süreyi solda büyük yazar, altında ne zaman biteceğini söyler. Süreye tıklayıp süreyi, adı ve alarmı değiştir. Sahneye tıklamak sayacı başlatır veya duraklatır. Hareketi Azalt, Düşük Güç Modu veya duraklatılmış harekette kum yüzde beşlik adımlarla iner. Kumun iki hazne arasındaki dağılımı sürenin ilerlemesini izler. Gerçek tanecik simülasyonu veya otomatik ters çevirme yok.
- **Mac’im** pilin yüzdesini, durumunu ve macOS’un bildirdiği kalan süreyi gösterir. Değerler yerel olarak okunur. Bilinmeyen değer yazılmaz. Pili olmayan Mac’te **Prizde** görünür. Bilgisayara tıklamak kapağı kapatır veya açar. Ara açılar için sürgüyü kullan. Bu stilize model gerçek duvar kâğıdını, donanım rengini, fiziksel kapak açısını veya tüm kabloları algılamaz.
- **Kır evi** ışığı Mac’in yerel saatine göre ayarlar. İstersen **Şehir seç** ile bir yer belirle. Işık artık o şehirdeki güneşe uyar ve henüz bir şey gönderilmez. **Bağlan** düğmesi yalnızca şehrin koordinatlarını Open-Meteo’ya gönderir, sıcaklığı ve gökyüzünü getirir. Yenileme başarısız olursa eski değer saatiyle birlikte kalır. Şehri değiştirmek veriyi siler. Gökyüzü bulutluluğu basitçe temsil eder. Canlı yağış parçacıkları yok.
- **Müzik sahnesi** için açık bir Music veya Spotify oynatıcısına bağlan. Alttaki kontroller [Müzik](Work.md) ile aynıdır. Sahne üzerindeki renkli çubuklar dekoratiftir. Ses analizi ve albüm kapağı alınmaz.

## Fiyat grafiğini okuma

<img src="Showcase/assets/screens/kart-gorunumu-m011.webp" width="252" alt="Örnek hisse fiyatı 24,20 dolar. Yukarı ok yüzde 5,22 artışı gösteriyor. Çizgi veri olmayan aralıkta kesiliyor."> <img src="Showcase/assets/cards/fiyat-dusus.png" width="252" alt="Örnek hisse fiyatı 98,10 dolar. Aşağı ok yüzde 3,31 düşüşü gösteriyor. Alt satır verinin eski olduğunu söylüyor.">

*Hisse fiyatı kartının iki örnek görünümü · Temsili veriler*

**Hisse fiyatı** kartı fiyatı, önceki kapanışa göre değişimi ve seansın çizgisini gösterir. **Seans grafiği** kartında bir işlem seansındaki beş dakikalık kapanışları inceleyebilirsin. Kesikli çizgi önceki kapanıştır. İmleci grafiğin üzerinde gezdir veya grafiği seçip ok tuşlarını kullan, ölçümün saati ve fiyatı değişim satırında görünür. Önceki kapanış gelmezse değişim yüzdesi gösterilmez.

**Kripto fiyatı** grafiğinde küçük halka son 24 saatin başlangıcını gösterir. Daha eski ölçümler soluk çizilir. Yüzde yalnızca parlak bölüme aittir.

Örneğin 10.00 ve 10.10 ölçümleri gelirken 10.05 eksikse çizgi arada kesilir. Tek bir ölçüm nokta olarak kalır. Kripto kartında 24 saatlik değişim için aradaki saatlik ölçümlerin de eksiksiz olması gerekir.

## Çevrimiçi veriler

Bu tablodaki kartlar önizlemede veya başlangıçta istek yapmaz. Önce kartı yerleştir. Hava durumu, Hava kalitesi, Polen ve Yağış radarı için [şehir seçiciyi](Forecast.md) aç. İstersen hazır şehirlerden birini kullan. Diğer kartlarda para birimi, sembol veya lig kodunu kontrol et. **Bağlan** düğmesine bas. Kır evi’nde şehir ve bağlantı kartın altındadır. Konum kendiliğinden saptanmaz.

Kaynaklar IP adresini ve gönderdiğin sorguyu görebilir. Özel bilgi, parola veya anahtar girme. Son yazılan sorgu bu Mac’teki düzene kaydedilir. Alınan sonuçlar oturum belleğinde kalır.

Hava, hava kirleticileri, polen, radar, döviz, hisse, kripto ve maç kartlarında üstteki ad ayarları açar. Şehri, para birimini, kodu veya ligi orada değiştirir, 15 dakikada bir yenilemeyi açar ve **Bağlantıyı kes** ile sonucu kaldırırsın. Seçimin kayıtlı kalır. Kart görünmüyorken yenileme sırasını atlar. Alttaki satır verinin ne zaman alındığını yazar. Bir saatten eski veri, radarda 20 dakikadan eski görüntü ve yenilenemeyen sonuç altın renkle işaretlenir. Eski değerler kartta kalır.

| Kart | Girdi ve kaynak | Gösterilenler ve sınırlar |
| --- | --- | --- |
| Hava özeti | Şehir seçimi · [Open-Meteo Forecast](https://open-meteo.com/en/docs) | Anlık sıcaklık, gökyüzü, hissedilen, önümüzdeki 12 saatin eğrisi ve üç günün en düşük, en yüksek sıcaklığı ile en yüksek yağış olasılığı. Saat değerleri gelmezse yerlerini yedi güne kadar tahmin alır. Yağış bildirimi yok. |
| Hava kirleticileri | Şehir seçimi · [CAMS, Open-Meteo](https://open-meteo.com/en/docs/air-quality-api) | Avrupa hava kalitesi endeksi, düzeyi ve PM₂.₅, PM₁₀, O₃, NO₂ ile UV için değer ve 24 saatlik eğri. Eğriler sıfırdan başlar, her biri kendi en yüksek değerine göre çizilir. Sensör yerine model çıktısıdır. |
| Polen tahmini | Şehir seçimi · [CAMS, Open-Meteo](https://open-meteo.com/en/docs/air-quality-api) | Günün en yüksek bitkisi ve altı bitkinin üç günlük en yüksek tahminleri. Yalnızca Avrupa’yı ve polen mevsimini kapsar. Gelmeyen değer sıfır sayılmaz, çizgiyle gösterilir. |
| Radar geçmişi | Şehir seçimi · [RainViewer](https://www.rainviewer.com/api/weather-maps-api.html) | Son altı görüntüyü zaman çizgisinden seç veya bir kez oynat. Halkalar şehre uzaklığı kilometre olarak gösterir. Eksik görüntünün yeri boş kalır, önceki görüntü tekrarlanmaz. Kapsama dışı alan ile yağış olmayan alan aynı görünebilir. Altlık haritası, ileri tahmin veya resmî uyarı yok. |
| Döviz çevir | Örnek `TRY` · [ECB günlük referans kurları](https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml) | EUR bazlı kur tablosundan seçilen para birimine göre hesaplanır. Üstteki tutara tıklayıp değiştir, iki para birimini yanındaki menülerden seç, ortadaki düğmeyle yerlerini değiştir. Kaynak ve hedef para birimi kartta kalır, değişiklik yeni istek göndermez. ECB’ye tutar ve para birimi gönderilmez. |
| Seans grafiği | Örnek `AAPL` · Yahoo Finance v8 chart | Bir seansın beş dakikalık kapanışları, son değer ve önceki kapanışa göre değişim. Kodu değiştirmek veya otomatik yenilemeyi açmak için karttaki kodun üzerine tıkla. Resmî destek garantisi olmayan uç nokta erişimi kısıtlayabilir. |
| Kripto fiyatı | Örnek `BTC-USD` · [Coinbase Exchange](https://docs.cdp.coinbase.com/api-reference/exchange-api/rest-api/products/get-product-candles) | En fazla 168 saatlik mum. Son 25 kapanışın her biri birer saat arayla kaydedildiyse 24 saatlik değişim gösterilir. |
| Maçlar | Örnek `bl1` · [OpenLigaDB](https://www.openligadb.de/) | Seçtiğin ligin haftasını gör. Oynanan, sıradaki veya son biten maç büyük yazılır, diğerleri altında üçer üçer durur. Bir maça tıklayınca o büyür ve yeni istek gönderilmez. Lig adından ligi, otomatik yenilemeyi ve bağlantıyı yönet. Ertelenen maçların ve henüz açıklanmayan skorların durumu ayrı gösterilir. Puan tablosu ve favori sıralaması yok. |

Open-Meteo ve CAMS tahminleri yerelleştirilip özetlenir. Veri atfı [Open-Meteo](https://open-meteo.com/) ve [Copernicus Atmosphere Monitoring Service](https://atmosphere.copernicus.eu/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Fiyatlar ve dış veri gecikebilir. Canlı servis yanıtları bu teslimde denenmedi. Her servisin kullanım şartları dış dağıtım öncesinde ayrıca değerlendirilmeli.

[Haberler, Hız testi, GitHub, Pull request’ler, Site yanıtı ve Web sayfası](System.md) için ilgili kartların ayrı veri ve onay kuralları var. [Yerel CSV’den gelir özeti](Work.md) ağ kullanmaz. [AI Limitleri](Limits.md) için sağlayıcı hesabını kullanabilirsin.
