# Ağ trafiği · bit

[Ink 01](../README.md) · **macOS**

<img src="../assets/screens/kart-gorunumu-m112.webp" width="320" alt="Saniyede 8 megabit alınıyor, 2 megabit gönderiliyor. Alt satırda Wi-Fi ve 8 Mbps’lik tepe yazıyor."> <img src="../assets/cards/12-ag-etkinligi-tepe.png" width="320" alt="900 Mbps’lik kısa tepeye rağmen 376,4 kbps indirme ve 80 kbps yükleme ayrı ayrı seçiliyor.">

*Orbit’in macOS kartından örnek verilerle alınan görüntüler. [Önizleme ve test kapsamı](../../Validation.md)*

**Ağ trafiği · bit** kartını ekle. Bir dosya indirirken altı dolu, kalın turkuaz çizgiyi, yüklerken ince mor çizgiyi izle. Sağ uç en son ölçümü gösterir. Alınan dolu bir noktayla, gönderilen bir halkayla biter. Erişilebilirlik ayarlarında **Renk kullanmadan ayırt et** açıksa mor çizgi ayrıca kesikli olur. **Ağ trafiği · bayt** kartında ilk örnekteki hızları 1 ve 0,3 MB/s olarak görürsün.

İki yön aynı ölçeği kullanır. Kısa bir sıçrama küçük değişimleri gizleyecek kadar büyükse grafiğin üst bölümü sıkışır. Kesikli gri bir çizgi bu bölümün nerede başladığını gösterir. İkinci örnekte 900 Mbps’lik tepenin yanında birkaç yüz kbps’lik iniş çıkışlar hâlâ görünüyor. Tepe görünen süreden çıkınca ölçek küçülür. Grafiğe tıklayarak 30 ya da 60 saniyeyi seçebilir; ölçülen süreyi, ortalamayı, en yüksek hızı ve ölçeği görebilirsin.

<img src="../assets/cards/12-ag-etkinligi-sifir.png" width="320" alt="Aktarım yokken iki yön de 0 Mbps gösteriyor. Çizgiler tabanda birleşiyor.">

Sabit hızda çizgi düz gider. Bağlantı kesilirse o aralık boş kalır. Kart yerel ağ trafiğini de sayar. İnternet paketinin hız sınırını ölçmek için **Hız testi** aracını aç.

## Network Traffic · Bits

<img src="../assets/screens/katalog-ornek-m112-en.webp" width="320" alt="Receiving 8 megabits per second and sending 2. The last line names Wi-Fi and the peak of 8 Mbps."> <img src="../assets/cards/12-ag-etkinligi-tepe-en.png" width="320" alt="376.4 kbps down and 80 kbps up stay readable beside a brief spike of 900 Mbps.">

*Sample readings rendered by the macOS widget.*

Add **Network Traffic · Bits**. Follow the thick teal line with the filled area for downloads and the thin purple line for uploads. The right edge shows the latest reading. Received ends in a dot, sent in a ring. With **Differentiate without colour** on in Accessibility settings, the purple line is also dashed. **Network Traffic · Bytes** shows the rates of the first example as 1 and 0.3 MB/s.

Both lines share a scale. If a brief spike would hide smaller changes, the chart compresses its upper range. A dashed grey line shows where that range begins. The scale shrinks when the peak leaves the visible window. Click the chart to choose 30 or 60 seconds and to see the measured duration, average, peak and scale.

<img src="../assets/cards/12-ag-etkinligi-sifir-en.png" width="320" alt="With no traffic, both directions read 0 Mbps on a shared baseline.">

A steady rate draws a flat line. A lost connection leaves a gap. Local transfers count too. To check connection speed, open **Speed Test**.

[Ağ ölçümleri](../../System.md)

---

← [AI Limitleri](11-ai-limitleri.md) · [Tüm kartlar](../README.md#kartlar) · [Windows’ta Görevler](windows-gorevler.md) →
