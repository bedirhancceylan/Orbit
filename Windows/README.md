# Orbit • Windows

Windows sürümü 39 widget içerir. Uygulama Java 17 hedefiyle derlenir. Aşağıdaki iki paket aynı kaynakları kullanır. Windows’ta grafik masaüstü oturumu gerekir.

## Nasıl açarım?

**Elindeki dosya Orbit-Windows-Portable.zip ise**

1. Windows’ta arşive sağ tıkla ve **Tümünü ayıkla** seç. Örneğin kendi kullanıcı klasöründe `Orbit` adlı bir klasör kullan.
2. Bu pakette Java çalışma ortamı yoktur. PowerShell’de `java -version` ile kurulu sürümü kontrol et. Java 17 veya daha yeni bir masaüstü Java çalışma ortamı gerekir.
3. Aynı klasördeki **Orbit.cmd** dosyasına çift tıkla. Başlatıcı önce `JAVA_HOME` altındaki, ardından `PATH` üzerindeki `javaw.exe` dosyasını arar. `Orbit.jar` ile başlatıcı aynı klasörde kalmalı.
4. Başlatıcı çalışmazsa ayıklanan klasörde PowerShell açıp `java -Dfile.encoding=UTF-8 -jar .\Orbit.jar` komutunu dene. Hata metnini orada görebilirsin.

**Elindeki dosya Orbit-Windows.zip ise**

Bu ayrı paket Windows’ta `build.ps1` ile üretilir ve kendi Java çalışma ortamını içerir. Arşivin tamamını ayıkla ve **Orbit.exe** dosyasını aç. `app` ve `runtime` klasörlerini yanında tut. Çalışma ortamının işlemci mimarisi kullandığın Windows ile uyumlu olmalı.

Paketler yönetici erişimiyle kurulum yapmaz. Kaynağına güvenmediğin arşivleri çalıştırma. Bu projede Windows kod imzalama sertifikası yoktur. Bir kurumsal güvenlik kuralı çalışmayı engelliyorsa korumaları kapatma.

## Masaüstü

- Kartı önizlemesinden veya adından sürükle. **+** ile de ekleyebilirsin. Kartı taşımak için gövdesini tut. Metin alanlarında metin seçebilir, kaydırıcılarda ve müzik çubuğunda sürükleyerek değeri değiştirebilirsin. Seçili gruplarda da bu hareketler kartın konumunu değiştirmez.
- **Simgeleri koru** açıkken Orbit, Explorer’ın bildirdiği her dosya ve klasör simgesinin çevresinde 16 mantıksal piksel, iki kart arasında 6 mantıksal piksel boşluk bırakır. Masaüstünün kenarları açık kalır. Kart, aynı ekrandaki en yakın uygun konuma kayar. Boş yer kalmazsa alan açılana kadar gizlenebilir. Bu seçeneği kapatırsan yalnızca Orbit kartları korunur.
- **Toplu seç** ile bir dikdörtgen çiz veya kartlara **Ctrl** basılıyken tıkla. Seçili kartları birlikte sürükleyebilirsin. Sağ tıkla seçim ekranından çık. **Ctrl+Z** son taşımayı geri alır. **Ctrl+F** kataloğu arar.
- Kartın sağ tık menüsünden görünümü seç, konumu kilitle veya kartı kaldır. Kaldırma o karta ait ayarları da siler.
- Katalogdaki **×** ve **−** düğmeleri Orbit’i bildirim alanına küçültür. Geri dönmek için görev çubuğundaki gizli simgeler arasında Orbit’e tıkla. Bildirim alanı yoksa görev çubuğundan geri aç. Gizli kartların sesini de durdurmak için **Alarmları sustur** düğmesine bas. Uygulamayı kapatmak için **Orbit’ten çık** seç.
- Widget’lar uygulama çalışırken açılan bağımsız pencerelerdir. Windows’un **Masaüstünü göster** komutu ve bazı tam ekran uygulamalar bu pencereleri de gizleyebilir.

## Kartlar

**Zaman ve çalışma.** Timer’da süreye tıkla. `90`, `90:00` ve `1:30:00` aynı 90 dakikayı verir. En kısa süre 1 saniye, en uzun 24 saattir. Sağ tıkla kare veya geniş görünüm seç. Cam, Yumuşak, Dijital, Çan ve Sessiz seçenekleri bulunur. Çalma süresini bir kez, 10 saniye, 30 saniye veya durdurana kadar olarak ayarlayabilirsin. Ders Odak’ta konuyu kaydet ve **Günlük** ile geçmişini incele. Uyurken veya uygulama kapalıyken ses çıkmaz. Zamanında çalışmayan alarm, Timer için en çok 60 saniye, Ders Odak için 5 saniye gecikmeyle çalışabilir. Uzun kesintiden sonra gözetimsiz çalışma turları eklenmez.

**Günlük kullanım.** Analog, dijital, kartlı, kelime ve dünya saatleri, geri sayım, dönem ilerlemesi, takvim, görevler, notlar, okuma listesi, dosya ve uygulama kısayolları, fotoğraf ve metin sayacı bulunur. Nefes ve su takibi yereldir. Sistem kartları CPU, bellek ve Orbit’in çalışma ortamını barındıran diskle ilgili ölçümler gösterir. Ay evresi yaklaşık hesaplanır. Küp ve yıldız animasyonlarını duraklatabilirsin.

