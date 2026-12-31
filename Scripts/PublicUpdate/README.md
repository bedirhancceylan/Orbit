# Orbit Mac güncellemeleri

Orbit açıldığında ve saatte bir GitHub Releases kanalını denetler. Menüden elle de denetlenebilir. Yeni sürüm bildirimi yalnızca imzası doğrulanmış, kurulu sürümden daha yüksek build numaralı paketler için çıkar. Kullanıcı güncellemeyi seçtiğinde Orbit o anki en yeni sürümü bir kez daha sorar, arşivi indirir, doğrular ve yeniden başlar. Açılan yeni sürüm, kurulan sürümü derleme numarasıyla küçük bir kartta bildirir. Kurulum tamamlanamazsa katalog açılır ve nedeni yazar. Tek başına bir main push işlemi yayın oluşturmaz.

## Bildirim ve yenilikler

Yeni sürüm bulunduğunda ekranın sağ üstünde **Yenilikler** ve **Şimdi Güncelle** düğmeleri olan bir kart açılır. Kart klavyeyi almaz. Odak sayacı çalışırken, düzenleme açıkken ya da son 24 saatte **Daha sonra** seçildiyse açılmaz. Teklif bu sürede menüde ve katalogda durur.

Yenilik satırları [ReleaseNews.swift](../../Sources/Desk/Desktop/ReleaseNews.swift) dosyasında tutulur, her satır `Türkçe | English` biçimindedir. Kullanıcının fark edeceği bir değişiklikte en üste bir satır ekle ve aynı satırı [ReleaseNews.java](../../Windows/src/orbit/ReleaseNews.java) dosyasına yaz. `News.sh` iki listenin eşitliğini denetler ve satırları yayın sayfasına koyar. Orbit bu sayfayı yalnızca kullanıcı **Yenilikler**’i açtığında okur, metin olarak gösterir ve kurulu sürümün bildiği satırları listelemez.

## GitHub ile teslim

