# Yağış tahmini

[Ink 01](../README.md) · **macOS**

<img src="../assets/cards/07-yagis-tahmini.png" width="320" alt="Saat 14.00 seçili, 1,2 mm yağış bekleniyor. İlk yağış 13.00’te 0,4 mm.">

*Örnek veriler · [İngilizce görünüm](../assets/cards/07-yagis-tahmini-en.png) · [Önizleme ve test kapsamı](../../Validation.md)*

Şehri seç ve iki farklı saatin sütunlarına tıkla. Örnekte 13.00 sütununda 0,4 mm, 14.00 sütununda 1,2 mm görürsün. Açık zemin seçtiğin saati gösterir, miktarı solda büyük yazar. Altta tahminin alındığı saat, kaynağı ve lisansı durur. Tahmin eskir veya yenilenemezse bu saat turuncuya döner.

Sütunların yüksekliği her gün aynı ölçeği kullanır: az yağış alçak, sağanak yüksek görünür. Bir saatte 2,5 mm’nin altı **Hafif**, 2,5–10 mm **Orta**, 10 mm ve üstü **Kuvvetli** sayılır. Bu sınırlar Dünya Meteoroloji Örgütü’nündür. Her bölüm üç eşit adımdır ve en küçük yağış bile bir blok gösterir. Seçtiğin saatin bölümü sağda beyaz yazar. Yağışlı saatlerin üstünde damlalar düşer. Hareketi Azalt açıkken veya sağ tık menüsünden **Hareketi durdur** seçince çizilmezler.

**İlk yağış** görünen saatler içinde yağış beklenen ilk saati belirtir. Önceki saatlerde eksik ölçüm varsa kart yalnızca **Yağış** yazar. Bütün saatler kuruysa **22:00’ye kadar yağmur yok** yazar. Arada bir saatin verisi eksikse yalnızca o saate kadar söz verir. **–** işareti o saat için veri olmadığını gösterir.

İçinde bulunduğun saatte yağış bekleniyorsa aynı satır, sonraki saatlerin en sakinini yazar: **16:00 – 17:00 en sakin, 0 mm**. Grafikte o saatin çevresinde ince bir çerçeve durur. Cümleye tıklarsan o saat seçilir. Eşit saatlerden en erken olanı yazılır.

Şimdi kuruysa satırda ilk yağış saati kalır, çünkü ne kadar kuru kalacağını o söyler. Şu durumlarda da öneri çıkmaz, grafik kalır: bir saatin verisi eksikse, bütün saatler kuru veya aynıysa, sonraki saatlerin hepsi şimdikinden yağışlıysa, bu saatler içinde şehirde yaz ya da kış saatine geçiliyorsa, tahmin yenilenemediyse.

Open-Meteo tahmini saatliktir. Yağışın tam olarak hangi dakikada başlayacağını göstermez. Öneri de bu yüzden bir saati söyler, dakika sözü vermez.

### Rain Forecast

The columns use the same scale every day. Below 2.5 mm in an hour is **Light**, 2.5 to 10 mm **Moderate** and 10 mm or more **Heavy**, the limits of the World Meteorological Organization. Each part has three equal steps, and even the smallest rain shows one block.

**First rain** names the first hour with rain. When every hour is dry the card says **No rain until 10:00 PM**. If rain is expected in the present hour, the same line names the calmest of the coming hours instead: **4:00 – 5:00 PM is calmest, 0 mm**. A thin outline marks that hour in the chart, and a light plate marks the hour you chose. Click the sentence to select it. The earliest of equal hours is named.

While it is dry now, the first rain stays, because it says how long that lasts. There is also no suggestion when an hour is missing, when all hours are dry or alike, when every coming hour is wetter than this one, when the clocks of the city change within these hours, or after a failed refresh. The chart stays. Below it stand the time of the forecast, its source and its license. The time turns amber when the forecast is old or could not be refreshed. The forecast is hourly, so the card names an hour and promises no minutes.

[Hava verileri ve konum](../../Forecast.md)

---

← [Pil](06-pil.md) · [Tüm kartlar](../README.md#kartlar) · [Müzik](08-muzik.md) →
