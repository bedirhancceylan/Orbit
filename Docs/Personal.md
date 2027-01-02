# Tarih, dosya ve medya kartları

Galeri ve karşılaştırma sahneleri sabit bir örnek kullanır. Masaüstünde saat, geri sayım, takvim ve gün ilerlemesi yerel olarak hesaplanır. Sağ tık menüsünden açılan düzenleyicide her kartın içerik seçenekleri bulunur.

| ID | Kart | Veri ve etkileşim |
| --- | --- | --- |
| 02 | Countdown | İlk hedef bir sonraki yılbaşıdır. Başlığı ve hedefi tarih seçiciden değiştir. Geçmiş hedef sıfırda kalır. Bir gün 24 saat olarak hesaplanır. |
| 03 | Clock | Analog ibreler ve sayı aynı zamana bağlıdır. Saat dilimini ve 12/24 saat biçimini seçebilirsin. |
| 04 | Files | **Dosya seç…** ile kendi dosyalarını ekle veya kartın üstüne sürükle. Kayıt varsayılan uygulamada açılır. Üçten fazla kayıtta oklar sayfayı değiştirir. Yol yerel düzende saklanır. Kaldır komutu yalnızca kaydedilen yolu kaldırır. |
| 06 | Day Progress | Gün uzunluğu saat dilimi ve yaz saatine uyar. [Günün akışı](Showcase/GununAkisi.md) kartındaki hayvan kartın saatine, güneş ve gölgeler kayıtlı konumuna uyar. Konum yoksa ışık kartın saatine göre değişir. |
| 08 | Currency | ECB’nin günlük referans kurları. TRY, EUR, USD, GBP ve CHF arasından baz parayı seç. Üç karşılık yerel hesaplanır. Otomatik mod görünürken altı saatte bir kontrol eder. |
| 10 | Audio Device | Varsayılan ses çıkışını ve varsa düzeyini Core Audio ile okur. Kartın ayarlarından okumayı kapatabilirsin. Daha önce kapattıysan **Bu Mac’i kullan** ile aç. Denetim ayrıca onay ister. Desteklenen aygıtta sürgü, kaydırma ve ok tuşları ile ayarla. Aygıt değiştiğinde veya son görünüm kapandığında denetim kilitlenir. Mac’in sesi kapalıysa kart **Sessiz** yazar, sürgüyü yükseltmek sesi açar. |
| 11 | Stock | Seçtiğin sembol ile Yahoo Finance grafik verisi istenir. Otomatik mod görünürken 15 dakikada bir yeniler. Fiyatlar gecikmeli olabilir. [Grafikteki boşluklar](Data.md#fiyat-grafiğini-okuma) eksik ölçümleri gösterir. |
| 12 | Now Playing | Apple Music veya Spotify’ın açık masaüstü uygulamasından başlık, sanatçı, oynatma durumu ve varsa süreyi alır. Önceki, oynat/duraklat ve sonraki düğmeleri seçilen uygulamaya komut gönderir. Süre çubuğuna tıkla veya sürükle. Müzik’te uygulamanın sunduğu kapak, Spotify’da tercihe bağlı çevrimiçi kapak gösterilir. |
| 20 | Calendar | Haftanın ilk günü bölge ayarına uyar. Aylık takvimde bir güne veya ay oklarına tıkla. Ayın adına tıklayınca kart bugüne döner, ertesi gün de kendiliğinden bugünü gösterir. Yerel ay görünümü kişisel takvimleri okumaz. [Sıradaki ve Teslimler](Campus.md) modunda izin vererek takvim bağlayabilirsin. |
| 21 | Clipboard | **Takibi başlat** ile onay verdikten sonra kopyalanan son iki metin bellekte tutulur. Bir satıra tıklamak metni tekrar kopyalar. URL açılmaz. **Durdur ve sil** bu oturumdaki kayıtları temizler. |

## Gününü planla

<img src="Showcase/assets/cards/gun-akisi.png" width="252" alt="Günün akışı kartı 28 Aralık Pazartesi gününün yüzde 39’unun geçtiğini ve 14 saat 40 dakika kaldığını gösteriyor."> <img src="Showcase/assets/cards/aylik-takvim.png" width="252" alt="Aylık takvimde 28 Aralık seçili.">

*Örnek tarih · [İngilizce gün görünümü](Showcase/assets/cards/gun-akisi-en.png)*

**[Günün akışı](Showcase/GununAkisi.md)** kartında sabah dokuzda nehirden su içen geyiği ve gece yarısına kalan süreyi görebilirsin. Başka bir şehirde çalışıyorsan üstteki tarihe tıklayıp saat dilimini seç. **Aylık takvim**’de bir gün seçerek o günün haftanın hangi gününe denk geldiğini görebilirsin.

## Müziğini sahneden yönet

**[Müzik denetimi](Showcase/MuzikDenetimi.md)** kartında açık Music veya Spotify uygulamasını seç. Beyaz noktayı sürükleyerek parçada ileri veya geri sar. Zaman çizgisi odaktayken ok tuşlarıyla beşer saniye ilerleyebilir ya da geri dönebilirsin. Parça ve sanatçı bilgilerini görebilir, kapak indirmeden oynatmayı yönetebilirsin. **Müzik sahnesi**’nde oynat, duraklat veya önceki ya da sonraki parçaya geç. Sahne ses analizi yapmaz.

Desteklenen bir sahnenin animasyonunu durdurmak için karta sağ tıkla ve **Hareketi durdur**’u seç. Müzik çalmaya devam eder.

## Dosya kartlarını seçme

Sık açtığın belgeleri klasik **Dosyalar** kartında tutabilirsin. [Dosya İskelesi](Showcase/cards/dosya-iskelesi.md) ise başka bir uygulamaya taşıyacağın dosyaları toplamaya, önizlemeye, PDF Paketi oluşturmaya ve Palet çıkarmaya yarar. [Girdi ve sayfa sınırlarını](Work.md) işlemden önce kontrol et.

Aynı adı taşıyan iki belge eklersen dosya adının yanında bulunduğu klasörü görürsün. Örneğin iki **Rapor.pdf** dosyasını **Ders** ve **Proje** klasörlerinden ayırt edebilirsin. Klasör adı da aynıysa kart bir sıra numarası ekler.

Bir görselin veya kopyalamaya izin veren bir PDF’nin yazısını almak için [Metin Merceği](Showcase/cards/metin-mercegi.md) kartını kullan. Dosya cihazda işlenir. Sayfayı değiştirmek panoya yazmaz.

## Döviz ve hisseler

<img src="Showcase/assets/screens/kart-gorunumu-m079.webp" width="320" alt="2,50 EUR örnek kurla 2,85 USD eder."> <img src="Showcase/assets/screens/kart-gorunumu-m080.webp" width="320" alt="EX hissesinin 24,20 USD kapanışı ve veri olmayan aralıkta kesilen örnek çizgi.">

Katalogdaki **Çapraz kurlar** ve **Döviz çevir** aynı örnek kuru kullanır. 1 EUR için 1,1389 USD üzerinden hesaplanan 2,50 EUR, iki ondalık basamakla 2,85 USD görünür. **EX** ve **EX-USD** kurgusal örneklerdir. Hisse grafiğindeki kesinti, o aralıkta fiyat olmadığı anlamına gelir. Kendi verilerini görmek için kartı ekleyip bağlantıyı aç.

**Bağlan** otomatik yenilemeyi başlatır. Tek seferlik sorgu için kart ayarlarında **Bir kez al** kullan. Baz para birimini değiştirmek için karttaki paraya tıkla, yeni istek gönderilmez. Alt satırdaki tarih, varsa kaynağın yayın veya işlem tarihidir. Alım zamanı bu satırın ipucunda ve ayarlarda görünür. [ECB referans kurları](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html) iş günlerinde yayımlanır. Yahoo Finance bağlantısı belgelenmemiş bir grafik uç noktası kullanır. Erişim, gecikme ve kapsam değişebilir. Bu veriler işlem fiyatı değildir.

Aynı kod için son başarılı yanıt hata sonrasında tarihi ve sarı uyarıyla korunur. Sembolü değiştirmek önceki yanıtı ve otomatik bağlantıyı kaldırır. Yeni sembol için tekrar bağlan. **Bağlantıyı kes** zamanlamayı durdurur ve karttaki kayıtlı özeti temizler. Önceki sürümde kaydedilmiş bir fiyat, yeni istekler için onay sayılmaz.

## Pano

Pano takibi açıldığında önceki içerik okunmaz. 64 KiB üzerindeki metinler ve bilinen gizli ya da geçici pano türleri atlanır. Uygulamaların her hassas içeriği işaretlemesi garanti edilemez.

## Now Playing’i bağlamak

1. Mac’inde Müzik veya Spotify’ı aç ve bir parça seç. Orbit’in Now Playing kartını masaüstüne yerleştir. Katalogdaki tanıtım kartı oynatıcıya bağlanmaz.
2. **Bağlan** menüsünden oynatıcını seç. Her oynatıcının **çevrimiçi kapaklar** ve **yalnızca yerel** seçeneği var. Apple Music’te kapak önce Müzik uygulamasından alınır. İnternetten çalan parçalarda Müzik çoğu zaman görsel vermez, çevrimiçi seçenek bu boşluğu doldurur. Canlı yayınların kapağı olmayabilir.
3. macOS Otomasyon izni isterse seçimini yap. İzin reddedildiyse Sistem Ayarları → Gizlilik ve Güvenlik → Otomasyon bölümünden Orbit’in oynatıcı erişimini kontrol et. Karttaki düğme her sorunda tek adımı gösterir: **Müzik uygulamasını aç**, **İzin ver**, **Ayarları aç** veya **Yeniden dene**.
4. Parçanın istediğin saniyesine gitmek için çubuğa tıkla veya sürükleyip bırak. Sürüklerken süre önizlemesi güncellenir. Bıraktığında tek bir konum komutu gönderilir. Çubuk odaktayken sağ ve sol oklar beş saniye ilerletir veya geri alır. Kartın konumu kilitliyken de kullanabilirsin. Kilit açıkken çubuk üzerinden kartı taşımak için ⌥ basılı tut.
5. Kapak üzerindeki oynatıcı menüsünden kaynağı, kapak tercihini ve bağlantını yönet. **Bağlantıyı kes** çalan parçayı durdurmaz.

### Kapak ve gizlilik

Çevrimiçi kapakları seçmediysen ve kapak yalnızca internetten alınabiliyorsa **Müzik denetimi** kartında notanın köşesinde küçük bir indirme düğmesi görünür. Tercihini oynatıcı menüsünden de değiştirebilirsin.

- **Spotify** · [Masaüstü uygulamasının sunduğu kapak adresi](https://gist.github.com/ibehnam/c4b6bdb4f01da6c7137e89922ac5a68c) yalnızca `https://i.scdn.co/image/…` biçimindeyse açılır. Spotify bu istekte kapak kimliğini ve IP adresini görür. Parça adına göre arama yapılmaz.
- **Apple Music** · Müzik kapağı verdiğinde internete çıkılmaz. Vermediğinde Apple’ın herkese açık [iTunes arama hizmetine](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/) albümün numarası, numara bilinmiyorsa sanatçı ve albüm adı sorulur. Yalnızca adı ve sanatçısı eşleşen albümün görseli `mzstatic.com` üzerinden alınır. Apple bu istekte sorulan albümü ve IP adresini görür.

Orbit yönlendirme izlemez, ses dosyası istemez ve çerez kullanmaz. Geçersiz, çok büyük veya erişilemeyen kapak durumunda nota simgesi görünür.

Yalnızca oynatıcı seçimi ve kapak izni yerel düzende saklanır. Başlık, sanatçı ve en fazla 16 kapak bellekte tutulur, diske yazılmaz. Aynı albümün sonraki parçasında kapak yeniden indirilmez. Kart görünmüyorken sorgular durur, son parça kartta kalır. Oturum başka bir kullanıcıya geçtiğinde veya bağlantıyı kestiğinde bilgiler silinir. Kart ve Hub aynı oturumu paylaşır. Yeniden açılışta Orbit kendiliğinden Otomasyon izni istemez.

### Çalma denetimi ve sınırlar

[Apple Events](https://developer.apple.com/documentation/foundation/nsappleeventdescriptor) komutları yalnızca seçilen açık masaüstü uygulamasına gönderilir. Web oynatıcıları desteklenmez. Oynatma sırasında üç saniyede bir, duraklatıldığında beş saniyede bir bilgi alınır. Oynatıcı parça değişimini, duraklatmayı ve kapanmayı macOS üzerinden duyurduğunda kart beklemeden yeniden okur. Aynı oynatıcıya bağlı bütün kartlar tek okumayı paylaşır. Komutlar otomatik tekrarlanmaz. Geçici okuma hatalarından sonra yalnızca durum bilgisi yeniden istenir. Kart bu sırada son parçayı korur, süreyi durdurur ve **Yeniden bağlanıyor…** yazar. Yeni parça henüz yüklenmediyse **Sıradaki parça…** görünür. Hata ekranı ancak oynatıcı 45 saniye boyunca hiç yanıt vermezse çıkar.

Süre ve konum bilgisi bulunmadığında ilerleme çubuğu gösterilmez. Spotify’da [süre milisaniye, konum saniye](https://community.spotify.com/forum/en/discussion/1041622/bring-back-applescript-support) olarak işlenir. Oynatıcı sürümü, yayın türü veya oynatma kısıtlaması konum değişikliğine engel olabilir. Orbit önce parçanın değişmediğini doğrular. Komut reddedilirse veya oynatıcı yeni konumu doğrulamazsa **Konum değişmedi** uyarısı çıkar.

## Kontroller

- `Tests/Personal/PersonalSourceTests.swift` testleri ses çıkışı tercihlerini, boş dosya rafını, Apple Events nesne tanımını, süre dönüşümlerini, önizleme gizliliğini, iki görünümün paylaştığı oturumu ve izin reddini ele alır.
- [PlaybackTests](../Tests/Media/PlaybackTests.swift) çubuğun tıklama ve sürükleme olaylarını, şarkı değişirken eski komutların iptalini, Apple Events nesnelerini, kapak erişim tercihini, geçersiz görselleri ve reddedilen konum değişikliğini kontrol eder.
- [MusicRecoveryTests](../Tests/Media/MusicRecoveryTests.swift) ve [PlaybackReaderTests](../Tests/Media/PlaybackReaderTests.swift) geç yüklenen parçayı, kapanıp açılan oynatıcıyı, gizlenen kartı, aynı anda soran kartları ve yarım saatlik kesintili oynatmayı sahte yanıtlarla sınar.
- Bu testler yapay veri kullanır. Kişisel dosya açma, gerçek pano okuma ve yazma, Otomasyon erişimini onaylama, gerçek parça denetimi ve donanım sesini değiştirme sınanmadı.
