# macOS widget’ları · teknik notlar

[Kullanım rehberi](Showcase/MacosWidgetlari.md) · [Yerleşim](Placement.md) · [Dağıtım](Distribution.md)

## Parçalar

| Yer | Görev |
| --- | --- |
| `Sources/Widgets/OrbitWidgets.swift` | Eklentinin girişi. Galerideki altı widget’ı tanımlar. |
| `Sources/Desk/SystemWidgets/` | Eklenti ile Orbit’in ortak kaynağı. Özet dosyası, düğmelerin komutları ve çizimler. `WidgetInk.swift`, `CardLook` değerlerinin kopyasını taşır, `SystemWidgetLookTests` ikisini karşılaştırır. |
| `Sources/Desk/Desktop/WidgetBridge.swift`, `DesktopWidgets.swift` | Orbit tarafı. Özeti yazar, komutları dinler, tıklamayı karta götürür. |
| `Scripts/widgets.sh` | Xcode projesi olmadan `Orbit.app/Contents/PlugIns/OrbitWidgets.appex` paketini derler ve imzalar. |
| `.github/widgets/`, `orbit-widgets.yml` | Eklentiyi gerçek galeride deneyen otomatik deneme. |

## Veri yolu

Orbit her başarılı kayıttan sonra `~/Library/Application Support/KiyiDesktop/Widgets/feed.json` dosyasını yeniler. Yalnızca bir widget’ın görünümü değişecekse yazar ve yalnızca o widget’ı yeniletir. Dosyanın izinleri `0600`, klasörün `0700`.

Eklenti kendi sandbox’ında çalışır. Tek ek yetkisi bu klasörü okumaktır. Ağ, yazma ve başka klasör yetkisi yoktur. Çalışan bir sürenin ilerlemesi, gece yarısı ve pazartesi, Orbit’e yeniden sormadan aynı özetten hesaplanır. Bu hesap `WidgetFeedTests` ile sınanır.

macOS bir widget’a günde sınırlı sayıda yenileme hakkı verir. Bu yüzden her widget önündeki saatlerin görüntülerini tek listede hazırlar. Günün akışı on dakikada bir, çalışan bir oturum beş dakikada bir, geri sayım tam saatlerde değişir. Liste bitince macOS yenisini ister, bu günde en çok beş kez olur.

Düğmeler Orbit’e yalnızca bir ad gönderir. Örneğin `local.kiyi.desktop.widget.pause`. Bir konu veya iş, adın içinde kendi işaretiyle ve istenen sonuçla geçer. Orbit yalnızca son gösterdiği özetin sunduğu komutları kabul eder. Bir oturum yokken gelen duraklatma, aynı işin ikinci tıklaması veya bağlı bir anımsatıcı için gelen komut bu yüzden yok sayılır.

macOS, sandbox içindeki eklentinin başka bir uygulamayı başlatmasına izin vermiyor. Orbit bu yüzden kapanırken özete kapandığını yazar. Widget’ın düğmeleri o zaman Orbit’i aynı komutla açan bağlantılara dönüşür, örneğin `orbit-widget:start`. Küçük boyda tek bağlantıya yer olduğu için widget’ın tamamı bu bağlantıdır. Orbit kataloğu açmadan masaüstünü kurar ve komutu yerine getirir. Bu adres sisteme bir bağlantı türü olarak kaydedilmez.

Orbit beklenmedik biçimde kapandıysa ilk basış 1,5 saniye yanıtsız kalır. Widget bunu fark eder ve bağlantılı görünümüne geçer, sonraki basış Orbit’i açar. Yavaş bir Mac’te geçiş birkaç saniye sürebilir.

Orbit bir sonraki açılışta yerel parolanı soracaksa kapanırken özeti siler. Widget’lar parolayı yazana kadar hiçbir iş, konu veya tarih göstermez.

[Kişisel kartlar örtülüyken](Showcase/Sunum.md) özet, örtülen widget’ların adlarını `covered` alanında taşır ve verilerini içermez. O widget’ların düğmeleri ve komutları kapalıdır. Özet bu durumda kaydın bitmesini beklemeden yazılır.

## Görünüm ve hareket

Her widget dört kenarda 20 noktalık boşluğu kendisi bırakır, macOS’un kendi kenar payı kapalıdır. Metinler kartların beş rolünü, çubuklar ve halkalar aynı renkleri kullanır. Şeffaf ve renklendirilmiş görünümde macOS bir rengin yalnızca yoğunluğunu kullanır, bu yüzden tonlar orada beyazın farklı yoğunluklarına döner.

