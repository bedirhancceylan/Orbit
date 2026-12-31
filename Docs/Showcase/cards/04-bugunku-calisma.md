# Bugünkü çalışma

[Ink 01](../README.md#kartlar) · **macOS** · 320 × 320 pt

<img width="320" src="../assets/cards/04-bugunku-calisma.png" alt="Pazar günü seçili. Sütunu CS 301 için turuncu, CS 310 için mor. Net ders 1 sa 35 dk, tüm sayaçlar 2 sa 5 dk.">
<img width="320" src="../assets/cards/04-bugunku-calisma-saatler.png" alt="Saatler görünümü. CS 301 saat 09’da, CS 310 saat 13’te çalışılmış. İnce çizgi şu anki saati gösteriyor.">

*SwiftUI kartı, örnek veriler · [Önizleme kapsamı](../../Validation.md)*

Pazartesiden pazara bir gün seç. Gün adına, tarihe veya sütuna tıklayabilir, sol ve sağ oklarla gün değiştirebilirsin. Çerçeve seçtiğin günü, ışıklı nokta bugünü gösterir. **Bugün** ile güncel haftaya dön.

Örnekte pazar gününün turuncu ve mor bölümleri birlikte **1 sa 35 dk net dersi**, taralı bölüm diğer sayaçların eklediği **30 dakikayı** gösteriyor. **Tüm sayaçlar** toplamı 2 sa 5 dk. Taralı kısmın adı grafiğin altında **Diğer sayaçlar** olarak yazar. Çakışan süreler bir kez sayılır. **Eksik geçmiş** görürsen bilinen ders süresi görünür, bilinmeyen toplam çizgiyle gösterilir.

**Hafta** görünümü günleri, **Saatler** görünümü seçtiğin günün hangi saatlerinde çalıştığını gösterir. Haftanın solundaki **1 sa**, **2 sa** gibi değerler çizgilerin süresidir. Saatlerde dolu bir sütun tam bir saattir. İmleci bir sütunun üstüne getirince süresi yazar.

Sağdaki halkaya tıklayıp **günlük hedef** belirle. Grafikte solunda **Hedef** yazan kesikli çizgi hedefini, halka seçtiğin günün ne kadarını tamamladığını gösterir. Hedef, kayıtlı sürelerini değiştirmez.

Alttaki şeritte haftanın toplamı, günlük ortalaması ve en verimli günü var. İlk kaydından önceki günler ortalamaya girmez.

**Geçmiş** ile o günün konularını ve oturumlarını incele. **Günü sıfırla** seçeneğini onayladığında yalnızca seçtiğin günün kart toplamları sıfırlanır. Oturumların geçmişte kalır. **Geri al** sonradan eklenen süreleri de korur. Konulu bir günde bu üç işlem sağ alttaki **⋯** menüsünde durur.

## Günler konularının rengine ayrılır

[Nova](boslugum.md#konu)’da veya [Ders Odak](02-ders-odak.md)’ta ne çalıştığını yazarsan o günün sütunu bölünür. Örneğin gün içinde CS 301, sonra CS 310 ve yeniden CS 301 çalıştın. Sütun aşağıdan yukarı aynı sırayla üç parça olur, birinci ile üçüncü parça aynı renktedir. Ad vermediğin süre mavi kalır.

<img width="320" src="../assets/cards/04-bugunku-calisma-konu.png" alt="CS 310 seçili. Haftada yalnızca mor bölümler parlak. Şerit CS 310 için 3 sa 20 dk, günlük 28 dk ve en verimli gün çarşamba 47 dk gösteriyor.">

- Seçtiğin günün konuları altta adı ve süresiyle yazar. Birine tıkla: o konu bütün haftada öne çıkar, şerit yalnızca onun toplamını, ortalamasını ve en verimli gününü gösterir. Yeniden tıklayınca hepsi geri gelir.
- İmleci bir parçanın üstüne getirince konuyu, süresini ve saat aralığını okursun.
- **CS 301** ile **CS301** iki ayrı konudur ve ayrı renk alır. Büyük ve küçük harf fark etmez.

[Konular ve renkleri nasıl belirleniyor?](../../Focus.md#konular-ve-geçmiş)

### Study Today

[Still image](../assets/cards/04-bugunku-calisma-en.png) · [Hours](../assets/cards/04-bugunku-calisma-saatler-en.png) · [One topic](../assets/cards/04-bugunku-calisma-konu-en.png)

Pick a day from Monday to Sunday, or switch to **Hours** to see when you worked. Click the ring to set a **daily goal**. The strip shows the total, the daily average and the best day of the week. The values on the left belong to the lines behind the bars, and the dashed line named **Goal** is your goal. The striped section, **Other timers** below the chart, adds only the extra time from other timers. On Sunday, 95 minutes of study and 30 additional minutes make 2 hours and 5 minutes in all. **Reset day** affects only that day’s card totals. Your sessions stay in **History**. **Undo** keeps any time added since the reset.

Say what you work on in [Nova](boslugum.md#konu) or Study Focus and the day splits into its topics. CS 301, then CS 310, then CS 301 again makes three parts in that order, the first and the last in the same color. Time without a topic stays blue. Click a topic below the chart to keep it bright in the whole week. “CS 301” and “CS301” are two topics, capital letters make no difference.

[Süreler nasıl hesaplanır?](../../Focus.md) · [Günlük çalışma](../Baslangic.md#gecmis)

---

← [Sıradaki ve Teslimler](03-siradaki-ve-teslimler.md) · [Tüm kartlar](../README.md#kartlar) · [Timer](05-timer.md) →
