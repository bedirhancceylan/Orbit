# Orbit • Ağ ve eşzamanlı yanıtlar

Kartların bağlantısını sen başlatırsın. Yayımlanan sürümlerde yeni sürüm denetimi ve [etkin kurulum sayımı](#etkin-kurulum-sayımı) kendiliğinden GitHub’a bağlanır. Önizleme ağa bağlanmaz. Hava kartlarında koordinatlar yalnız açık bağlantı ile gönderilir. Radar altlığı için MapKit, Apple Haritalar’a seçilen bölgeyi iletir. Open-Meteo, CAMS ve RainViewer seçilen koordinatları, Yahoo Finance hisse sembolünü, Coinbase işlem çiftini, OpenLigaDB lig kodunu, GitHub herkese açık depo adını alır. ECB XML döviz listesi indirilirken baz para ve tutar bu Mac'te kalır. RSS ve uptime yalnız kullanıcının girdiği HTTPS adresini kullanır. İstek alan sunucu IP adresini görebilir. Üçüncü tarafların erişilebilirliği, kapsamı veya veri güncelliği garanti edilmez.

**Polen tahmini.** Bir gün seçtiğinde üstteki satır o günün en yüksek bitkisini yazar. Bir bitkiye tıkladığında o bitkinin en yüksek gününü görürsün. İkinci tıklama güne döner. **Hava özeti** eğrisinde bir saatin üzerine gelince o saatin sıcaklığı görünür. Değeri olmayan saatte çizgi kesilir. Aynı saati tıklayarak veya ok tuşlarıyla da seçebilirsin.

## Maç ve radar verilerinin kaynağı

Mac’te masaüstüne eklediğin maç kartının altından **OpenLigaDB** sitesine ve **ODbL 1.0** lisansına, radar kartından **RainViewer** sitesine gidebilirsin. Bu bağlantılar sabit adresler açar. Seçtiğin ligi veya konumu bağlantı adresine eklemez. Katalogdaki örneklerde bu bağlantılar görünmez.

## Yakınlar

[Yakınlar](Showcase/cards/yakinlar.md) Mac ve Windows arasında hesap açmadan eşleşmeyi sağlar. Eşleştirmeyi sen başlatırsın. Çalışma ve mola durumları yalnızca paylaşımı açtığın kişilere iletilir. [ntfy.sh](https://docs.ntfy.sh/privacy/) bağlantı adresini, kanal tanımlayıcılarını, ileti zamanlarını ve şifreli içeriği görebilir. Günlük toplam, konu ve dosya gönderilmez.

Çevrimdışıyken bekleyen durumlar yerel gönderim kotasını tüketmez. Bağlantı döndüğünde güncel durum veya hâlâ gerekli olan kaldırma isteği gönderilir. Eski durum en geç beş dakikada geçersiz olur. [Hizmetin gönderim sınırları](https://docs.ntfy.sh/publish/#limitations) dolarsa yerel sayacın çalışmaya devam eder.

## Etkin kurulum sayımı

Orbit’in kaç kurulumda açık olduğunu yalnızca bir sayı olarak görebilmek için GitHub’da yayımlanan sürümler günde, haftada ve ayda bir kez küçük bir dosyayı GitHub’dan ister. Dosyanın adı o dönemdir, örneğin `day-2026-12-31`, içinde yalnızca `Orbit` yazar. GitHub, yayın dosyalarına gelen istekleri sayar. Sonuç [sayım yayınında](https://github.com/bedirhancceylan/Orbit/releases/tag/orbit-active-2026) görünür ve günde iki kez yenilenir. Her yılın kendi sayfası vardır, eski sayfa yenisine götürür.

**Ne gönderilir?** Dosyanın adresi ve `Orbit` sözcüğü. **Ne gönderilmez?** Adın, hesabın, cihaz veya kurulum kimliği, sürüm, dil, ayarların ve Orbit’te ne yaptığın. Orbit GitHub’ın yönlendirdiği ikinci adresi açmaz. Bu bilgisayarda yalnızca son sayılan günün, haftanın ve ayın adı tutulur, böylece aynı dönem ikinci kez sayılmaz.

- Her internet isteğinde olduğu gibi GitHub, isteğin geldiği IP adresini kendi sunucusunda görür. Proje sahibi kişileri, IP adreslerini veya kurulumları göremez, yalnızca toplam sayıyı görür.
- Sonuç yaklaşıktır. Aynı kişinin iki bilgisayarı iki kurulum sayılır. Çevrimdışı kalan kurulum o gün sayılmaz. Dosyayı elle indirmek sayıyı artırır. Günler, haftalar ve aylar UTC’ye göredir.
- GitHub aynı internet adresinden birkaç saniye içinde gelen istekleri bir kez sayar. 31 Aralık 2026’da tek adresten beş saniyede gönderilen beş istek bir, birer dakika arayla gönderilenler ayrı sayıldı. Yurt, okul veya ev gibi bir ağda aynı anda açılan kurulumlar bu yüzden eksik görünebilir.
- Mac’te **Uygulamalar** klasöründeki Orbit, Windows’ta ise yayımlanan paketten çıkardığın veya taşınabilir klasörden açtığın Orbit katılır. Geliştirme, test ve önizleme sürümleri ile güncelleme provaları hiç katılmaz.
- **Ayarlar → Gizlilik → Etkin kurulum sayımına katıl** seçeneğini kapatınca istek gönderilmez. Yol Mac’te ve Windows’ta aynıdır.

Dosyaları ve özeti `.github/active/count.py` hazırlar. Ayrı bir sunucu, çerez veya ücretli hizmet yoktur. Depoda 60 gün hiçbir değişiklik olmazsa GitHub zamanlanmış görevi durdurur. O zaman **Actions → Orbit active installations → Enable workflow** ile yeniden açılır. Dosyalar 60 gün önceden hazır olduğu için bu sürede sayım sürer.

**English** · Releases from GitHub ask for one tiny file per day, week and month, named after that period. It only contains the word Orbit. GitHub counts the requests and the project owner sees only a number. No name, account, device number, version, language or setting is sent, nor what you do in Orbit. GitHub sees the IP address of the request on its own servers, as with every download. The number is approximate: two computers of one person count as two, a day offline is not counted and a manual download adds to it. GitHub counts requests that come from one internet address within a few seconds once, so installations that start together on one network can be missing. Turn it off in **Settings → Privacy → Take part in the count of active installations**, on Mac and Windows.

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