Bir widget görüntülerden oluşur, hareket yalnızca iki görüntü arasında olur. Haftanın çubukları ve limitler yeni değere uzar, günün işareti ilerler, sıradaki iş biteni yukarı iter. Düğmeye basılınca süre ve sayı, Orbit yanıt verene kadar soluklaşır. Hareketi Azalt açıkken yalnızca kısa bir geçiş kalır.

## Ücretsiz dağıtım

Orbit Apple Developer üyeliği olmadan, ad-hoc imzayla dağıtılıyor. Aşağıdaki koşulların hepsi sağlanınca galeri eklentiyi kabul etti. Gerekli oldukları Apple’ın belgelerinden ve aynı yolu kullanan açık kaynak uygulamalardan geliyor.

- Eklentinin kendi imzasında `com.apple.security.app-sandbox` yetkisi olmalı.
- Uygulama `/Applications` içinde olmalı ve en az bir kez açılmalı.
- App Group bu imzayla kullanılamıyor. Özet bu yüzden salt okunur klasör istisnasıyla paylaşılıyor.
- Her sürümün `CFBundleVersion` değeri artmalı. Aynı kalırsa macOS eski görüntüyü göstermeyi sürdürüyor.
- `Metadata.appintents` klasörü olmadan düğmeler görünür ama çalışmaz. Xcode’un ürettiği bu listeyi `Scripts/widgets.sh` hazırlar.

`chronod` günlüğündeki `purging instead because we shouldn't cache it` ve `Ignoring restricted or unknown extension` satırları çalışan durumda da yazılıyor. Tek başlarına bir hata göstermezler.

## Düzenleme modu

**Widget’ları Düzenle** açıkken macOS uygulama pencerelerini saklar. Masaüstü simgelerinin katmanından ekran koruyucununkine kadar on dört pencere katmanı denendi, hiçbiri görünür kalmadı. Mod kapanınca pencereler kendiliğinden döner. Masaüstünü Göster ve Mission Control sırasında Orbit’in kartları yerinde kalır.

Bir macOS widget’ı masaüstünde Orbit kartının bir üst katmanında durur. Orbit bu yüzden yeni yer ararken widget’ların çerçevelerini dolu sayar. Çerçeveler macOS’un açık pencere listesinden okunur, izin gerekmez.

## Neler doğrulandı?

GitHub’ın geçici Mac’lerinde gerçek galeri açıldı, widget’lar eklendi ve düğmelerine basıldı. Deneme [`probe.sh`](../.github/widgets/probe.sh) ile yinelenebilir. Bu makinelerde Sistem Bütünlüğü Koruması kapalıdır ve Orbit’in yerinde gerçek özet dosyasını yazan küçük bir uygulama durur.

| Sistem | Sonuç |
| --- | --- |
| macOS 26.7.3 · Intel | Altı widget’ın on iki seçeneği de listelendi, on biri üç boyda eklendi. Başlat, Duraklat, Sürdür ve iş işaretleme aynı saniyede ulaştı. Masaüstünde on bir widget varken yeni durumun widget’ta görünmesi bir denemede dört saniyeyi biraz aştı. Yeni sürümden sonra widget’lar yeni dilde yeniden çizildi. Kapatılan Orbit, widget’taki **Başlat** ile açıldı ve oturumu başlattı. |
| macOS 26.7.3 · Apple silicon | Listelendi, üç widget eklendi. Başlat, Duraklat, Sürdür ve iş işaretleme aynı saniyede ulaştı. Kapatılan Orbit, widget’taki **Başlat** ile açıldı ve oturumu başlattı. |
| macOS 27.0.1 · Apple silicon | Listelendi, üç widget eklendi, düğmeler aynı saniyede ulaştı. Kapatılan Orbit, widget’taki **Başlat** ile açıldı ve oturumu başlattı. |

Zorla kapatılan Orbit, üç sistemde de aynı düğmeye yeniden basınca açıldı. Çoğunda ikinci basış yetti, Intel’de bir denemede üçüncüsü gerekti.

Galerideki adlar Orbit’in dilindedir. macOS bu adları saklar ve dil değişince hemen yeniden sormaz. Denemede yeni adlar bir sonraki sürüm kurulunca geldi, widget’ların kendisi hemen değişti.

Çizimler ayrıca küçük, orta ve büyük boyda, iki dilde ve veri yokken, eski veriyle, uzun adlarla üretilip gözle incelendi.

**Henüz denenmedi.** macOS 15, Sistem Bütünlüğü Koruması açık bir Mac, Bildirim Merkezi’ne ekleme, birden fazla ekran ve kişisel bir Mac’te günlerce kullanım.
