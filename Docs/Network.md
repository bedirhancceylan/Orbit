# Orbit • Ağ ve eşzamanlı yanıtlar

Bağlantıyı kullanıcı başlatır. Önizleme ağa bağlanmaz. Hava kartlarında koordinatlar yalnız açık bağlantı ile gönderilir. Radar altlığı için MapKit, Apple Haritalar’a seçilen bölgeyi iletir. Open-Meteo, CAMS ve RainViewer seçilen koordinatları, Yahoo Finance hisse sembolünü, Coinbase işlem çiftini, OpenLigaDB lig kodunu, GitHub herkese açık depo adını alır. ECB XML döviz listesi indirilirken baz para ve tutar bu Mac'te kalır. RSS ve uptime yalnız kullanıcının girdiği HTTPS adresini kullanır. İstek alan sunucu IP adresini görebilir. Üçüncü tarafların erişilebilirliği, kapsamı veya veri güncelliği garanti edilmez.

**Polen tahmini.** Bir gün seçtiğinde o günün ölçümleri birlikte vurgulanır. Örneğin huş ve çimen değerlerini aynı sütundan karşılaştırabilirsin. Sıcaklık grafiğinde değeri olmayan bir saat boş kalır.

## Maç ve radar verilerinin kaynağı

Mac’te masaüstüne eklediğin maç kartının altından **OpenLigaDB** sitesine ve **ODbL 1.0** lisansına, radar kartından **RainViewer** sitesine gidebilirsin. Bu bağlantılar sabit adresler açar. Seçtiğin ligi veya konumu bağlantı adresine eklemez. Katalogdaki örneklerde bu bağlantılar görünmez.

## Yakınlar

