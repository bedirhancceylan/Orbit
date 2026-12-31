# Orbit’te hesap ve arkadaşlar

## Hesap açmadan durum paylaşma

Mac’te **Yakınlar ve hesap…** menüsünü veya **Çalışıyorum** kartını, Windows’ta **Yakınlar** kartını aç. [Yakınlar’da eşleşmek](Showcase/cards/yakinlar.md) için davet kodunu yalnızca seçtiğin kişiye gönder. Eşleşme sonrasında paylaşım iki tarafta da kapalıdır. Mac’te **Çalışıyorum** kartının en altındaki satır kaç kişiye izin verdiğini gösterir. [Giden ve gelen durumları](Showcase/cards/yakinlar.md#kiminle-paylaşacağını-seç) görmek veya bir kişinin iznini değiştirmek için bu satıra veya kişinin adına tıkla. Durum iletileri şifrelenerek [ntfy.sh üzerinden](Network.md) gönderilir. Günlük toplamın, konuların ve dosyaların cihazında kalır.

Mac’te **Özel sunucu ve hesap** ayrı bir seçenektir. Bu hesapla paylaşırsan onayladığın sunucu arkadaşların günlük toplamını da görür. Yakınlar’daki kişiler ve tercihler özel hesaba aktarılmaz.

## İlk giriş

[Karşılama](Showcase/Baslangic.md) yalnızca yeni ve boş bir Mac profilinde açılır. **Bu Mac’te başla** hesabı veya daveti olmayan kullanıcıyı çevrimdışı Seçki’ye götürür. Kart örnekleri izin istemez, sunucuya bağlanmaz ve sayaç başlatmaz. **Hesapla devam et** aşağıdaki kayıt ve davet seçeneklerini açar.

Mevcut hesap doğrulaması ve Mac kimliğiyle çevrimdışı açma koşulları korunur. Orbit, korumalı bir profili tanıdıktan sonra aynı klasörde kimlik bilgisi içermeyen `.orbit-account-required` dosyasını tutar. Hesap kaydı bozuksa, bu işarete rağmen bulunamıyorsa veya çalışma alanında yalnızca yedek kalmışsa yeni bir yerel başlangıç önerilmez. Dosyaları silmeden önce özgün profilin yedeğini kontrol et.

İlk sürümlerden kalan hesapsız düzenler aynı macOS kullanıcısıyla açılır. Bu sürümden önce hesabı ve tüm koruma izleri silinmiş bir düzeni eski bir hesapsız düzenden ayırt etmek mümkün değildir.

### Bu Mac’te hesap oluştur

1. **Hesapla devam et** seçeneğini aç. Adını, soyadını ve e-posta adresini gir. Yerel hesap için e-posta gönderilmez ve adres sahipliği doğrulanmaz.
2. Parolanı iki alana da yaz. Parola en az 15 karakter olmalı ve 512 baytı geçmemeli. Alanlar eşleşmezse **Parola tekrarı** alanını düzelt. **Geri** ile karşılama ekranına dönersen iki parola alanı da temizlenir.
3. **Bu Mac’te oturumumu açık tut** seçimini kontrol et. Bu seçenek macOS Keychain kullanır. Seçimi kaldırırsan Orbit’i bir sonraki açışında yeniden giriş yapman gerekir.
4. **Hesap oluştur ve başla** düğmesine bas. Hesabın ve çalışmaların bu Mac’te saklanır.

### Yerel parolayı yenile

**Bu Mac’e giriş → Parolamı unuttum** yolunu izle. Yeni parolanı iki kez girip **Parolayı yenile** düğmesine bas. Mac’in kimlik doğrulamasını tamamlayana kadar eski parolan geçerli kalır. **Girişe dön** ile yeni parolayı kaydetmeden geri dönebilirsin.

<img src="Showcase/assets/screens/yerel-parola.webp" width="425" alt="Yerel parolayı yenile ekranında Mac doğrulaması açıklaması, yeni parola alanları ve Girişe dön düğmesi">

*macOS · Örnek hesapla çizilmiş parola yenileme formu.*

### Özel sunucu hesabı

- **Bir Orbit sunucusuna katılmak için** **Hesapla devam et → Özel sunucu hesabım var** yolunu izle. Sunucu sahibi bir HTTPS adresi ve davet kodu verdiyse aşağıdaki adımları uygula. Mevcut hesapta **Giriş yap** ile devam et.
- **Daha önce yerel hesap açtıysan** **Yakınlar ve hesap… → Özel sunucu ve hesap** yolunu kullan. Yerel hesabın otomatik olarak sunucuya taşınmaz. Ayrı bir parola kullan.

İlk girişte sunucuyu seçersen bu düzeni o sunucu ve hesapla açabilirsin. Sunucuya erişilemiyorsa veya oturumun yoksa **Mac kimliğini doğrula ve çevrimdışı aç** ile yalnızca bu cihazdaki düzene girebilirsin. Bu işlem sunucuda oturum açmaz ve paylaşımı etkinleştirmez. Sunucuya erişimin sürekli olmayacaksa önce yerel hesap oluşturup arkadaş sunucusuna ayarlardan bağlan. Bir arkadaş sunucusuna yalnızca sahibine güveniyorsan giriş yap. Sunucuya ilettiğin hesap bilgilerini sunucu yöneticisi işler.

## Davetle kayıt ve parola yenileme

Özel sunucu hesabını açtığında çalışma durumun kendiliğinden paylaşılmaz. **Giriş yap** ile mevcut hesabına girebilir, davetin varsa **Hesap oluştur** seçeneğine geçebilirsin. Adresi kendin girdiysen **Sunucuyu değiştir** ile başka bir sunucu seçebilirsin.

<img src="Showcase/assets/screens/ozel-hesap.webp" width="425" alt="Özel sunucu hesabında giriş ve hesap oluşturma seçenekleriyle paylaşım için ayrıca izin gerektiğini belirten açıklama">

*macOS · Davetle kayıt sunan örnek bir sunucunun giriş formu.*

1. Sunucunun HTTPS adresini yapıştır ve **Bağla** düğmesine bas. Yalnızca sunucunun desteklediği giriş yöntemleri görünür. Orbit’in özel sunucu seçeneği Google veya e-posta gönderim hizmeti gerektirmez.
2. **Hesap oluştur** seçeneğinde adını, soyadını ve davet edilen e-posta adresini yaz. En az 15 karakterlik parolanı iki alana da gir. Ad ve soyadın aradaki boşlukla birlikte en fazla 48 karakter olabilir.
3. Sunucu sahibinin verdiği **davet kodunu** yapıştır. Bu kod 32 karakterlidir, tek kullanımlıktır ve 24 saat geçerlidir. E-posta adresi veya kod yanlışsa yeni bir davet iste. Aynı adres için yeni davet önceki kodu geçersiz kılar.
4. Daha sonra parolanı unutursan **Parolamı unuttum** düğmesine bas. Sunucu sahibinden kimliğini doğruladıktan sonra **sıfırlama kodu** iste. Bu kod 15 dakika geçerlidir. Yeni parolan onaylanınca o hesabın diğer açık oturumları kapanır. Arkadaşların korunur.

Davet kodunu veya parola sıfırlama kodunu başka birine verme. İkisi de hesap erişimi sağlar. Arkadaş eklemek için kullanılan kod bunlardan farklıdır.

## Arkadaş ekleme

1. **Arkadaşlar → Kodu kopyala** düğmesine bas. Bu 12 karakterli kodu arkadaşına gönder. Arkadaşın da aynı Orbit sunucusuna giriş yapmış olmalı.
2. Arkadaşın **Arkadaş ekle** alanına kodunu yapıştırıp **İstek gönder** düğmesine basar. Kodda büyük veya küçük harf, boşluk ve kısa çizgi kullanılabilir.
3. **Gelen istekler** altında kişinin adını kontrol edip **Kabul et** veya **Reddet** seç. Gönderilen istekler geri alınabilir. Arkadaşlığını bitirmek için **Çıkar** düğmesini kullan.
4. Çalışmalarını göstermek istersen **Durumumu ve bugünkü süremi paylaş** seçimini ayrıca onayla. Her kişi kendi paylaşımını açar. Arkadaş eklemek kendiliğinden paylaşımı başlatmaz.

Arkadaşının paylaştığı günlük toplamı Orbit’in dilinde görürsün. Örneğin 61 dakikalık çalışması Türkçede **1 sa 1 dk**, İngilizcede **1 h 1 min** olarak gösterilir.

**Ders → Çalışıyorum** kartı mevcut sayaçları izler. Timer, kum saati ve kronometre çalışırken, Ders Odak ve Pomodoro’nun odak aşamalarında **Çalışıyor** durumu görünür. Mola sırasında başka bir çalışma sayacı çalışmıyorsa **Molada** görünür. Duraklatma, mola ve uyku bugünkü net süreye eklenmez. Aynı anda birden fazla sayaç çalıştığında çakışan süreler bir kez sayılır. Karttaki **Bugün · Tüm sayaçlar** ile **Günlük çalışma** ekranındaki konu dökümü bu nedenle farklı olabilir. Ayrıntılı konu geçmişini Ders Odak tutar.

Paylaşım kapalıysa, Mac kilitliyse, uyuyorsa veya Orbit kapalıysa arkadaşların **Dışarıda** görür. Bu durum konum bilgisi içermez. Uygulama açıkken gelen istekler ve durum değişiklikleri için macOS bildirimlerine izin verebilirsin.

## Kendi özel sunucunu çalıştırma

Sadece **sunucuyu çalıştıracak Mac** için Node.js 24 veya daha yeni bir sürüm gerekir. Arkadaşlarının Mac’lerinde Orbit yeterlidir. Bu projedeki [Server klasörünü](../Server/) dosyalarıyla birlikte sakla. DMG’yi açmak veya Orbit’i kurmak sunucuyu başlatmaz. Sunucu sahibinin Mac’i açık ve erişilebilir olmalıdır.

### 1. Sunucuyu başlat

[Orbit.command](../Server/Orbit.command) dosyasına Finder’da çift tıkla. Terminal menüsünde **1** yaz ve Return’a bas. Başarıyla başladıysa `Orbit · 127.0.0.1:8075` görünür. Bu pencereyi açık tut. Durdurmak için Control + C kullan. Sonraki açılışta aynı menüden tekrar **1** seç.

Menü kurulu Node.js’i bulur. Paket kurmaz, giriş öğesi eklemez veya ağ ayarlarını değiştirmez. Veritabanı ilk başlatmada sunucu sahibinin `~/Library/Application Support/OrbitServer/server.sqlite` dosyasında oluşturulur. Dizin sahibi aynı macOS kullanıcısı olmalıdır. Özel dizin izni `0700`, dosya izni `0600` olmalıdır. Aynı veritabanını tek sunucu işlemiyle çalıştır.

### 2. Özel HTTPS erişimi sağla

Sunucu yalnızca kendi Mac’indeki `http://127.0.0.1:8075` adresinde dinler. Orbit istemcisi **HTTPS** ister. Çıplak IP adresini arkadaşına göndermek veya 8075 portunu internete açmak bu adımı karşılamaz.

- **Tailscale kullanıyorsan** sunucu Mac’i ve arkadaşlarının cihazları erişim izni verilmiş aynı özel ağda olmalı. [Tailscale Personal](https://tailscale.com/pricing?plan=personal) için altı kullanıcı sınırına sunucu sahibi de dahildir. Kullanımdan önce güncel koşulları kontrol et. Kurulu ve etkin Tailscale ile [Serve belgesindeki](https://tailscale.com/docs/reference/tailscale-cli/serve) HTTPS yönlendirmesini kullan. Örneğin ikinci bir Terminal penceresinde `tailscale serve 8075` çalıştırıldığında gösterilen özel HTTPS adresini paylaş. Bu pencereyi de açık tut. Yalnızca güvendiğin kişilere erişim ver. Bu iş için herkese açık Funnel gerekmez.
- **Zaten özel bir HTTPS reverse proxy kullanıyorsan** geçerli TLS sertifikasıyla kök adresi `http://127.0.0.1:8075` hedefine yönlendir. Yalnızca izinli cihazlara erişim ver. Long poll için zaman aşımı en az 35 saniye olsun. İstek gövdelerini, Authorization başlığını, OAuth dönüş sorgularını ve yanıtları kaydetme veya önbelleğe alma.

Orbit’e girdiğin adres yalnızca HTTPS alan adı ve gerekiyorsa port içermeli. Adresin sonuna `/v1`, sayfa yolu veya erişim anahtarı ekleme. Tailscale ve HTTPS yapılandırması Orbit’in dışındadır. Uygulama ve menü bunları kurmaz veya otomatik etkinleştirmez.

### 3. Hesaplar için kod oluştur

Sunucu penceresi açıkken [Orbit.command](../Server/Orbit.command) dosyasına **tekrar** çift tıkla. Her işlem ayrı bir Terminal penceresinde çalışır.

| Seçim | Yapılacak işlem |
| --- | --- |
| **2** | Yeni hesap için davet oluştur. Sunucudaki ilk hesabın için de bu yolu kullan. |
| **3** | Mevcut hesap için parola sıfırlama kodu oluştur. Önce gerçek hesap sahibiyle konuşarak kimliğini doğrula. Ardından `EVET` yaz. |
| **0** | Bu menüden çık. Diğer pencerede açık olan sunucu çalışmaya devam eder. |

E-posta adresini iki kez gir. Yazarken görünmez. Kod yalnızca o Terminal penceresinde gösterilir. Doğru kişiye özel bir kanaldan iletip pencereyi kapat. Sunucu e-posta göndermez. Yanlış kişiye kod verirsen hemen aynı işlem için yeni kod oluşturarak eskisini geçersiz kıl. Sunucu sahibi adresin ilgili kişiye ait olduğunu kontrol etmelidir. Kodların düz metni SQLite’a kaydedilmez.

### Sorun giderme

- **Port dolu** uyarısında mevcut pencereyi kontrol et. Davet oluşturmak için ikinci kez sunucu başlatma. Yeni pencerede **2** seç.
- **Sunucuya bağlanılamıyor** uyarısında önce sunucunun açık olduğunu, ardından özel ağ erişimini ve HTTPS adresini kontrol et. Sunucu kapalıyken yeni giriş, davet kabulü ve arkadaş durumları çalışmaz.
- **Giriş yöntemi yok** uyarısında sunucunun özel davet modunu veya en az bir gerçek giriş sağlayıcısını etkinleştirdiğini doğrula. Yeniden dene.
- **Kod geçersiz** uyarısında arkadaş ve davet kodlarını karıştırmadığından emin ol. En son üretilen kodu, sunucu sahibine verdiğin adresle kullan.

## Saklanan veriler

| Konum | Veri |
| --- | --- |
| Mac | Widget düzeni, ayrıntılı konu geçmişi ve yerel hesap profili. Yerel parola için 16 bayt rastgele salt ve PBKDF2-HMAC-SHA256 ile 600.000 tur sonucunda türetilen doğrulayıcı. |
| macOS Keychain | Cihaza özgü oturum anahtarı. Sunucu oturumu kendi adresine bağlıdır. Keychain kaydı başarısız olduğunda yeniden giriş gerekebilir. |
| Özel SQLite dosyası | Ad ve soyadın birleşik görünümü, e-posta, arkadaş kodu, istekler, ilişkiler, oturum anahtarlarının özetleri ve son geçerlilik tarihleri. Özel sunucu davet ve sıfırlama kodlarının yalnızca özetini, amacını ve geçerliliğini saklar. Parolalı hesaplarda ayrı salt ve scrypt çıktısı, Google hesabında doğrulanmış Google kimliği tutulur. |
| Sunucu belleği | Hız sınırları, bekleyen bağlantılar, paylaşan oturumun canlı durumu ve günlük saniye toplamı. Sunucu yeniden başladığında silinir. |

Sunucuya giriş yaparsan e-posta ve parolan HTTPS üzerinden seçtiğin sunucuya iletilir. Parolayı sunucu açık biçimde saklamaz. Arkadaşların görünen adını ve arkadaş kodunu görür. Onayladığın arkadaşların paylaşım açıkken durumunu ve günlük toplamını görebilir. E-posta, ders adları, ekran, pano, dosyalar ve ayrıntılı oturum listesi arkadaşlara gönderilmez. Günlük süreler cihazın kendi hesaplamasıdır ve cihazlar arasında toplanmaz.

Paylaşım açıkken durum değişikliği hemen iletilir ve 20 saniyede bir güncellenir. İstemci en fazla 22 saniye açık kalan bir long poll bağlantısıyla değişiklikleri izler. Ani bağlantı kaybında son paylaşımın süresi 60 saniyede dolar. Sunucunun 5 saniyelik temizlik çevrimi ve ağ gecikmesi görüntüye yansımayı geciktirebilir. Çevrimdışı çıkışta sunucu oturumunun iptali doğrulanamaz. Sunucu sahibi şifreli disk ve tutarlı SQLite yedeği kullanmalı, erişim ve silme isteklerini yönetmelidir. Uygulama üzerinden hesabı tamamen silme işlevi yoktur.

## Dağıtıcılar için isteğe bağlı sağlayıcılar

[Node.js hizmeti](../Server/main.mjs) ve [sunucu mantığı](../Server/service.mjs) Node.js’in yerleşik SQLite, HTTP ve Crypto modüllerini kullanır. Özel menü `ORBIT_PRIVATE=1` ile çalışır ve harici sağlayıcıları kapatır. Özel davet yapılandırmasında e-posta hizmeti, Google istemci kimliği veya API anahtarı gerekmez.

Özel mod dışında en az bir sağlayıcı tanımlanmalıdır. Seçilen yönteme göre [Google yetkilendirme](https://developers.google.com/identity/protocols/oauth2/web-server) veya [Resend e-posta hizmeti](https://resend.com/docs/api-reference/emails/send-email) ilgili hesap verilerini işler. Bu seçenekler yalnızca ayrı bir dağıtım içindir. Sunucu sırlarını uygulamaya, kaynak dosyalarına, imaja veya komut geçmişine koyma.

| Değişken | Anlamı |
| --- | --- |
| `ORBIT_DB` | Özel dizindeki mutlak SQLite dosya yolu. |
| `PORT` | Varsayılan 8075. Sunucu 127.0.0.1 üzerinde kalır. |
| `PUBLIC_ORIGIN` | Özel mod dışında sunucunun HTTPS kök adresi. Sonunda eğik çizgi veya yol olmamalı. |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Google Web Application OAuth istemci bilgileri. Yetkili dönüş adresi tam olarak `PUBLIC_ORIGIN` ve ardından `/v1/google/return`. |
| `MAIL_FROM`, `RESEND_API_KEY` | Doğrulanmış gönderici ve yalnız sunucuya verilen gönderim yetkisi. |
| `ORBIT_SERVICE_URL` | Orbit’i derlerken önceden bağlanılacak HTTPS kök adresi. Değeri `Info.plist` içinde herkese görünür. |

Harici sağlayıcılı dağıtımı `node Server/main.mjs` ile başlat. Proxy, istemcinin verdiği X-Real-IP başlığını gerçek kaynak adresiyle değiştirmelidir. [Dağıtım adımları](Distribution.md) isteğe bağlı sunucu adresini uygulamaya eklemeyi açıklar.

E-posta sağlayıcılı kayıtta doğrulama kodu sekiz hanelidir ve 10 dakika geçerlidir. Aynı kod için en fazla beş deneme vardır. Google girişinde sistem tarayıcısı kullanılır. Google hesabının parolasını Google yönetir. Aynı e-posta adresiyle iki giriş yöntemi otomatik olarak birleştirilmez.

## Doğrulama

- Sunucu parolaları [scrypt](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html) ile saklanır. Parametreler N = 131072, r = 8, p = 1, her hesap için ayrı 16 bayt salt ve 64 bayt çıktıdır. Oturum anahtarının yalnız SHA-256 özeti SQLite’a yazılır. Sunucu oturumu 30 gün geçerlidir.
- `node --test Server/service.test.mjs` komutu özel sunucu, tek kullanımlık davetler, yönetici menüsü, parola yenileme, arkadaş onayı ve durum paylaşımı için sentetik verilerle yerel testler çalıştırır. [Swift istemci testi](../Scripts/community.sh) yalnızca 127.0.0.1 üzerindeki geçici test sunucusuna bağlanır.
- Bu kontroller gerçek Tailscale ağı, iki fiziksel Mac, harici HTTPS proxy, Google girişi, e-posta teslimi veya Keychain sürekliliğini doğrulamaz.
