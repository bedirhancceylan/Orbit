# Bugünkü çalışma

[Ink 01](../README.md#kartlar) · **macOS** · 320 × 320 pt

<img width="320" src="../assets/cards/04-bugunku-calisma.png" alt="Bugün seçili. Büyük sayı 1 sa 35 dk, altında tüm sayaçlarla 2 sa 5 dk, sağda tamamlanan hedef halkası. Grafikte pazar gününün turuncu ve mor sütunu.">
<img width="320" src="../assets/cards/04-bugunku-calisma-saatler.png" alt="Saatler görünümü. CS 301 saat 09’da, CS 310 saat 13’te çalışılmış. İnce çizgi şu anki saati gösteriyor.">

*SwiftUI kartı, örnek veriler · [Önizleme kapsamı](../../Validation.md)*

Kartı yukarıdan aşağı oku: **seçtiğin gün**, **haftası**, **konuları**.

- **Büyük sayı** seçtiğin günün net ders süresidir. Altındaki tek satır o gün için en önemli bilgiyi söyler. Örnekte gri kutucuk, Timer ve Pomodoro gibi diğer sayaçlarla birlikte toplamın **2 sa 5 dk** olduğunu gösteriyor. Çakışan süreler bir kez sayılır.
- **Halka** günlük hedefindir. Hedefin yokken boş durur, tıkla ve hedefini seç. Hedef, kayıtlı sürelerini değiştirmez.
- **Hafta** günleri, **Saatler** seçtiğin günün hangi saatlerinde çalıştığını gösterir. Oklar haftalar arasında gezer.
- Bir güne tıkla veya sol ve sağ oku kullan. Bugünün üstünde ince bir çizgi durur, günü yeşil yazılır. Seçtiğin başka bir gün açık zeminle belli olur. Başka bir gündeyken üstteki **Bugün** seni geri getirir.
- Sütunun gri ucu diğer sayaçların eklediği süredir. Yeşil çizgi **Hedef**, soluk çizgi yanında yazan süredir. Çalışmadığın günün yeri boş kalır. İmleci bir sütunun üstüne getirince süresini okursun.
- En alttaki cümle haftanın toplamını ve günlük ortalamasını söyler. İmleci üstünde tutunca en verimli günün görünür. İlk kaydından önceki günler ortalamaya girmez.

**⋯** menüsünde günün geçmişi, hedef ve **Günü sıfırla** var. Sıfırlama yalnızca seçtiğin günün kart toplamlarını temizler, oturumların geçmişte kalır. **Geri al** hemen büyük sayının altında durur ve sonradan eklenen süreleri de korur.

## Günler konularının rengine ayrılır

[Nova](boslugum.md#konu)’da veya [Ders Odak](02-ders-odak.md)’ta ne çalıştığını yazarsan o günün sütunu bölünür. Örneğin gün içinde CS 301, sonra CS 310 ve yeniden CS 301 çalıştın. Sütun aşağıdan yukarı aynı sırayla üç parça olur, birinci ile üçüncü parça aynı renktedir. Ad vermediğin süre mavi kalır.

<img width="320" src="../assets/cards/04-bugunku-calisma-konu.png" alt="CS 310 seçili. Haftada yalnızca mor bölümler parlak. Grafiğin altında CS 310 için 3 sa 20 dk ve günde 28 dk yazıyor.">

- Seçtiğin günün konuları altta adı ve süresiyle yazar. Birine tıkla: o konu bütün haftada öne çıkar, en alttaki cümle yalnızca onun toplamını ve ortalamasını söyler. Yeniden tıklayınca hepsi geri gelir.
- İmleci bir parçanın üstüne getirince konuyu, süresini ve saat aralığını okursun.
- **CS 301** ile **CS301** iki ayrı konudur ve ayrı renk alır. Büyük ve küçük harf fark etmez.

[Konular ve renkleri nasıl belirleniyor?](../../Focus.md#konular-ve-geçmiş)

### Study Today

[Still image](../assets/cards/04-bugunku-calisma-en.png) · [Hours](../assets/cards/04-bugunku-calisma-saatler-en.png) · [One topic](../assets/cards/04-bugunku-calisma-konu-en.png)

Read the card from top to bottom: **the day you chose**, **its week**, **its topics**. The large number is the study time of that day. The line below it says what matters most about the day, for example the total with all other timers. Click the ring to set a **daily goal**. Without one it stays empty. **Week** shows the days, **Hours** shows when you worked, and the arrows move between weeks. The grey end of a bar is time from other timers, the green line is your **Goal**, the thin upright line is today. A light plate marks another day that you chose, and a day without study stays empty. The sentence at the bottom gives the total of the week and the average of a day. Rest the pointer on it to see your best day.

The **⋯** menu opens the history of the day, the goal and **Reset day**. A reset clears only that day’s card totals. Your sessions stay in **History**. **Undo** stands right below the large number and keeps any time added since.

Say what you work on in [Nova](boslugum.md#konu) or Study Focus and the day splits into its topics. CS 301, then CS 310, then CS 301 again makes three parts in that order, the first and the last in the same color. Time without a topic stays blue. Click a topic below the chart to keep it bright in the whole week. “CS 301” and “CS301” are two topics, capital letters make no difference.

[Süreler nasıl hesaplanır?](../../Focus.md) · [Günlük çalışma](../Baslangic.md#gecmis)

---

← [Sıradaki ve Teslimler](03-siradaki-ve-teslimler.md) · [Tüm kartlar](../README.md#kartlar) · [Timer](05-timer.md) →