[Orbit signed releases](../../.github/workflows/orbit-release.yml) iş akışı, bu deponun `main` dalında uygulama veya paketleme kodu değiştiğinde çalışır. [Son çalıştırmaları](https://github.com/bedirhancceylan/Orbit/actions/workflows/orbit-release.yml) ve [yayınlanan paketleri](https://github.com/bedirhancceylan/Orbit/releases/latest) GitHub üzerinden inceleyebilirsin. `Scripts/Packaging` altındaki örnek dosya çalıştırılmaz.

Eski sürümler yeni kanalı kendiliğinden edinemez. Bu sürümlerden geçişte ilk imzalı kanal paketini elle kur. Sonraki sürümleri Orbit içinden yükleyebilirsin.

### Kanalı yeni bir ortamda yapılandırma

1. Aynı Ed25519 anahtar çiftini iki platform için kullan. Depo değişkeni `ORBIT_UPDATE_PUBLIC_KEY` açık anahtarın Base64 karşılığıdır. `orbit-release` ortamının korumalı `ORBIT_UPDATE_SIGNING_KEY` sırrına 32 ham özel anahtar baytının Base64 karşılığını koy. Anahtarı repoya, pakete ya da günlüğe ekleme. Ortamı yalnızca güvenilir `main` sürümlerine aç.
2. Depo değişkeni `ORBIT_RELEASE_ENABLED` değerini ancak kararlı yayınları etkinleştirirken `true` yap. Kod veya paketleme değiştiğinde, aynı çalıştırma numarasından iki platform için artan bir build üretilir. Windows ve Mac doğrulaması, imzalama ve güncel commit kontrolü başarılı olursa beş dosya tek bir GitHub Release olarak yayımlanır. Eski bir çalıştırma en son sürümün yerini alamaz.
3. Mac ve [Windows](../../Windows/Updates.md) için kullanıcının ilk kurduğu pakette açık anahtar yer almalı. Mac uygulama imzası varsayılan olarak ad hoc. Bu iş akışı Developer ID, Apple notarization veya Windows Authenticode sağlamaz. Manifest imzası dağıtıma ait platform imzalarından bağımsızdır.

## Mac paketi

`Scripts/build.sh` imzalama öncesinde `Scripts/PublicUpdate/Embed.sh` çalıştırır. `ORBIT_BUILD_NUMBER` yayın numarasını ve isteğe bağlı `ORBIT_MAC_IDENTITY` uygulama imzasını belirler. Açık anahtar 32 ham Ed25519 baytının standart Base64 gösterimidir. Anahtar boşsa yardımcılara ve ağ isteğine gerek kalmaz. Geçersiz bir değer paketlemeyi durdurur. Anahtar etkinse aşağıdaki dosyalar pakete eklenir.

- Info.plist dosyasına OrbitUpdatePublicKey dizesi yazılır.
- Contents/Helpers/OrbitRelease ve Contents/Helpers/OrbitBusy iki mimari için ayrı ayrı derlenir ve imzalanır.
- Paket doğrulaması bu iki yardımcıyı yalnızca anahtarlı pakette kabul eder. Geliştirici işareti taşıyan veya yerel geliştirici güncellemesi etkin bir kopyada genel kanal devre dışı kalır.

## Yayın sözleşmesi

Build numarası B için etiket tam olarak `orbit-mac-B` olmalı. Mac için iki dosya gerekir.

- `Orbit-macOS.json` içinde Base64 kodlu iki dize bulunur. `payload` kodu çözüldüğünde çıkan baytların Ed25519 imzası `signature` alanındadır. İmza kurulu uygulamadaki sabit açık anahtarla doğrulandıktan sonra içerik okunur.
- UTF-8 JSON içeriğinde `schema` 1, `product` "local.kiyi.desktop", `build` pozitif tam sayı B, `version` CFBundleShortVersionString ile aynı sürüm, son bölümü B olur, örneğin 4.4.126, `archive` "Orbit-macOS.zip", `byteCount` arşivin bayt cinsinden uzunluğu ve `sha256` 64 küçük harfli onaltılık karakterdir. Adres ve komutlar bu dosyadan alınmaz.
- `Orbit-macOS.zip` yalnızca imzalı universal Orbit.app içerir. Yükleyici boyutu, SHA256 özetini, imzayı, paket kimliğini, sürümü ve açık anahtarı yeniden doğrular. CFBundleVersion kesinlikle artmalıdır. İçerik için üst sınır 16 KiB, arşiv için 192 MiB.
- [GitHub’ın en son yayın bağlantısı](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases) biçimindeki sabit adres `https://github.com/bedirhancceylan/Orbit/releases/latest/download/Orbit-macOS.json`. Arşiv adresi `https://github.com/bedirhancceylan/Orbit/releases/download/orbit-mac-B/Orbit-macOS.zip`. Yalnızca bu deponun yayın yollarına ve GitHub'ın `release-assets.githubusercontent.com` dağıtım adresine HTTPS yönlendirmeleri kabul edilir.

Özel anahtarı korumalı, çevrimdışı bir yerde tut. Depo dışında saklanan 32 ham özel anahtar baytını standart girdiden `Scripts/PublicUpdate/Prepare.sh /path/to/Orbit.app /path/to/new-output-directory` komutuna ver. Araç açık anahtar eşleşmesini denetler, dosyaları hazırlar ve etiketi yazdırır. Anahtar üretmez, GitHub'a bağlanmaz ve yayın yapmaz.

Elle yayın yaparken bu iki dosyayı DMG ve Windows çiftiyle aynı kararlı yayına ekle. Dağıtımda Apple imzası ve notarization işlemlerini ayrıca tamamla. Kullanıcılar ilk kurulumda açık anahtar içeren güvenilir bir pakete ihtiyaç duyar. Anahtar değişimi ayrıca güvenilir bir dağıtım gerektirir.

## Kurulum ve yerel denetim

Kullanıcının sahibi olduğu standart Orbit.app, /Applications veya ~/Applications altında olmalı ve üst klasöre yazma erişimi bulunmalı. Yükleyici ayrıcalık yükseltmez ve Mac parolası istemez. İsteklere hesap, widget, oturum veya cihaz kimliği eklenmez.

Çalışan ve duraklatılmış sayaçlar bitiş zamanlarıyla kaydedildiği için güncellemeyi engellemez, yeni sürümde kaldığı yerden sürer. Kaydedilmemiş değişiklik, açık düzenleme, çalan alarm ya da başka kurulum varsa güncelleme nedeniyle birlikte ertelenir. Kişisel geliştirici güncellemesi arka planda çalıştığı için sayaçları beklemeye devam eder. Orbit yalnızca olağan çıkışı kabul ederse paketler atomik biçimde değiştirilir. Yükleyici paketleri Orbit açıkken bir kez değiştirip geri alarak macOS’un buna izin verdiğini sınar. İzin yoksa Orbit kapanmaz ve hangi ayarın açılacağını yazar. Yeni sürüm masaüstünü kurup üç saniye ayakta kalınca bunu bildirir, eski paket ancak bundan sonra veya on beş saniyelik izlemenin sonunda silinir. Son kontrol başarısız olduğunda veya yeni sürüm iki kez açılır açılmaz kapandığında eski pakete geri dönülür. Orbit’in kapanıp kapanmadığını çekirdek söyler, çünkü macOS 27’de `NSRunningApplication.isTerminated` alt süreç olarak çalışan yükleyicide kapanıştan sonra da değişmiyor. Son denemenin adımları `~/Library/Logs/Orbit-Update.log` dosyasındadır, içinde yalnızca saat, derleme numarası ve hata nedeni bulunur. Geri dönüş tamamlanamazsa kurtarma klasörü korunur.

Ad hoc imza her derlemede değişir. macOS bu yüzden eski derlemenin kaydettiği Anahtar Zinciri kaydını yeni derlemeye ancak Mac parolasıyla verir. Orbit açılışta bu pencereyi hiç açtırmaz. **Beni hatırla** seçimi Anahtar Zinciri yerine yerel profilde, bu Mac’e ve kullanıcıya bağlı bir işaretle tutulur. Özel sunucu oturumu okunamazsa kart yeniden giriş ister. `Orbit update rehearsal` iş akışı eski bir sürümü geçici bir Mac’te uygulamanın içinden günceller ve parola penceresi çıkıp çıkmadığını denetler.

`Scripts/QA/PublicUpdate.sh` geçici anahtar ve sahte paketlerle çevrimdışı çalışır. `.github/update/helper.sh` 115, 125 ve bu sürümün gerçek yükleyicisini geçici bir Mac’te yavaş açılan, çöken veya macOS’un değiştirmediği uygulamalarla sınar. Menü ve oturum testleri için `swift test --build-system native --filter 'PublicUpdateTests|DeveloperHandoffTests'` komutunu kullan.
