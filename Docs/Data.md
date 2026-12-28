# Üç boyutlu görünümler ve veri kaynakları

Bu sayfa **3B ve görsel**, **Saat ve sayaç**, **Günlük**, **Sağlık**, **Finans** ve **Keyif** kategorilerindeki araçları anlatır. **Tümü** sekmesindeki büyük hava ve radar kartları için [konum seçimi ve tahminler](Forecast.md), finans ve oynatıcı kartları için [kişisel kartlar](Personal.md) rehberine bak.

## 3D

SceneKit sahneleri uygulamanın içinde geometriden üretilir. Üstteki kaydırıcı ile modeli döndürebilirsin.

- **Kum saati** için ayarları zamanlayıcıyla aynı yerden yap. Sahneye tıklamak sayacı başlatır veya duraklatır. Kumun iki hazne arasındaki dağılımı sürenin ilerlemesini izler. Gerçek tanecik simülasyonu veya otomatik ters çevirme yok.
- **Bilgisayarım** pil değerini ve şarj durumunu yerel olarak okur. Kapak açısı kaydırıcıyla değişir. Bu stilize model gerçek duvar kâğıdını, donanım rengini, fiziksel kapak açısını veya tüm kabloları algılamaz.
- **Kır evi** ışığı Mac’in yerel saatine göre ayarlar. Şehri seçip **Open-Meteo’ya gönder** düğmesine bastığında anlık sıcaklık ve hava durumu simgesini alır. Sahne bulutluluğu basitçe temsil eder. Canlı yağış parçacıkları yok.
- **Sahne** için açık bir Music veya Spotify oynatıcısına bağlan. Alttaki kontroller [Müzik](Work.md) ile aynıdır. Sahne üzerindeki renkli çubuklar dekoratiftir. Ses analizi ve albüm kapağı alınmaz.

## Çevrimiçi veriler

Bu tablodaki kartlar önizlemede veya başlangıçta istek yapmaz. Önce kartı yerleştir. Hava durumu, Hava kalitesi, Polen ve Yağış radarı için [şehir seçiciyi](Forecast.md) aç. İstersen hazır şehirlerden birini kullan. Diğer kartlarda para birimi, sembol veya lig kodunu kontrol et. **Bağlan** düğmesine bas. Kır evi kendi düğmesini kullanır. Konum kendiliğinden saptanmaz.

Kaynaklar IP adresini ve gönderdiğin sorguyu görebilir. Özel bilgi, parola veya anahtar girme. Son yazılan sorgu bu Mac’teki düzene kaydedilir. Alınan sonuçlar oturum belleğinde kalır. **Oto** seçeneği o oturum boyunca 15 dakikada bir yeniler. **Kapat** yenilemeyi durdurur. Başarısız yenilemede eski bir sonuç görünüyorsa üstteki saat son başarılı indirmeyi gösterir.

| Kart | Girdi ve kaynak | Gösterilenler ve sınırlar |
| --- | --- | --- |
| Hava durumu | Şehir seçimi · [Open-Meteo Forecast](https://open-meteo.com/en/docs) | Anlık sıcaklık, hissedilen, hava simgesi, günlük en düşük ve yüksek değerler ile mevcutsa en yüksek yağış olasılığı. Yağış bildirimi yok. Tarih sırası ay ve gün. |
| Hava kalitesi | Şehir seçimi · [CAMS, Open-Meteo](https://open-meteo.com/en/docs/air-quality-api) | EU AQI ve mevcutsa PM₂.₅, PM₁₀, O₃, NO₂ ve UV. Sensör yerine model çıktısıdır. |
| Polen | Şehir seçimi · [CAMS, Open-Meteo](https://open-meteo.com/en/docs/air-quality-api) | Altı bitki türünün üç günlük en yüksek tahminleri. Bölge veya mevsim için veri gelmezse boş değerler sıfır sayılmaz. |
| Yağış radarı | Şehir seçimi · [RainViewer](https://www.rainviewer.com/api/weather-maps-api.html) | Merkez işareti etrafındaki son altı radar karesi arasında kaydır. Ölçek seviyesi 7. Kapsama dışı alan ile yağış olmayan alan aynı görünebilir. Altlık haritası, ileri tahmin veya resmî uyarı yok. |
| Döviz | Örnek `TRY` · [ECB günlük referans kurları](https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml) | EUR bazlı kur tablosundan seçilen para birimine göre hesaplanır. Tutarı üst kutuda değiştir. ECB’ye tutar ve baz para gönderilmez. |
| Hisse | Örnek `AAPL` · Yahoo Finance v8 chart | Bir seansın beş dakikalık kapanışları, son değer ve önceki kapanışa göre değişim. Resmî destek garantisi olmayan uç nokta erişimi kısıtlayabilir. |
| Kripto | Örnek `BTC-USD` · [Coinbase Exchange](https://docs.cdp.coinbase.com/api-reference/exchange-api/rest-api/products/get-product-candles) | En fazla 168 saatlik mum ve 24 mum geriye göre fark. Eksik mumlarda aralık 24 saati aşabilir. |
| Futbol | Örnek `bl1` · [OpenLigaDB](https://www.openligadb.de/) | Seçili ligin dönen maçları, varsa skor veya yerel başlangıç zamanı. Puan tablosu ve favori sıralaması yok. |

Open-Meteo ve CAMS tahminleri yerelleştirilip özetlenir. Veri atfı [Open-Meteo](https://open-meteo.com/) ve [Copernicus Atmosphere Monitoring Service](https://atmosphere.copernicus.eu/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Fiyatlar ve dış veri gecikebilir. Canlı servis yanıtları bu teslimde denenmedi. Her servisin kullanım şartları dış dağıtım öncesinde ayrıca değerlendirilmeli.

[Haberler, Hız testi, GitHub, Pull request’ler, Erişilebilirlik ve Web sayfası](System.md) için ilgili kartların ayrı veri ve onay kuralları var. [Yerel CSV’den gelir özeti](Work.md) ağ kullanmaz. [AI Limitleri](Limits.md) için sağlayıcı hesabını kullanabilirsin.
