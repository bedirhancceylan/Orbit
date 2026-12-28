# Orbit

**Bedirhan Ceylan** · macOS ve Windows

Orbit, masaüstünde çalışan bir widget kataloğudur. Ders çalışırken bir konunun süresini tutabilir, yanına bir saat ve bir not ekleyebilir, sonra üç kartı birlikte başka bir köşeye taşıyabilirsin. Katalog kapalıyken kartlar çalışmaya devam eder.

**[macOS kurulumu](Docs/Distribution.md) · [Windows kurulumu](Windows/README.md) · [Kart kataloğu](Docs/Catalog.md) · [Test kapsamı](Docs/Validation.md)**

![Orbit’in macOS kataloğu](Docs/Previews/Window-Gallery.png)

## Orbit ile bir çalışma günü

- **Başlarken** Ders Odak kartından bir konu seç ve 25/5 veya 50/10 turu başlat. Kendi süreni de yazabilirsin. Birden fazla sayaca farklı etiket ve alarm sesi verebilirsin.
- **Çalışırken** notlarını ve saatini yan yana tut. Kartları seçip birlikte taşıdığında aralarındaki boşluk korunur. Müzik çubuğunu sürükleyerek parçada başka bir noktaya geç.
- **Günün sonunda** çalışma geçmişinde neye kaç dakika ayırdığını incele. macOS’ta özel bir arkadaş sunucusu kullanıyorsan çalışma ve mola durumunu paylaşmayı ayrıca açabilirsin.

| Zamanlayıcı | Konu ve süre | Günlük çalışma |
| --- | --- | --- |
| ![Timer](Docs/Previews/Window-Timer-A.png) | ![Ders Odak](Docs/Previews/FocusReady.png) | ![Günlük çalışma](Docs/Previews/FocusHistory.png) |

## Platformlar

| | macOS | Windows |
| --- | --- | --- |
| Arayüz | SwiftUI ve AppKit | Java 17 ve Swing |
| Katalog | 12 kategori, 100 tasarım | 39 kart |
| Çalıştırma | macOS 15+, Apple Silicon ve Intel için tek DMG | Java 17+ ile taşınabilir ZIP veya Windows’ta derlenen çalışma ortamı dahil uygulama |
| Yerleşim | Finder, ⌘ ile seçim, grup taşıma | Explorer, Ctrl ile seçim, grup taşıma |
| Müzik | Apple Music ve Spotify | Windows medya oturumunu destekleyen oynatıcılar |
| Hesap | Yerel profil ve isteğe bağlı arkadaş sunucusu | Yerel profil, arkadaş sunucusu bağlantısı yok |

İki uygulama sayaçlar, çalışma geçmişi ve masaüstü yerleşimi için her kullanıcının kendi bilgisayarında ayrı kayıt tutar. Platformlar arasında otomatik eşitleme yapılmaz. Ağ kullanan kartlar bağlantı gerektirir. Katalog görselleri test verisiyle üretilmiştir. Sürüm bilgisi [Info.plist](Resources/Info.plist) üzerinden yönetilir.

## İlk açılış ve gizlilik

Her kullanıcı kendi düzeniyle başlar. Mac paketi hesap, dosya listesi, anahtar, cihaz kimliği veya önceki bir kullanıcının çalışma geçmişini içermez. Windows kayıtları oturum açan kullanıcının `%LOCALAPPDATA%\Orbit` klasöründe tutulur. Yeni bir hesapta diğer kullanıcıların kartları yüklenmez. Güncelleme mevcut kullanıcının kayıtlarını korur.

- Sistem kartları ölçümleri çalıştıkları cihazdan alır. Katalogda görülen aygıtlar yalnızca tasarım önizlemesidir.
- Finder ve Explorer simge koruması ad ve içerik gerektirmez. Ekrandaki yerleşim için sınırlar bellekte işlenir.
- Hava durumu için şehrini seç. Yerel dosya ve proje kartları için ilgili öğeyi kendin bağla. Bağlantı gerektiren özellikler için [veri kaynakları ve izinlere](Docs/Network.md) bak.

## Windows

![Orbit’in Windows katalog önizlemesi](Docs/Previews/Windows.png)

Taşınabilir arşivi bir klasöre çıkar ve **Orbit.cmd** dosyasını çalıştır. Java 17 veya daha yenisi gerekir. Windows’ta tam JDK ile PowerShell üzerinden `./Windows/build.ps1` çalıştırıldığında `dist/Orbit-Windows.zip` içine çalışma ortamı da eklenir. macOS’ta `bash Windows/portable.sh` ile Java testlerini çalıştırıp `dist/Orbit-Windows-Portable.zip` oluşturabilirsin. [Paketler ve desteklenen işlevler](Windows/README.md)

