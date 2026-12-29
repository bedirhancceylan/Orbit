# Orbit

[![Orbit Ink 01 · macOS örneği · Ders Odak, Müzik, Timer, CPU ve Bellek](Docs/Showcase/assets/ink-01.webp)](Docs/Showcase/README.md)

*macOS · Örnek verilerle SwiftUI kartları · [Hareketli örnek](Docs/Showcase/README.md#hareket)*

Orbit, macOS ve Windows’ta çalışma kartlarını masaüstüne yerleştirir. Bir konu seçip odak süreni başlat, notunu yanına koy ve günün sonunda hangi konuya ne kadar zaman ayırdığını gör. Kataloğu kapatsan da Orbit açık kaldığı sürece kartların çalışmaya devam eder.

**[Ink 01 kartlarını keşfet](Docs/Showcase/README.md)** · [Mac’e kur](Docs/Distribution.md) · [Windows’ta başla](Windows/README.md)

- Mac’te **Bu Mac’te başla** ile hesap açmadan ilk düzenini kurabilirsin. **Seçki → Çalışma → Dördünü ekle** yoluyla görevlerini, odak sayacını, yaklaşan teslimlerini ve günlük çalışma süreni bir araya getir.
- Windows’ta **Seçki → Ders Odak** kartını ekle, konunu yaz ve ilk turunu başlat.

Mac’te 12, Windows’ta 6 Ink görünümü var. Kartları tek tek seçebilir, klasik görünümleri kullanabilir ve sık kullandıklarını yıldızlayabilirsin. Düzenin ve çalışma geçmişin kullandığın bilgisayarda kalır. Mac ve Windows arasında otomatik eşitleme yok.

[Kart kataloğu](Docs/Catalog.md) · [Çalışma süreni incele](Docs/Focus.md) · [Yerleşim ve simge koruması](Docs/Showcase/Masaustu.md#konum)

**Bedirhan Ceylan** · macOS ve Windows

## Platformlar

| | macOS | Windows |
| --- | --- | --- |
| Arayüz | SwiftUI ve AppKit | Java 17 ve Swing |
| Katalog | 12 kategori, 112 görünüm | 39 kart türü, 45 görünüm |
| Çalıştırma | macOS 15+, Apple Silicon ve Intel için tek DMG | Java 17+ ile taşınabilir ZIP veya Windows’ta derlenen çalışma ortamı dahil uygulama |
| Yerleşim | Finder, ⌘ ile seçim, grup taşıma | Explorer, Ctrl ile seçim, grup taşıma |
| Müzik | Apple Music ve Spotify | Windows medya oturumunu destekleyen oynatıcılar |
| Hesap | Yerel profil ve isteğe bağlı arkadaş sunucusu | Yerel profil, arkadaş sunucusu bağlantısı yok |

Ağ kullanan kartlar bağlantı gerektirir. Katalog görselleri test verisiyle üretilmiştir. Sürüm bilgisi [Info.plist](Resources/Info.plist) üzerinden yönetilir.

## İlk açılış ve gizlilik

Her kullanıcı kendi düzeniyle başlar. Mac paketi hesap, dosya listesi, anahtar, cihaz kimliği veya önceki bir kullanıcının çalışma geçmişini içermez. Windows kayıtları oturum açan kullanıcının `%LOCALAPPDATA%\Orbit` klasöründe tutulur. Yeni bir hesapta diğer kullanıcıların kartları yüklenmez. Güncelleme mevcut kullanıcının kayıtlarını korur.

- Sistem kartları ölçümleri çalıştıkları cihazdan alır. Katalogda görülen aygıtlar yalnızca tasarım önizlemesidir.
- Finder ve Explorer simge koruması ad ve içerik gerektirmez. Ekrandaki yerleşim için sınırlar bellekte işlenir.
- Hava durumu için şehrini seç. Yerel dosya ve proje kartları için ilgili öğeyi kendin bağla. Bağlantı gerektiren özellikler için [veri kaynakları ve izinlere](Docs/Network.md) bak.

## Windows

[![Windows’ta Seçki ve kart ekleme](Docs/Showcase/assets/screens/windows-secki.webp)](Docs/Showcase/Windows.md)

Taşınabilir arşivi bir klasöre çıkar ve **Orbit.cmd** dosyasını çalıştır. Java 17 veya daha yenisi gerekir. Windows’ta tam JDK ile PowerShell üzerinden `./Windows/build.ps1` çalıştırıldığında `dist/Orbit-Windows.zip` içine çalışma ortamı da eklenir. macOS’ta `bash Windows/portable.sh` ile Java testlerini çalıştırıp `dist/Orbit-Windows-Portable.zip` oluşturabilirsin. [Paketler ve desteklenen işlevler](Windows/README.md)

## macOS

Yerel derleme için `bash Scripts/build.sh` çalıştır. `dist/Orbit.dmg` dosyasını açıp Orbit’i Applications klasörüne sürükle, imajı çıkar ve Uygulamalar’dan aç. Developer ID imzası ve notarization bulunmadığından başka bir Mac’te Gatekeeper açılışı engelleyebilir.

## Kartlarla çalışma

- **[İlk açılışta](Docs/Showcase/Baslangic.md)** hesapla devam ettiğinde yerel kayıt ve davet seçenekleri açılır. Mevcut korumalı düzenler kendi giriş koşullarıyla açılır. Kayıtların aynı macOS kullanıcısının `~/Library/Application Support/KiyiDesktop/` klasöründe kalır.
- **Kart eklerken** tek kart için **+** düğmesini kullan. [Dört kartı birlikte](Docs/Showcase/Baslangic.md#duzen) eklerken onaydan önce veya yeterli yer yokken düzen değişmez. Ders Odak’ta 25/5 ya da 50/10 turu seçebilir veya kendi süreni yazabilirsin. Turu masaüstünde kendin başlatırsın.
- **Katalogda** Tümü’ne geçince 12 kategori açılır. [Saat ve sayaç](Docs/Previews/Category-time.png) içinden Pomodoro’yu, [Geliştirme](Docs/Previews/Category-code.png) içinden AI Limitleri’ni bulabilirsin. **Tümü** seçiliyken 112 görünümün tamamında Türkçe veya İngilizce ara. Yıldızla işaretlediğin kartlar **Favoriler** bölümünde görünür.
- **Widget yerleştirmek** için kartın adını veya önizlemesini tutup masaüstüne bırak. **Konum seç** ile de taşıyıp tıklayabilirsin. Esc iptal eder. Masaüstündeki karta kısa tıkla veya taşımak için sürükle. Sürgü ve metin alanlarında taşıma için ⌥ tuşunu basılı tut. Sağ tıkla içeriği düzenle veya konumu kilitle. Sahne’nin üst çubuğu modeli döndürür. Bilgisayarım kartının altındaki çubuk kapak açısını değiştirir.
- **Birden fazla kartı taşı**. Boş masaüstünde dikdörtgen çiz veya ⌘ basılıyken kartları tıkla. Seçimden bir kartı sürükle. Kilitli kartlar yerinde kalır. Finder’ın seçim hareketi algılanmıyorsa katalogdan **Toplu seç** düğmesine bas.
- **Konumu koru**. Dosya taşırken kartlar yerinde kalır. Üstü kapanan simgeye erişmek için karta sağ tıkla. Mac’te **Dosyalara erişmek için tümünü gizle** veya kilidi açık kartta **Çakışmayı gider**, Windows’ta **Alttaki dosyalara eriş (15 sn)** seçeneğini kullan.
- **Boş konum bulma** kart eklerken ve sürüklerken çalışır. Kartlar arasında 6 puan, simgelerle etiketlerinin çevresinde 16 puan bırakılır. Mac’te **Ayarlar → Yerleşim → Finder’a izin ver** ile simge korumasını aç. **Dosyalar taşındığında widget’ları otomatik kaydır** ayrı bir tercihtir ve varsayılan olarak kapalıdır. [Taşıma, simge koruması ve sınırlar](Docs/Placement.md)
- **Timer** için [kare ya da geniş](Docs/Previews/Window-Timer-Pair.png) görünümü seç. `90` yazarak 90 dakika ayarla. `26:20` de geçerli. Ses, çalma süresi ve etiket her kartta ayrıdır. Uyku ve yeniden açılışta kalan süre bitiş tarihinden hesaplanır. Mac uyurken veya Orbit kapalıyken ses çalmaz. [Sayaçlar ve alarm sınırları](Docs/Focus.md)
- **Ders Odak** ile konuyu kaydet. **Günlük çalışma** ekranında gün ve konu toplamlarını, önceki turları ve düzenlemeleri gör. [Çalışıyorum](Docs/Previews/Window-Company.png) mevcut sayaçları izler. Yeni sayaç açmaz. **Arkadaş ekle** ile kendi sunucuna katıl. Durum paylaşımı ayrıca onay ister. [Hesap, parola yenileme ve sunucu](Docs/Accounts.md)
- **Gerçek veriler** için masaüstündeki kartta **Bağlan** veya katalogda **Bağlantılar** seç. Şehir adına göre ara. Now Playing’de Müzik ya da Spotify’ı seç. Süresi bilinen bir parçada çubuğa tıkla veya sürükle. Spotify için çevrimiçi kapaklar ayrı bir tercihtir. Katalogdaki önizlemeler gerçek hesap bilgisi göstermez.
- **Dock ve menü çubuğu** için kataloğu aç, sarı düğme veya ⌘M ile küçült. Menü çubuğundaki yörünge simgesi kataloğu geri getirir. Katalog küçültülmemişken simge Hub’ı açar. Sağ tıkla uygulama menüsüne ulaş.

## Rehberler

[27 ana kart, 73 araç ve 12 Ink görünümü](Docs/Catalog.md) aynı işlevin farklı görünümlerini içerebilir. Ders Masam, Yaşayan Masa modu ve eski dosya tabanlı token sayacı kaldırıldı. Bu kartları içeren bir düzen ilk kez kaydedilmeden önce `layout.json.pre-4-1` yedeği alınır.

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
- Yalnızca geliştirici Mac’inde otomatik teslim için [yerel paket ve GitHub güncellemeleri](Scripts/DeveloperUpdate/README.md) rehberine bak. Standart DMG bu özelliği etkinleştirmez.

## Derleme çıktıları

[Orbit desktop](Scripts/Packaging/desktop.yml) iş akışı şablonu `.github/workflows/desktop.yml` konumuna eklendiğinde macOS disk imajını ve Windows için çalışma ortamı içeren arşivi ayrı makinelerde oluşturur. Başarılı işlerin çıktıları 14 gün tutulur. Kaynak arşivi yerel uygulama verilerini, hesap kayıtlarını veya derlenmiş paketleri içermez.
