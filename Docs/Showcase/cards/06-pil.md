# Pil

[Ink 01](../README.md) · **macOS**

![macOS · Yüzde 87 pil ve Şarj oluyor göstergesi](../assets/cards/06-pil.png)

*Örnek veriler · [Önizleme ve test kapsamı](../../Validation.md)*

Derse çıkmadan önce Mac’inin pil yüzdesine bak. Kart, adaptörün takılı olmasıyla pilin şarj olmasını ayrı gösterir. Örnekte pil %87 dolu ve şarj oluyor. Gösterge yeni bir ölçüm geldiğinde değişir. Dahili pil bilgisi alınamıyorsa kartta yüzde görünmez.

Pil azaldıkça hücreler yeşilden sarıya, sonra kırmızıya döner. Renk %40’ın altında yavaş yavaş ısınır, %20 civarında sarı, %12’nin altında kırmızıdır. Adaptörü taktığında yeşile döner ve şarj olurken hücrelerden bir ışık geçer.

- **%10 ve altında** kartın sağında kırmızı **Hemen şarj et** etiketi belirir ve hücreler ara ara parlar.
- **%5’in altında** kartın ortasını **Mac birazdan kapanacak** uyarısı kaplar. macOS kalan süreyi tahmin edebiliyorsa altında yazar.

Uyarılar pilin kendisini yormaz. Hareketler kısa sürer ve aralarında kart durur, Düşük Güç Modu’nda aralar iki katına çıkar. **Hareketi Azalt** açıksa renk ve yazı değişir, parlama olmaz. VoiceOver uyarıyı bir kez okur.

**English** · The cells turn from green to yellow and then red as the battery empties. At 10% a red **Charge now** label appears. Below 5% the card says **This Mac will shut down soon**, with the time left when macOS can estimate it. Plugging in brings green back at once.

[Pil ve aygıt ölçümleri](../../Meter.md)

---

← [Timer](05-timer.md) · [Tüm kartlar](../README.md#kartlar) · [Yağış tahmini](07-yagis-tahmini.md) →
