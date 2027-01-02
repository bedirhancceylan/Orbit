# Sistem, ses ve bağlantı araçları

Bu widget’lar katalog önizlemesinde veri toplamıyor. Masaüstüne yerleşen paneller kendi örnekleme döngülerini başlatıyor. Pencere başka bir uygulamanın arkasındayken de örnekleme sürebilir. Kartın kaldırılması döngüyü sonlandırır. Panel kilidi yalnızca konumu korur.

**Ölçümleri takip et.** Ağ kartında yeni ölçüm geldiğinde çizginin son bölümü yerine oturur. Bağlantı kesilmişse grafikte boşluk kalır. Pil kartında doluluk son ölçümü gösterir. Hareketi Azalt açıkken de aynı değerleri okuyabilirsin.

## Bu Mac’ten okunan bilgiler

| Kart | Nasıl çalışır | Kapsam |
| --- | --- | --- |
| Sistem | Mach çekirdek sayaçları, VM istatistikleri ve başlangıç birimi kapasitesi | CPU grafiği yaklaşık bir dakikalık örnekleri içerir. RAM tahmini dahili, kablolu ve sıkıştırılmış sayfalardan temizlenebilir sayfaları düşer. GPU yüzdesi yalnızca IOAccelerator bu alanı sunuyorsa görünür. |
| İşlemci yükü | Çekirdek başına çubuklar ve en yoğun üç işlem. Çubuklar zaman değil, çekirdeklerin şu anki yüküdür | CPU veya RAM düğmesiyle sırala. `ps` işlem başına CPU oranını verir, birden çok çekirdek kullanan bir işlem %100’ü aşabilir. RAM değeri RSS’tir. Komut satırı argümanları toplanmaz. |
| Pil | IOKit güç kaynağı verileri | Dahili pilin yüzdesi ve sistem sağladığında kalan süre, adaptör gücü, döngü sayısı görünür. |
| Pil gücü | AppleSmartBattery akım ve gerilim değerlerini çarpar | Pile giren veya çıkan net güç görünür. **Son dakika** ile geçen 60 saniyenin grafiğine bak. Bu değer Mac’in toplam tüketimini veya elektrik maliyetini göstermez. |
| [Sıcaklık](Showcase/PilSicakligi.md) | Pil, işlemci ve grafik işlemci sensörlerini, son beş dakikayı, fan hızını ve macOS ısıl durumunu gösterir | Pil değeri AppleSmartBattery’den, orada yoksa donanım denetleyicisinden (SMC) okunur. İşlemci ve grafik değerleri çalışan sensörlerin ortalamasıdır. Uyuyan çekirdeklerin sabit değerleri sayılmaz. Orbit SMC’ye yalnızca okuma isteği gönderir, yönetici izni istemez. Sensör paylaşmayan Mac’lerde ısıl durum görünür. |
| Giriş aygıtları | HID kayıtlarından USB ve Bluetooth cihazları | Desteklenen cihazlarda şarj yüzdesi görünür. Eşleştirme, bağlantı kesme ve tüm kulaklık modellerinin algılanması desteklenmez. |
| USB ve ekranlar | IOUSBHostDevice, Core Graphics, IOKit adaptör bilgileri | Bildirilen USB bağlantı sınıfı, harici ekran çözünürlüğü ve adaptör kapasitesi görünür. Port başına tüketim ve boş port tespiti yoktur. |
| Kamera ve mikrofon | Core Media IO çalışma bayrağı ve Core Audio ses girişini kullanan işlemler | İki saniyede bir kontrol edilir. Etkinliğin kart tarafından gözlendiği süre gösterilir. Sanal ses girişleri de sayılabilir. Kamera sahibini tanımlamaz. Kayıt almaz ve kullanım geçmişi yazmaz. |
| Ses aygıtları | Core Audio cihaz menüleri ve düzey kaydırıcıları | Yalnızca menüden seçim veya kaydırıcıyı oynatma sistemdeki varsayılan ses aygıtını veya düzeyini değiştirir. Aygıt susturulmuşsa kart **Sessiz** yazar. Çıkış düzeyini kartta ayarlamak sesi yeniden açar, susturulmuş mikrofon kapalı kalır. Sabit çıkışlarda düzey denetimi yoktur. Uygulama başına mikser içermez. |
| Ağ etkinliği | Fiziksel ağ arayüzlerinin 64 bit bayt sayaçları. Bu okuma başarısız olursa `getifaddrs` ile 32 bit sayaçlara dönülür. | Alınan ve gönderilen veri aynı zaman aralığında izlenir. Yalnız bağımsız araç bağlantının türünü ve bu Mac’in yerel IPv4 adresini de gösterir. Birden fazla bağlantı varsa adresin hangisine ait olduğunu yazar. |
| Diskler | Bağlı yerel disklerin kapasitesi ve boş alanı | Satıra tıkla ve [boş alanı](Meter.md#depolama-ve-disk-kullanımı) incele. **Finder’da aç** ile birimi görüntüleyebilirsin. Kart dosyaları taramaz ve diski çıkarmaz. |
| Time Machine | `tmutil status`, `tmutil latestbackup -t`, tarih yoksa `tmutil destinationinfo -X` | Çalışma durumu ve sistem paylaşırsa ilerleme ve son tarih. Güncel macOS sürümlerinde son tarih çoğunlukla ek erişim gerektirir. Uygulama yetki yükseltmez, disk bağlama komutu çalıştırmaz. |
| Uygulama süresi | **Takibi başlat** sonrasında NSWorkspace ile öndeki uygulama adını beş saniyede bir örnekler | Geçmiş günleri içe aktarmaz. Günlük ad ve süre toplamlarını yerel widget ayarlarında tutar. Yeni gün başladığında, izlemeyi durdurmuş olsan bile kart dünkü toplamı temizler. Beş dakika boşta durur. Kartın **…** menüsündeki **Takibi durdur** saymayı bitirir, **Bugünü temizle** bu veriyi kaldırır. |
| Yerel sunucular | `lsof` ile bu kullanıcının TCP dinleyicilerini listeler | Kart önce geliştirmede sık kullanılan bağlantı noktalarını gösterir. **Tümü** hepsini listeler. **Yalnız bu Mac** sunucuya dışarıdan ulaşılamadığını, **Ağa açık** yerel ağdan da ulaşılabildiğini belirtir. Ok işareti olan sunucuya tıklayınca tarayıcı açılır. Kart kendisi porta bağlanmaz ve süreç sonlandırmaz. Kart görünmediğinde okuma durur. |

Donanım kayıtlarındaki özellikler işletim sistemi ve modele göre değişir. Kullanılabilir veri yoksa kart bu durumu belirtir veya ilgili alanı gizler. Örnek değerler gerçek bir ölçüm olarak gösterilmez.

## Ağ etkinliği

Bir dosya yüklerken gönderme ve indirme hızlarını ayrı ayrı izle. Alınan veri kalın turkuaz çizgidir, altı doludur ve dolu bir noktayla biter. Gönderilen veri ince mor çizgidir, altı boştur ve bir halkayla biter. Böylece iki yön gri ekranda da ayrılır. Erişilebilirlik ayarlarında **Renk kullanmadan ayırt et** açıksa mor çizgi ayrıca kesikli olur. [Ink 01 kartında](Showcase/cards/12-ag-etkinligi.md) iki yön aynı anda kbps veya Mbps kullanır. Klasik kart ve bağımsız araç saniyedeki bayt miktarını gösterir. Örneğin 1 MB/s, 8 Mbps’ye karşılık gelir.

**Ağ özeti** kartında adresin üzerine gelince kopyalama düğmesi belirir. Adres yalnızca sen kopyaladığında panoya yazılır.

Ölçüm başladıktan sonra hızlara veya grafiğe tıkla. Son 30 saniyede her yönün en yüksek hızını ve ortalamasını görebilirsin. Bağlantı kesildiğinde çizgide boşluk kalır. Ortalama yalnızca ölçülen süreyi kapsar. İki yönde de trafik sıfırsa iki çizgi aynı tabanda birleşir.

Yerel ağdaki aktarımlar da sayılır. VPN tüneli gibi sanal arayüzler toplama eklenmez. Kart ölçüm için trafik oluşturmaz. Bağlantının kapasitesini sınamak istersen **Hız testi** aracını ayrıca başlat.

## İsteğe bağlı çevrimiçi kartlar

Ağ araçları ilk yerleştirmede veya uygulama tekrar açıldığında kendiliğinden bağlanmaz. Açık bir onayla başlatılır. Kaynak girilen kartlar onaylanan adresi veya depo adını yerel düzende saklar. **Adresi unut** kayıtlı adresi siler. Herkese açık, hassas veri içermeyen adres kullan. Kullanıcı adı, parola, sorgu ve fragment içeren kaynak URL’leri kabul edilmez. Sunucular IP adresini ve istek yolunu görebilir.

- **Hız testi** için “Ölç…” ve ardından “Ağ testini başlat” seçilir. Apple’ın `networkQuality -c` komutu test trafiği gönderir ve indirir. Özellikle hızlı bağlantılarda yüzlerce MB aktarım olabilir. “Durdur” işlemi sonlandırır. Test planlanmaz ve sonuç diske yazılmaz. Sıfırdan büyük ama 0,1 Mbps’nin altında bir hız `<0,1 Mbps` olarak görünür. Geçersiz ölçümden hız veya gecikme üretilmez.
- **GitHub** ve **Pull request’ler** için `sahip/depo` biçiminde herkese açık bir repo adı girilir. GitHub REST API’nin anonim erişim kotası geçerlidir. İlk kart yıldız, fork, ana dal ve issues yanıtının ilk sayfasındaki PR olmayan açık kayıtları gösterir. İkinci kart açık PR’ların ilk sayfasını getirir, hazır olanları ve taslakları sayar. Sayfa 30 kayıtla doluysa toplam bilinmez, bu yüzden sayı **+** ile yazılır. Özet ve liste ayrı ayrı başarısız olabilir, son okunan değerler kalır. Kişisel bildirim, özel repo, inceleme isteği ve CI durumu alınmaz. [Issues API](https://docs.github.com/en/rest/issues/issues) ve [Pull requests API](https://docs.github.com/en/rest/pulls/pulls) ayrıdır.
- **Site yanıtı** bir HTTPS adresine 1, 5 veya 15 dakikada bir HEAD gönderir. Sayfa indirilmez. Kart sitenin durumunu düz sözlerle yazar, durum kodu alt satırda kalır. Grafikte son 24 aralığın yanıt süreleri görünür. İçi boş işaret, Mac çevrimdışı olduğu için yapılamayan kontroldür ve hata sayılmaz. Bir servisin HEAD yöntemini reddetmesi, GET ile de ulaşılamayacağı anlamına gelmez. **İzlemeyi durdur**, ekran kilidi veya kartın görünümden çıkması kontrolleri bitirir.
- **Haberler** bir UTF-8 RSS veya Atom akışından ilk 40 başlığı okur ve ilkini öne çıkarır. Yalnız HTTPS yazı bağlantıları açılır. DTD ve harici XML öğeleri kabul edilmez. Başlık bağlantısına tıklamak varsayılan tarayıcıya geçer.
- **Web sayfası** [geçici WebKit veri deposu](https://developer.apple.com/documentation/webkit/wkwebsitedatastore/nonpersistent%28%29) kullanır. Sayfa ve alt kaynakları, üçüncü taraf içerikleri dahil, ağ erişimi gerektirebilir. Form gönderme, sayfalar arası gezinme ve JavaScript kapalıdır. Bazı siteler bu yüzden eksik görünebilir. Üst satır yüklenme saatini gösterir. Yenileme başarısız olursa eski sayfa yerinde kalır. Ölçek, tarayıcıda açma ve adresi unutma üç nokta menüsündedir. Kilit ve uyku sayfayı kapatır.

GitHub ve RSS yanıtı başına sınır 4 MiB’dir. HTTP yönlendirmeleri izlenmez. Doğrudan son HTTPS adresini kullan. Web sayfasında, haberlerde ve GitHub’da otomatik zamanlanmış yenileme yoktur.

## Doğrulama

`Tests/System/SystemTests.swift` sayaç taşması, uyku aralığı, işlem ve ağ testi çıktısı, TCP portu ve yerel URL kurallarını sınar. `Tests/Tools/DevTests.swift` URL, depo adı, GitHub JSON, RSS ve Atom örneklerini ağ kullanmadan sınar. Gerçek cihaz seçimi, kamera ve mikrofon kullanımı, kişisel yedekler, çalışan uygulamalar ile dış sunucular bu testlerin kapsamı dışındadır.