## macOS

Yerel derleme için `bash Scripts/build.sh` çalıştır. `dist/Orbit.dmg` dosyasını açıp Orbit’i Applications klasörüne sürükle, imajı çıkar ve Uygulamalar’dan aç. Developer ID imzası ve notarization bulunmadığından başka bir Mac’te Gatekeeper açılışı engelleyebilir.

## Başlangıç

- **İlk açılış** için [yerel hesap oluştur](Docs/Previews/Window-FirstLogin.png) veya özel sunucu davetini kullan. Eski düzenler otomatik açılır. Kayıtların aynı macOS kullanıcısının `~/Library/Application Support/KiyiDesktop/` klasöründe kalır. Kullanıcı verileri DMG’ye dahil edilmez.
- **Katalogda** 12 kategori var. [Saat ve sayaç](Docs/Previews/Category-time.png) içinden Pomodoro’yu, [Geliştirme](Docs/Previews/Category-code.png) içinden AI Limitleri’ni bulabilirsin. **Tümü** seçiliyken 100 tasarımın tamamında Türkçe veya İngilizce ara. Yıldızla işaretlediğin kartlar **Favoriler** bölümünde görünür.
- **Widget yerleştirmek** için kartın adını veya önizlemesini tutup masaüstüne bırak. **Konum seç** ile de taşıyıp tıklayabilirsin. Esc iptal eder. Masaüstündeki karta kısa tıkla veya taşımak için sürükle. Sürgü ve metin alanlarında taşıma için ⌥ tuşunu basılı tut. Sağ tıkla içeriği düzenle veya konumu kilitle. Sahne’nin üst çubuğu modeli döndürür. Bilgisayarım kartının altındaki çubuk kapak açısını değiştirir.
- **Birden fazla kartı taşı**. Boş masaüstünde dikdörtgen çiz veya ⌘ basılıyken kartları tıkla. Seçimden bir kartı sürükle. Kilitli kartlar yerinde kalır. Finder’ın seçim hareketi algılanmıyorsa katalogdan **Toplu seç** düğmesine bas.
- **Boş konum bulma** otomatik çalışır. Kartlar arasında en az 6 puan bırakılır. Her dosyanın simgesi ve etiketinin etrafında 16 puan boşluk bırakmak için **Ayarlar → Yerleşim → Finder’a izin ver** ile macOS Otomasyon iznini ver. [Taşıma, simge koruması ve sınırlar](Docs/Placement.md)
- **Timer** için [kare ya da geniş](Docs/Previews/Window-Timer-Pair.png) görünümü seç. `90` yazarak 90 dakika ayarla. `26:20` de geçerli. Ses, çalma süresi ve etiket her kartta ayrıdır. Uyku ve yeniden açılışta kalan süre bitiş tarihinden hesaplanır. Mac uyurken veya Orbit kapalıyken ses çalmaz. [Sayaçlar ve alarm sınırları](Docs/Focus.md)
- **Ders Odak** ile konuyu kaydet. **Günlük çalışma** ekranında gün ve konu toplamlarını, önceki turları ve düzenlemeleri gör. [Çalışıyorum](Docs/Previews/Window-Company.png) mevcut sayaçları izler. Yeni sayaç açmaz. **Arkadaş ekle** ile kendi sunucuna katıl. Durum paylaşımı ayrıca onay ister. [Hesap, parola yenileme ve sunucu](Docs/Accounts.md)
- **Gerçek veriler** için masaüstündeki kartta **Bağlan** veya katalogda **Bağlantılar** seç. Şehir adına göre ara. Now Playing’de Müzik ya da Spotify’ı seç. Süresi bilinen bir parçada çubuğa tıkla veya sürükle. Spotify için çevrimiçi kapaklar ayrı bir tercihtir. Katalogdaki önizlemeler gerçek hesap bilgisi göstermez.
- **Dock ve menü çubuğu** için kataloğu aç, sarı düğme veya ⌘M ile küçült. Menü çubuğundaki yörünge simgesi kataloğu geri getirir. Katalog küçültülmemişken simge Hub’ı açar. Sağ tıkla uygulama menüsüne ulaş.

## Rehberler

[27 ana kart ve 73 araç seçeneği](Docs/Catalog.md) aynı işlevin farklı görünümlerini içerebilir. Ders Masam, Yaşayan Masa modu ve eski dosya tabanlı token sayacı kaldırıldı. Bu kartları içeren bir düzen ilk kez kaydedilmeden önce `layout.json.pre-4-1` yedeği alınır.