**Araçlar.** Hesap makinesi, birim çevirici, renk seçici, aylık harcama listesi, metindeki ilk farkı bulma, Base64 ve URL dönüştürme, Unix zamanı ve seçilen dosya için SHA-256 özeti vardır. Base64 şifreleme sağlamaz.

**Veri bağlantıları.**

- Hava durumunda **Şehir seç** ile adı [Open-Meteo](https://open-meteo.com/en/docs/geocoding-api) hizmetine gönder. Seçtiğin sonucun koordinatları [hava sorgusunda](https://open-meteo.com/en/docs) kullanılır. Dövizde **Kurları getir** ile [Avrupa Merkez Bankası](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html) referans kurlarını alabilirsin. İkisi de elle yenilenir. Tarihler son verinin ne kadar güncel olduğunu gösterir.
- Müzik kartında **Bağlan** seç. Süre çubuğuna tıkla veya sürükle. Sürüklerken hedef zamanı görürsün. Tuşu bıraktığında Orbit oynatıcıya tek konum komutu gönderir. İptal için **Esc** kullan. Kapak, parça değiştirme, oynatma ve konum denetimi Windows medya oturumuna bilgi veren oynatıcının desteğine bağlıdır.
- AI Limitleri için kurulu, geçerli OpenAI imzasına sahip `codex.exe` dosyasını seçmen gerekir. Codex oturumu ayrı çalışır ve Windows kimlik bilgisi deposunu kullanır. Diğer sağlayıcılar kendi kullanım sayfalarını tarayıcıda açar. Oturum açma ve sağlayıcı sorguları internet gerektirir.
- Orbit, Windows UI Automation üzerinden simgelerin yalnızca konum ve boyutlarını ister. Örneğin klasörü ekranın ortasına taşırsan Orbit, yeni konumunu öğrendiğinde çakışan kartları kaydırır. Tarama kart sürüklemeye başlarken, bırakırken ve kart varken yaklaşık 12 saniyede bir arka planda yapılır. 1,25 saniye içindeki istekler birleştirilir. Tarama bitene kadar son bilinen konumlar kullanılır. Windows PowerShell erişimi kısıtlıysa simge koruması, medya ve Codex denetimi çalışmayabilir.

## Kayıtlar ve güncelleme

Windows hesabına ait düzen, favoriler ve kart verileri `%LOCALAPPDATA%\Orbit\workspace.properties` dosyasındadır. Günlük çalışma kayıtları `focus-history.tsv` içinde tutulur. Bu dosyalar şifreli değildir. Notlara parola veya erişim anahtarı yazma. Codex’in ayrı klasörü `%LOCALAPPDATA%\Orbit-Codex` konumundadır. Arşivlere kişisel dosyalar veya hesap bilgileri eklenmez.

Aynı kullanıcı için tek Orbit çalışır. Güncellemeden önce bildirim alanından Orbit’ten çık ve çalışma klasörünü yedekle. Yeni paketi ayrı bir uygulama klasörüne ayıklayıp aç. Veri klasörünü silme. macOS düzenini otomatik aktarma, hesap zorunluluğu ve arkadaş paylaşımı Windows sürümünde yoktur.

## Geliştiriciler için

- macOS veya Linux kaynak klasöründe `bash Windows/portable.sh` çalıştır. Betik kurulu JDK’yı kullanır, bağımlılık indirmez. Testleri ayrı geçici bir klasörde çalıştırır. Sonuçlar `dist/Orbit-Windows-Portable.zip` ve `.build/Review/Windows.png` dosyalarıdır.
- Windows’ta tam JDK ile kaynak klasöründen `.\Windows\build.ps1 -Jdk 'C:\Program Files\Java\jdk-21'` çalıştır. Yolu kendi JDK dizininle değiştir. Betik Java çalışma ortamıyla birlikte bir uygulama imajı üretir. Ayrı bir konuma çıkarıp başlatma testini tamamlayınca `dist\Orbit-Windows.zip` dosyasını yayımlar.
- Yedi yerel test programı kayıt kilidini, 40 ardışık düzenlemeyi, bozuk veri korumasını, 1.280 yerleştirme isteğini, farklı ekran ölçeklerini, klasörün ortaya taşınmasını, kaydırıcı ve süre çubuğu hareketlerini, çalışma geçmişini, medya ve kota yanıtlarını, 34 araç için 68 çizimi ve 39 kartın katalog önizlemesini sınar.
- JAR’ın kendi kontrolü için `java -jar .\Orbit.jar --self-test .\kontrol.ok` çalıştır. Hedef dosya önceden var olmamalı. Başarılı çalışmada `OK` yazar. Bu test Windows görev çubuğunu, canlı Explorer oturumunu, gerçek alarm çıkışını, müzik oynatıcısını, dış servisleri veya gerçek hesap girişini sınamaz.


## Geliştirme kontrolleri

macOS veya Linux üzerinde mevcut bir tam JDK ile `bash Windows/portable.sh` çalıştır. Grafik oturumu üzerinde katalog açma, iki pencereyi aynı konuma bırakma ve yerleşimi kaydetme testini de çalıştırmak için `ORBIT_GUI_TEST=1 bash Windows/portable.sh` kullan. Bu deneme geçici dosyalar ve yapay simge konumları kullanır.
