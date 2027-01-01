# Orbit’i Mac’e kurma

1. Mevcut bir sürümü güncelliyorsan önce **Orbit → Orbit’ten Çık** ile uygulamayı kapat. [GitHub Releases’tan Orbit.dmg dosyasını indir](https://github.com/bedirhancceylan/Orbit/releases/latest/download/Orbit.dmg) ve çift tıkla. Pencere açılmazsa Finder’da Konumlar altındaki **Orbit** diskini seç.
2. Soldaki **Orbit** uygulamasını sağdaki **Applications** klasörünün üzerine sürükle. Mevcut kurulum için Finder sorarsa **Değiştir** seçeneğini kullan. Kopyalama bitene kadar bekle. Mac bu klasöre yazma yetkisi isterse yalnızca kendi hesabına kurmak için Finder’da ana klasöründeki `~/Applications` klasörünü seçebilirsin.
3. Finder’da Orbit diskinin yanındaki çıkar simgesine bas. Uygulamalar klasöründeki **Orbit**’i aç. Disk imajını tekrar açman gerekmez.

**Yerel inceleme sürümü.** Apple Silicon ve Intel için macOS 15+ hedeflenir. Yerel uygulama ad hoc imzalıdır. DMG için Developer ID imzası ve Apple notarization işlemi yapılmaz. Başka bir Mac’e indirildiğinde Gatekeeper açılışı engelleyebilir. Genel dağıtım için [Apple’ın paketleme kılavuzu](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution) ve [notarization adımları](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) izlenmelidir.

Güncelleme desteği bulunan bir GitHub sürümünde Orbit menüsünden **Güncellemeleri denetle…** seçeneğini kullanabilirsin. Katalogdaki **Yeni sürüm mevcut** düğmesi aynı işi yapar. Yeni sürüm çıktığında ekranın köşesinde de bir bildirim açılır, **Yenilikler** değişiklikleri listeler ve **Daha sonra** bildirimi bir gün erteler. Orbit en yeni sürümü indirir, doğrular, yeniden başlar ve kurulan sürümü derleme numarasıyla bildirir. Mac parolan istenmez. Çalışan veya duraklatılmış sayaçlar kaldığı yerden sürer.

## İlk açılış ve kayıtlar

- Yeni ve boş bir profilde **Bu Mac’te başla** ile hesapsız çalışabilirsin. **Hesapla devam et** ile yerel hesap oluşturabilir veya davetle arkadaş sunucuna katılabilirsin. Önceden Orbit kullanıyorsan ve düzenine bağlı bir hesap yoksa kayıtlı düzen doğrudan açılır. [Giriş ve arkadaşlar](Accounts.md) rehberinde hesap türlerinin farklarını bulabilirsin.
- Uygulama dosyaları ile kişisel kayıtlar ayrı konumlardadır. Her macOS kullanıcısı kendi `~/Library/Application Support/KiyiDesktop/` klasörünü kullanır. `layout.json` kartları, profilleri ve çalışma geçmişini saklar. Yeni hesap bilgileri `account.json` dosyasına yazılır. Oturum anahtarları Anahtar Zinciri’nde tutulur.
- [Kaldırılan kartları](Catalog.md) içeren eski bir düzen ilk kaydedildiğinde özgün dosya `layout.json.pre-4-1` adıyla korunur. Aynı adla başka bir kopya varsa ona dokunulmaz, yenisi `layout.json.pre-4-1-2` gibi bir adla yanına yazılır. Uygulamayı yenilerken kişisel kayıt klasörünü silme.
- Düzen dosyasını başka bir program veya ikinci bir Orbit değiştirirse katalogda **Düzeni seç…** düğmesi çıkar. Ekrandaki düzenle veya dosyadaki düzenle devam edersin. Seçmediğin düzen `layout.json.conflict` adlı bir kopyada kalır.
- Orbit düzende okuyamadığı bir favori, görünüm veya çalışma aralığı bulursa yalnızca onu ayırır ve masanın geri kalanını açar. Özgün dosya `layout.json.unread` adıyla korunur. Dosyanın tümü okunamıyorsa katalogda **Yedeği incele…** düğmesi çıkar. `layout.json.last-good` son kayıttan önceki düzendir. **Bu yedeği kullan…** ile ona dönebilirsin. Okunamayan dosya da aynı adla saklanır.
- Daha eski bir Orbit’e dönersen o sürümün tanımadığı ayarlar yeni kayıtlarda yer almaz. Düzeni kaydeden sürüm dosyaya yazılır. Eski sürüm ilk kayıttan önce özgün dosyayı `layout.json.newer` adıyla saklar. Bu koruma, dönülen sürüm bu özelliği içeriyorsa çalışır.

## Yerel derleme

Proje kökünde Xcode komut satırı araçlarıyla çalıştır.

```sh
Scripts/build.sh --stage
Scripts/verify.sh --stage
```

Bu iki komut `.build/Staged` içinde `Orbit.app`, `Orbit.dmg` ve `SHA256SUMS` üretip denetler. `--stage` olmadan aynı işlemler `dist` klasörünü kullanır. Betikler kurulumu başlatmaz ve Finder tercihlerini değiştirmez.

`ORBIT_SERVICE_URL` isteğe bağlıdır. Hesap ve arkadaş işlevlerini gerçek bir sunucuya bağlamak için dağıtıcı, derleme sırasında ortam değişkenine kendi HTTPS adresini verir. Adres DNS adı ve isteğe bağlı port içerebilir. Yol, sorgu, kullanıcı bilgisi veya gizli anahtar içeremez. Doğrulanan adres yalnızca derlenen uygulamanın `Info.plist` dosyasındaki `OrbitServiceURL` alanına yazılır. Adres herkese açıktır. Betik bu sunucuya bağlanmaz veya bir sunucu kurmaz.

## Kurulu sürüme dokunmadan test etme

```sh
Scripts/lifecycle.sh --stage
```

Bu komut `.build/Staged/Orbit.app` dosyasının geçici bir kopyasını ayrı bir test kimliğiyle imzalar. `--stage` olmadan `dist/Orbit.app` kopyalanır. Test, ağ erişimi kapalı ayrı kullanıcı dizinlerinde ilk açılışı, giriş yapmadan çıkışı ve 24 kartlı yapay bir düzenin iki açılış boyunca korunmasını denetler. Uygulamalar’daki Orbit’e çıkış komutu göndermez. Grafik oturumu ve macOS’un `sandbox-exec` aracı gerekir.

## Güncelleme eski sürüme dönüyorsa

4.4.0 adlı sürümlerin güncelleyicisi macOS 27’de Orbit’in kapandığını fark edemiyor. On beş saniye bekliyor, hiçbir şeyi değiştirmeden eski sürümü yeniden açıyor. Bu düzeltme yeni sürümün içinde olduğu için bir kez elle kurmak gerekiyor.

1. Orbit menüsünden Orbit’ten çık.
2. [Orbit.dmg](https://github.com/bedirhancceylan/Orbit/releases/latest/download/Orbit.dmg) dosyasını indirip aç.
3. Orbit’i **Applications** klasörüne sürükle ve **Değiştir**’i seç.
4. Orbit’i Applications klasöründen aç. macOS doğrulayamadığını söylerse **Sistem Ayarları → Gizlilik ve Güvenlik** bölümünün altında Orbit için **Yine de Aç**’ı seç. Paket Apple tarafından onaylı olmadığı için bu soru ilk açılışta gelebilir.

Kartların, ayarların, sayaçların ve çalışma geçmişin uygulamanın içinde değil kullanıcı klasöründe durur, bu yüzden yerinde kalır. Sonraki sürümler Orbit’in içinden kurulur. macOS buna izin vermezse Orbit açık kalır ve hangi ayarın gerektiğini yazar.

## Projeden güncelleme

Bilgisayarında `/Applications/Orbit.app` zaten kuruluysa, Finder ile kopyalama yerine proje kökünden aşağıdaki komutu kullanabilirsin.

```sh
Scripts/update.sh
```

Bu komut kurulu uygulamayı değiştirir. Önce paketi doğrular, sonra yalnızca `/Applications/Orbit.app` konumundaki mevcut kopyayı atomik olarak yeniler. Orbit açıksa normal çıkış ister ve işlem bitince yeniden açar. Kapalıysa kapalı bırakır. Kaynak koddan yeniden derleyerek güncellemek için `Scripts/update.sh --build` kullanabilirsin. İlk kurulum veya `~/Applications` altına yapılan kurulum için Finder adımlarını izle.

## Pakette neler var?

- Diskin kökünde uygulama ve bu Mac’in `/Applications` klasörüne giden bağlantı görünür. Türkçe yönerge ayrıca uygulama paketinin `Contents/Resources/Beni Oku.txt` dosyasındadır.
- Kurulum arka planı iki çözünürlükte AppKit ile çizilir. 640 × 460 pt pencere, ikon konumları ve arka plan başvuruları yalnızca oluşturulan diskin [Finder metadata dosyasına](https://metacpan.org/dist/Mac-Finder-DSStore/view/DSStoreFormat.pod) yazılır. Finder’ın pencereyi otomatik açması ve görünümü uygulaması macOS sürümüne ve kullanıcının tercihlerine bağlıdır.
- Uygulama paketine yerel kullanıcı profilleri, veriler veya izinler eklenmez. İzinler ve harici servis bağlantıları her macOS hesabında ayrıca seçilir.
- Doğrulama, SHA-256 özetlerini, iki mimariyi, uygulamanın imzasını, sıkıştırılmış diski ve içindeki kopyayı kontrol eder. Diski ayrı bir geçici konuma salt okunur bağlar, ikon koordinatlarını ve arka plan kayıtlarının bu diskteki TIFF’e çözümlendiğini doğrular, ardından çıkarır. Bu kontroller farklı Mac’lerdeki görsel ve işlevsel kabul testlerinden bağımsızdır.
