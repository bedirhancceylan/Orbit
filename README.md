# Orbit

[![Orbit · Nova ve Dosya İskelesi kartları](Docs/Showcase/assets/next/orbit.webp)](Docs/Showcase/README.md)

*macOS · Örnek veriler · [Hareketli tasarım örneği](Docs/Showcase/README.md#hareket)*

Bir işe başlamak için gerekenleri masaüstüne yerleştir. **Ders Odak** ile bir tur başlat, **Not**’a sıradaki adımı yaz, molada **Müzik**’ten parçayı değiştir. Yeni bir kart eklemek istediğinde kataloğu aç.

[Kartlara göz at](Docs/Showcase/README.md) · [Mac’e kur](Docs/Distribution.md) · [Windows’ta başla](Windows/README.md) · [Windows kartlarını incele](Docs/Showcase/WindowsKartlari.md)

Mac’te **16 Seçki görünümü dahil 116**, Windows’ta **47** katalog seçeneği var. Mac’te **Seçki → Yeni** altında Nova, Dosya İskelesi, Ortak Saat ve Metin Merceği’ni bulabilirsin.

## İlk düzenini kur

1. Orbit simgesinden **[Kart ekle](Docs/Showcase/Arayuz.md)**’yi seç.
2. **Seçki**’den **Ders Odak**’ı masaüstüne bırak. **25 dk** veya **50 dk** seçip **Başlat**’a bas.
3. Konunu ya da mola süreni değiştirmek için kartın **Ayarlar** menüsünü kullan. Sık kullandığın klasik görünümleri de seçebilirsin.

## Bir sonraki işine geç

- **[Nova](Docs/Showcase/cards/boslugum.md) · macOS** — Takviminde sıradaki etkinliğe kadar ne kadar zaman kaldığını gör. Bu aralığa sığan bir sayacı karttan başlat.
- **[Dosya İskelesi](Docs/Showcase/cards/dosya-iskelesi.md) · macOS** — Finder’dan dosyalarını bırak. Birini seçip **Önizle** ile kontrol et, sonra çalıştığın uygulamaya sürükle. Görsellerle korumasız PDF’leri [tek bir PDF’ye](Docs/Showcase/cards/pdf-paketi.md) dönüştür veya bir görselden [beş renkli bir palet](Docs/Showcase/cards/palet.md) çıkar.
- **[Ortak Saat](Docs/Showcase/cards/ortak-saat.md) · macOS** — İki şehrin çalışma saatlerini karşılaştır. Şeridi sürükle ve seçtiğin anı iki şehrin saatiyle birlikte kopyala.
- **[Metin Merceği](Docs/Showcase/cards/metin-mercegi.md) · macOS** — Yerel bir görseldeki veya kopyalamaya izin veren bir PDF’deki metni incele. Sayfanın tamamını ya da inceleme penceresinde seçtiğin bölümü kopyala.
- **[Yakınlar](Docs/Showcase/cards/yakinlar.md) · macOS ve Windows** — Mac’te **Çalışıyorum** kartından, Windows’ta **Yakınlar** kartından davet koduyla eşleş. O kişiyle paylaşımı açtığında çalışan sayacın **Çalışıyor**, odak molan **Molada** olarak görünür. Mac’te paylaşım iznini ve gönderim sonucunu her kişi için ayrı görebilirsin.

Yakınlar isteğe bağlıdır. Hesap açmadan çalışır. Durumlar şifrelenerek [ntfy.sh](https://docs.ntfy.sh/privacy/) üzerinden iletilir. Hizmet bağlantı bilgilerini görebilir ve [gönderim sınırları](https://docs.ntfy.sh/publish/#limitations) uygular. Çalışma süren, konu başlıkların ve dosyaların Yakınlar’a gönderilmez. Paylaşım kesilse bile yerel sayacın çalışır.

**Bedirhan Ceylan** · macOS ve Windows

## Platformlar

| | macOS | Windows |
| --- | --- | --- |
| Arayüz | SwiftUI ve AppKit | Java 17 ve Swing |
| Katalog | 12 kategori, 116 görünüm | 41 kart türü, 47 görünüm |
| Çalıştırma | macOS 15+, Apple Silicon ve Intel için tek DMG | Java 17+ ile taşınabilir ZIP veya Windows’ta derlenen çalışma ortamı dahil uygulama |
| Yerleşim | Finder, ⌘ ile seçim, grup taşıma | Explorer, Ctrl ile seçim, grup taşıma |
| Müzik | Apple Music ve Spotify | Windows medya oturumunu destekleyen oynatıcılar |
| Profil ve paylaşım | Yerel profil, Yakınlar ve isteğe bağlı özel sunucu hesabı | Yerel profil ve Yakınlar |

Ağ kullanan kartlar bağlantı gerektirir. Katalog görselleri test verisiyle üretilmiştir. Sürüm bilgisi [Info.plist](Resources/Info.plist) üzerinden yönetilir.

## İlk açılış ve gizlilik

**Yeni sürüm mevcut** düğmesi, GitHub güncelleme kanalı etkin bir pakette daha yeni ve imzası doğrulanmış bir sürüm bulunduğunda çıkar. Tıklayınca Orbit paketi indirir, denetler ve uygulamayı yeniden açar. Çalışan ya da duraklatılmış sayaç varsa kurulum bekler. Eski bir paketten geçişte ilk kanal destekli sürümü elle kurmak gerekir. [Mac ve yayın ayarları](Scripts/PublicUpdate/README.md) · [Windows](Windows/Updates.md)

Her kullanıcı kendi düzeniyle başlar. Mac paketi hesap, dosya listesi, anahtar, cihaz kimliği veya önceki bir kullanıcının çalışma geçmişini içermez. Windows kayıtları oturum açan kullanıcının `%LOCALAPPDATA%\Orbit` klasöründe tutulur. Yeni bir hesapta diğer kullanıcıların kartları yüklenmez. Güncelleme mevcut kullanıcının kayıtlarını korur.

- Sistem kartları ölçümleri çalıştıkları cihazdan alır. Katalogda görülen aygıtlar yalnızca tasarım önizlemesidir.
- Finder ve Explorer simge koruması ad ve içerik gerektirmez. Ekrandaki yerleşim için sınırlar bellekte işlenir.
- Hava durumu için şehrini seç. Yerel dosya ve proje kartları için ilgili öğeyi kendin bağla. Bağlantı gerektiren özellikler için [veri kaynakları ve izinlere](Docs/Network.md) bak.

## Windows

[![Windows’ta Seçki ve kart ekleme](Docs/Showcase/assets/next/windows.webp)](Docs/Showcase/Windows.md)

**Seçki** altı kartı, **Tümü** 47 görünümü gösterir. **Ders** bölümünde **Yakınlar** ve **Çalışma ritmi**’ni bulabilirsin. Eşleşme ekranını karttan, sistem tepsisinden veya **Arkadaşlar** menüsünden aç.

Taşınabilir arşivi bir klasöre çıkar ve **Orbit.cmd** dosyasını çalıştır. Java 17 veya daha yenisi gerekir. Windows’ta tam JDK ile PowerShell üzerinden `./Windows/build.ps1` çalıştırıldığında `dist/Orbit-Windows.zip` içine çalışma ortamı da eklenir. macOS’ta `bash Windows/portable.sh` ile Java testlerini çalıştırıp `dist/Orbit-Windows-Portable.zip` oluşturabilirsin. [Paketler ve desteklenen işlevler](Windows/README.md)

## macOS

Yerel derleme için `bash Scripts/build.sh` çalıştır. `dist/Orbit.dmg` dosyasını açıp Orbit’i Applications klasörüne sürükle, imajı çıkar ve Uygulamalar’dan aç. Developer ID imzası ve notarization bulunmadığından başka bir Mac’te Gatekeeper açılışı engelleyebilir.

## Kartlarla çalışma

- **[İlk açılışta](Docs/Showcase/Baslangic.md)** **Bu Mac’te başla** ile çevrimdışı devam edebilirsin. **Hesapla devam et** seçeneğinde [bu Mac’te hesap oluşturabilir](Docs/Accounts.md#ilk-giriş) veya özel sunucu hesabını kullanabilirsin. Korumalı düzenler kendi giriş koşullarıyla açılır. Kayıtların aynı macOS kullanıcısının `~/Library/Application Support/KiyiDesktop/` klasöründe kalır.
- **Kart eklerken** tek kart için **+** düğmesini kullan. [Dört kartı birlikte](Docs/Showcase/Baslangic.md#duzen) eklerken onaydan önce veya yeterli yer yokken düzen değişmez. Ders Odak’ta 25/5 ya da 50/10 turu seçebilir veya kendi süreni yazabilirsin. Turu masaüstünde kendin başlatırsın.
- **[Katalogda](Docs/Showcase/Katalog.md)** ⌘F ile 116 kart arasında Türkçe veya İngilizce ara. Kategorilerde her tasarımı kendi önizlemesiyle görürsün. **Saat ve sayaç** bölümünde **Pomodoro**’yu, **Geliştirme** bölümünde **AI kullanım sınırları**’nı bulabilirsin. Sık kullandığın kartın yıldızına basarak onu **Favoriler**’e ekle.
- **Widget yerleştirmek** için kartın adını veya önizlemesini tutup masaüstüne bırak. **Konum seç** ile de taşıyıp tıklayabilirsin. Esc iptal eder. Masaüstündeki karta kısa tıkla veya taşımak için sürükle. Sürgü ve metin alanlarında taşıma için ⌥ tuşunu basılı tut. Sağ tıkla içeriği düzenle veya konumu kilitle. **Müzik sahnesi**’nin üst çubuğu modeli döndürür. **Mac’im** kartının altındaki çubuk kapak açısını değiştirir.
- **Birden fazla kartı taşı**. Boş masaüstünde dikdörtgen çiz veya ⌘ basılıyken kartları tıkla. Seçimden bir kartı sürükle. Kilitli kartlar yerinde kalır. Finder’ın seçim hareketi algılanmıyorsa menüden **Masaüstünü düzenle**’yi seç.
- **Konumu koru**. Dosya taşırken kartlar yerinde kalır. Üstü kapanan simgeye erişmek için karta sağ tıkla. Mac’te **Dosyalara erişmek için tümünü gizle** veya kilidi açık kartta **Çakışmayı gider**, Windows’ta **Alttaki dosyalara eriş (15 sn)** seçeneğini kullan.
- **Boş konum bulma** kart eklerken ve sürüklerken çalışır. Kartlar arasında 6 puan, simgelerle etiketlerinin çevresinde 16 puan bırakılır. Mac’te **Ayarlar → Yerleşim → Finder’a izin ver** ile simge korumasını aç. **Dosyalar taşındığında widget’ları otomatik kaydır** ayrı bir tercihtir ve varsayılan olarak kapalıdır. [Taşıma, simge koruması ve sınırlar](Docs/Placement.md)
- **Timer** için [kare ya da geniş](Docs/Previews/Window-Timer-Pair.png) görünümü seç. `90` yazarak 90 dakika ayarla. `26:20` de geçerli. Ses, çalma süresi ve etiket her kartta ayrıdır. Uyku ve yeniden açılışta kalan süre bitiş tarihinden hesaplanır. Mac uyurken veya Orbit kapalıyken ses çalmaz. [Sayaçlar ve alarm sınırları](Docs/Focus.md)
- **Ders Odak** ile konuyu kaydet. **Günlük çalışma** ekranında gün ve konu toplamlarını, önceki turları ve düzenlemeleri gör. **Çalışıyorum** kartı mevcut sayaçları izler. **Yakınlar ve hesap…** menüsünden [hesapsız eşleşmeyi](Docs/Showcase/cards/yakinlar.md) veya [özel sunucu hesabını](Docs/Accounts.md) seçebilirsin. Paylaşımı ayrıca açman gerekir.
- **Gerçek veriler** için masaüstündeki kartta **Bağlan** veya katalogda **… → Bağlantılar…** seç. Şehir adına göre ara. Now Playing’de Müzik ya da Spotify’ı seç. Süresi bilinen bir parçada çubuğa tıkla veya sürükle. Spotify için çevrimiçi kapaklar ayrı bir tercihtir. Katalogdaki önizlemeler gerçek hesap bilgisi göstermez.
- **Dock ve menü çubuğu** için kataloğu aç, sarı düğme veya ⌘M ile küçült. Menü çubuğundaki yörünge simgesi kataloğu geri getirir. Katalog küçültülmemişken simge Hızlı erişim’i açar. Sağ tıkla uygulama menüsüne ulaş.

## Rehberler

[27 ana kart, 73 araç ve 16 Seçki görünümü](Docs/Catalog.md) aynı işlevin farklı görünümlerini içerebilir. Ders Masam, Yaşayan Masa modu ve eski dosya tabanlı token sayacı kaldırıldı. Bu kartları içeren bir düzen ilk kez kaydedilmeden önce `layout.json.pre-4-1` yedeği alınır.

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

---

© 2026 Bedirhan Ceylan. All rights reserved.