[Yakınlar](Showcase/cards/yakinlar.md) Mac ve Windows arasında hesap açmadan eşleşmeyi sağlar. Eşleştirmeyi sen başlatırsın. Çalışma ve mola durumları yalnızca paylaşımı açtığın kişilere iletilir. [ntfy.sh](https://docs.ntfy.sh/privacy/) bağlantı adresini, kanal tanımlayıcılarını, ileti zamanlarını ve şifreli içeriği görebilir. Günlük toplam, konu ve dosya gönderilmez.

Çevrimdışıyken bekleyen durumlar yerel gönderim kotasını tüketmez. Bağlantı döndüğünde güncel durum veya hâlâ gerekli olan kaldırma isteği gönderilir. Eski durum en geç beş dakikada geçersiz olur. [Hizmetin gönderim sınırları](https://docs.ntfy.sh/publish/#limitations) dolarsa yerel sayacın çalışmaya devam eder.

## Etkin kurulum sayımı

Orbit’in kaç kurulumda açık olduğunu yalnızca bir sayı olarak görebilmek için imzalı ve kurulu sürümler günde, haftada ve ayda bir kez adı o dönem olan boş bir dosyayı GitHub’dan ister. Örneğin `day-2026-12-31`. GitHub, yayın dosyalarına gelen istekleri sayar. Sonuç [sayım yayınında](https://github.com/bedirhancceylan/Orbit/releases/tag/orbit-active-2026) görünür.

**Ne gönderilir?** Dosyanın adresi ve `Orbit` sözcüğü. **Ne gönderilmez?** Adın, hesabın, cihaz veya kurulum kimliği, sürüm, dil, ayarların ve kullanım bilgin. Orbit GitHub’ın yönlendirdiği ikinci adresi açmaz. Bu bilgisayarda yalnızca son sayılan günün, haftanın ve ayın adı tutulur, böylece aynı dönem ikinci kez sayılmaz.

- Her internet isteğinde olduğu gibi GitHub, isteğin geldiği IP adresini kendi sunucusunda görür. Proje sahibi kişileri, IP adreslerini veya kurulumları göremez, yalnızca toplam sayıyı görür.
- Sonuç yaklaşıktır. Aynı kişinin iki bilgisayarı iki kurulum sayılır. Çevrimdışı kalan kurulum o gün sayılmaz. Dosyayı elle indirmek sayıyı artırır. Günler, haftalar ve aylar UTC’ye göredir.
- Mac’te **Ayarlar → Gizlilik → Etkin kurulum sayımına katıl**, Windows’ta **Ayarlar → Gizlilik** seçeneğini kapatınca istek gönderilmez. Geliştirme, test ve önizleme sürümleri hiç katılmaz.

Dosyaları ve özeti `.github/active/count.py` hazırlar. Ayrı bir sunucu, çerez veya ücretli hizmet yoktur.

**English** · Signed and installed releases ask GitHub for one empty file per day, week and month, named after that period. GitHub counts the requests and the project owner sees only a number. No name, account, device number, version, language or setting is sent. GitHub sees the IP address of the request on its own servers, as with every download. Turn it off in **Settings → Privacy**.

## İsteğe bağlı bağlantılar

- [Şehir araması](Forecast.md) için arama metni yalnız **Ara** veya Return ile gönderilir. Hazır şehirlerden birini seçmek arama yapmaz.
- [Now Playing](Personal.md) Apple Music’in sağladığı kapağı yerel olarak gösterir. Çevrimiçi kapakları etkinleştirirsen Spotify’ın verdiği adres `i.scdn.co` üzerinden, Müzik’te bulunmayan kapaklar `itunes.apple.com` araması ve `mzstatic.com` üzerinden alınır. Bu sunucular sorulan kapağı veya albümü ve IP adresini görür. Kapak verisi bellekte kalır.
- [AI Limitleri](Limits.md) Codex bağlantısı için bu Mac’teki imzalı Codex aracını kullanır. Claude için de imzalı Claude Code çalışır. Giriş ve kota sorguları sağlayıcının kendi oturumunda yapılır. Diğer sağlayıcılarda tarayıcıdan kullanım sayfası açılır.
- [Yerel hesap](Accounts.md) bu Mac’te çalışır. Arkadaş sunucusu ve Google için ayrı oturumlar kullanılır. İmzalı hesap istekleri anonim veri önbelleğine girmez. Başarılı giriş sonrası saklanan oturum bir sonraki açılışta arkadaş listesini alabilir. Durum paylaşımı her açılışta ayrıca onay gerektirir.

## İstek yaşam döngüsü

- [OrbitNetwork](../Sources/Desk/Network/OrbitNetwork.swift) aynı URL, içerik türü ve kullanıcı kapsamındaki eşzamanlı çağrıları birleştirir. Bu sürümde yalnız anonim kapsam vardır. Bir izleyici kapanırsa diğerleri beklemeye devam eder. Son izleyici de çıkınca görev iptal edilir. Eski isteğin sonucu yeni isteğin kimliğiyle eşleşmediğinde atılır.
- OrbitNetwork üzerinden GET ve HEAD geçici URLSession kullanır. Apple Haritalar kendi ağ katmanını kullanır. Çerez deposu, kalıcı kimlik bilgisi, yönlendirme ve HTTP önbelleği kapalıdır. Kaynağın yanıt vermesi için 8 saniye, tek aktarım için toplam 15 saniye sınır vardır. Web sayfası önizlemesi ayrıca WebKit kullanır.
- Zaman aşımı, kopma veya HTTP 429, 500, 502, 503 ve 504 için en fazla iki otomatik tekrar yapılır. Temel bekleme 0,5 ve 1,5 saniyedir. Retry-After daha uzunsa ona uyulur. Sunucu 8 saniyeden uzun bekleme isterse otomatik tekrar yapılmaz. 429 süresi dolana kadar aynı çağrı tekrar ağa çıkmaz. Uptime tek HEAD isteğinin gerçek kodunu gösterir.
- Çevrimdışı, erişim reddi, boş yanıt, yanlış tip, boyut aşımı ve sunucu hatası ayrı mesaj üretir. JSON, XML ve Spotify kapak görsellerinin üst sınırı 4 MiB’dır. Radar karesi en fazla 1 MiB ve 256 × 256 piksel PNG olabilir. İçerik tipi, temel alanlar ve sayı aralıkları doğrulanır. Konum değişikliği eski ölçümleri temizler. Aynı konum için güncelleme başarısızsa son başarılı ölçümün alındığı zaman korunur.
- Son alınan değerler uygulamanın kullanıcıya gösterdiği bağlamla sınırlıdır. Saat, verinin bu Mac'e alındığı andır. Sağlayıcının gözlem veya işlem saati farklı olabilir. Çevrimdışı kayıtlardan süreye bağlı uyarı üretilmez.

## Doğrulama

`swift test --filter OrbitNetworkTests` sahte ağ, gecikmeli sağlayıcı ve kullanıcı verisi içermeyen test yanıtlarıyla çalışır. O21 denemelerinde gerçek servis çağrısı yapılmaz. Çevrimiçi servislerin o andaki veri formatı, TLS bağlantısı, lisans koşulları ve gerçek ağ performansı bu testlerle doğrulanmaz.
