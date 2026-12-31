# macOS widget’ları · teknik notlar

[Kullanım rehberi](Showcase/MacosWidgetlari.md) · [Yerleşim](Placement.md) · [Dağıtım](Distribution.md)

## Parçalar

| Yer | Görev |
| --- | --- |
| `Sources/Widgets/OrbitWidgets.swift` | Eklentinin girişi. Galerideki altı widget’ı tanımlar. |
| `Sources/Desk/SystemWidgets/` | Eklenti ile Orbit’in ortak kaynağı. Özet dosyası, düğmelerin komutları ve çizimler. |
| `Sources/Desk/Desktop/WidgetBridge.swift`, `DesktopWidgets.swift` | Orbit tarafı. Özeti yazar, komutları dinler, tıklamayı karta götürür. |
| `Scripts/widgets.sh` | Xcode projesi olmadan `Orbit.app/Contents/PlugIns/OrbitWidgets.appex` paketini derler ve imzalar. |
| `.github/widgets/`, `orbit-widgets.yml` | Eklentiyi gerçek galeride deneyen otomatik deneme. |

## Veri yolu

Orbit her başarılı kayıttan sonra `~/Library/Application Support/KiyiDesktop/Widgets/feed.json` dosyasını yeniler. Yalnızca bir widget’ın görünümü değişecekse yazar ve yalnızca o widget’ı yeniletir. Dosyanın izinleri `0600`, klasörün `0700`.

Eklenti kendi sandbox’ında çalışır. Tek ek yetkisi bu klasörü okumaktır. Ağ, yazma ve başka klasör yetkisi yoktur. Çalışan bir sürenin ilerlemesi, gece yarısı ve pazartesi, Orbit’e yeniden sormadan aynı özetten hesaplanır. Bu hesap `WidgetFeedTests` ile sınanır.

Düğmeler Orbit’e yalnızca bir ad gönderir. Örneğin `local.kiyi.desktop.widget.pause`. Orbit yalnızca son gösterdiği özetin sunduğu komutları kabul eder. Bir oturum yokken gelen duraklatma, artık listede olmayan bir iş veya bağlı bir anımsatıcı için gelen komut yok sayılır.

Orbit kapalıysa 1,5 saniye içinde yanıt gelmez. Eklenti o zaman Orbit’i aynı komutun adresiyle arkada başlatır, örneğin `orbit-widget:start.1`. Orbit kataloğu açmadan masaüstünü kurar ve komutu yerine getirir. Bu adres sisteme bir bağlantı türü olarak kaydedilmez.

## Ücretsiz dağıtım

Orbit Apple Developer üyeliği olmadan, ad-hoc imzayla dağıtılıyor. Galerinin böyle bir eklentiyi kabul etmesi için gereken koşullar ölçülerek bulundu.

- Eklentinin kendi imzasında `com.apple.security.app-sandbox` yetkisi olmalı.
- Uygulama `/Applications` içinde olmalı ve en az bir kez açılmalı.
- App Group bu imzayla kullanılamıyor. Özet bu yüzden salt okunur klasör istisnasıyla paylaşılıyor.
- Her sürümün `CFBundleVersion` değeri artmalı. Aynı kalırsa macOS eski görüntüyü göstermeyi sürdürüyor.
- `Metadata.appintents` klasörü olmadan düğmeler görünür ama çalışmaz. Xcode’un ürettiği bu listeyi `Scripts/widgets.sh` hazırlar.

`chronod` günlüğündeki `purging instead because we shouldn't cache it` ve `Ignoring restricted or unknown extension` satırları çalışan durumda da yazılıyor. Tek başlarına bir hata göstermezler.

## Düzenleme modu

**Widget’ları Düzenle** açıkken macOS bütün uygulama pencerelerini saklar. Masaüstünün bir üstünden en üst katmana kadar on farklı pencere katmanı denendi, hiçbiri görünür kalmadı. Mod kapanınca pencereler kendiliğinden döner. Masaüstünü Göster ve Mission Control sırasında Orbit’in kartları yerinde kalır.

Bir macOS widget’ı masaüstünde Orbit kartının bir üst katmanında durur. Orbit bu yüzden yeni yer ararken widget’ların çerçevelerini dolu sayar. Çerçeveler macOS’un açık pencere listesinden okunur, izin gerekmez.

## Neler doğrulandı?

GitHub’ın geçici Mac’lerinde gerçek galeri açılarak denendi. Bu makinelerde Sistem Bütünlüğü Koruması kapalıdır.