| Alan | Rehber |
| --- | --- |
| Saat ve çalışma | [Saatler](Docs/Clock.md) · [Odak geçmişi](Docs/Focus.md) · [Bugünün Üçü](Docs/Study.md) · [Kampüs](Docs/Campus.md) |
| Yerel ve bağlı veriler | [Dosya, takvim ve müzik](Docs/Personal.md) · [Hava ve radar](Docs/Forecast.md) · [Finans ve veri](Docs/Data.md) · [Ağ ve izinler](Docs/Network.md) |
| Sistem ve araçlar | [Sistem](Docs/System.md) · [Ölçümler](Docs/Meter.md) · [Desk](Docs/Desk.md) · [Çalışma alanı](Docs/Work.md) · [AI Limitleri](Docs/Limits.md) |
| Kalite | [Doğrulama](Docs/Validation.md) · [Performans](Docs/Performance.md) · [Dağıtım](Docs/Distribution.md) |

## Tek ürün, ayrı sorumluluklar

| Yol | İçerik |
| --- | --- |
| [Package.swift](Package.swift), [Sources/Engine](Sources/Engine/) | SwiftPM tanımı, zaman ve durum modelleri. Harici Swift paketi yok. |
| [Sources/Desk](Sources/Desk/) | `App` giriş noktası, `Desktop` pencereler ve kalıcılık, `UI` katalog ve ortak görünüm. Hesaplar, medya, saat, odak ve diğer kartlar özellik klasörlerinde. |
| [Resources](Resources/) | Paket bilgisi ve kullanıcı kılavuzu. İkon ve DMG arka planı derlemede yerel kodla çizilir. |
| [Server](Server/) | İsteğe bağlı özel arkadaş sunucusu, SQLite depolama ve testler. Mac istemcisinden ayrı çalışır. |
| [Windows](Windows/) | Windows istemcisi, testleri ve paketleme komutları. Java standart kütüphanesini kullanır. |
| [Tests](Tests/) | Özelliklere ayrılmış Swift testleri. |
| [Scripts](Scripts/) | Komutlar ve ortak kaynak listesi. `QA` pencere ve entegrasyon kontrolleri, `Fixtures` yapay veriler, `Packaging` imaj ve güncelleme araçları. |
| [Docs](Docs/) | Konu rehberleri, seçili görseller ve ölçüm raporları. |
| `.build/` | Yeniden üretilebilir ara ürünler, ortak test modülleri, geçici inceleme çıktıları. |
| `dist/` | Son Mac paketi, disk imajı ve SHA256SUMS ile üretilen Windows ZIP paketleri burada tutulur. |

## macOS geliştirme

Proje kökünde Xcode komut satırı araçlarıyla çalıştır. Tam test dizisi ayrıca Node.js 24 ve açık bir macOS grafik oturumu gerektirir. Widget uygulamasını kullanmak için Node.js gerekmez.

```sh
Scripts/build.sh
Scripts/verify.sh
Scripts/check.sh
Scripts/bench.sh
```

- `Scripts/check.sh` paket doğrulamasını da içerir. Arayüz testleri sırayla çalışır. Bu sırada başka bir pencerenin test alanını kapatmamasına dikkat et. Yalnızca Swift testleri için `Scripts/test.sh` kullan. Kurulu imzalı Codex CLI testi için [yönergeye](Docs/Limits.md) bak.
- Dağıtımı değiştirmeden incelemek için `Scripts/build.sh --stage` ve `Scripts/check.sh --stage` çalıştır. Aynı geçici hedef yeniden kullanılır. Yerel görsel kontroller `.build/Review/` içine yazılır.
- Kurulu kopyayı önceden kontrol etmek için `Scripts/update.sh --check` kullan. **`Scripts/update.sh` mevcut /Applications/Orbit.app kopyasını günceller.** `--build` eklenirse önce kaynaklardan yeni paket üretilir. Çalışan Orbit normal şekilde kapatılıp yeniden açılır. İlk kurulum yapmaz ve kullanıcı kayıtlarını taşımaz.


## Derleme çıktıları

[Orbit desktop](Scripts/Packaging/desktop.yml) iş akışı şablonu `.github/workflows/desktop.yml` konumuna eklendiğinde macOS disk imajını ve Windows için çalışma ortamı içeren arşivi ayrı makinelerde oluşturur. Başarılı işlerin çıktıları 14 gün tutulur. Kaynak arşivi yerel uygulama verilerini, hesap kayıtlarını veya derlenmiş paketleri içermez.
