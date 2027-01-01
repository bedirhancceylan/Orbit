# Orbit • Windows

Windows sürümünde 42 kart türü ve 6 ek Ink görünümüyle toplam 48 seçenek var. Uygulama Java 17 hedefiyle derlenir. Aşağıdaki iki paket aynı kaynakları kullanır. Windows’ta grafik masaüstü oturumu gerekir.

## Nasıl açarım?

**Elindeki dosya Orbit-Windows-Portable.zip ise**

1. Windows’ta arşive sağ tıkla ve **Tümünü ayıkla** seç. Örneğin kendi kullanıcı klasöründe `Orbit` adlı bir klasör kullan.
2. Bu pakette Java çalışma ortamı yoktur. PowerShell’de `java -version` ile kurulu sürümü kontrol et. Java 17 veya daha yeni bir masaüstü Java çalışma ortamı gerekir.
3. Aynı klasördeki **Orbit.cmd** dosyasına çift tıkla. Başlatıcı önce `JAVA_HOME` altındaki, ardından `PATH` üzerindeki `javaw.exe` dosyasını arar. `Orbit.jar` ile başlatıcı aynı klasörde kalmalı.
4. Başlatıcı çalışmazsa ayıklanan klasörde PowerShell açıp `java -Dfile.encoding=UTF-8 -jar .\Orbit.jar` komutunu dene. Hata metnini orada görebilirsin.

**Elindeki dosya Orbit-Windows.zip ise**

Bu ayrı paket Windows’ta `build.ps1` ile üretilir ve kendi Java çalışma ortamını içerir. Arşivin tamamını ayıkla ve **Orbit.exe** dosyasını aç. `app` ve `runtime` klasörlerini yanında tut. Çalışma ortamının işlemci mimarisi kullandığın Windows ile uyumlu olmalı.

Paketler yönetici erişimiyle kurulum yapmaz. Kaynağına güvenmediğin arşivleri çalıştırma. Bu projede Windows kod imzalama sertifikası yoktur. Bir kurumsal güvenlik kuralı çalışmayı engelliyorsa korumaları kapatma.

## Seçki

Ders odağı, Zamanlayıcı, Müzik, CPU ve bellek, Görevler ve AI Limitleri Seçki’de yer alır. **Tümü** görünümü kartları yedi başlıkta toplar. Pencere genişledikçe sütun sayısı artar. Kart önizlemesine odaklanıp **Enter** tuşuna basarak ayrıntıyı aç. Masaüstüne eklemek için **+** düğmesini seç. Eklediğin karta **Karta git** ile dön. Örnek veri sadece önizlemededir. Müzik denetimleri Windows medya oturumunun desteklediği işlemlere bağlıdır. CPU çubukları son ölçümleri gösterir. Görevler kartındaki listeyi bu bilgisayarda düzenleyebilirsin. Mac’teki dört kartlık çalışma düzeni Windows’ta bulunmaz.

Kartı sağ tıklayıp **Görünüm** menüsünden Ink 01 veya klasik bir tema seç. Kayıtlı kartın kimliği, konumu ve kilidi korunur. **Ayarlar → Hareketi azalt** hareketli önizlemeyi, plak dönüşünü ve dekoratif hareketleri durdurur. Sayaçlar ve alarmlar çalışmaya devam eder. Aylık bütçe, Yıldızlar, Ay evresi ve Dönen küp kartları Tümü, arama ve Favoriler üzerinden erişilebilir.

**Keyboard navigation** · Focus a card preview and press **Enter** to open its details. Select **+** to add it to the desktop. Choose **Show card** to return to a card you already added.

## Masaüstü

- Kartı önizlemesinden veya adından sürükle. **+** ile de ekleyebilirsin. Kartı taşımak için gövdesini tut. Metin alanlarında metin seçebilir, kaydırıcılarda ve müzik çubuğunda sürükleyerek değeri değiştirebilirsin. Seçili gruplarda da bu hareketler kartın konumunu değiştirmez.
- Kartlarını yerleştirdikten sonra masaüstüne dosya ekleyebilir, klasörleri taşıyabilir veya silebilirsin. Kartlar varsayılan olarak yerinde kalır. Bir simge kartın altında kaldıysa karta sağ tıkla ve **Alttaki dosyalara eriş (15 sn)** seç. Kart geçici olarak gizlenir, sonra aynı konumda görünür. Çalışan sayaçlar devam eder. Orbit dosyalarını taşımaz.
- **Ayarlar → Yerleşim → Simgeleri koru** açıkken kart eklediğinde veya sürüklediğinde önizleme aynı ekrandaki en yakın uygun konumu gösterir. Explorer simgeleriyle 16 mantıksal piksel, kartlar arasında 6 mantıksal piksel boşluk bırakılır. Seçeneği kapattığında elle yerleştirme sırasında yalnızca kartlar arasındaki boşluk korunur.
- **Ayarlar → Yerleşim → Dosyalar taşındığında widget’ları kaydır** ayrı bir tercihtir. Yeni ve eski profillerde başlangıçta kapalıdır. Açarsan fareyi bıraktıktan ve Explorer aynı konumları doğruladıktan sonra yalnızca simgeyle çakışan kilitsiz kartlar geçici olarak kayar. Boş alan yoksa kart yerinde kalır. Simge kalkınca uygun olduğunda kart seçtiğin konuma döner. Elle yaptığın yeni taşıma öncekinin yerini alır. Geçici kaymalar **Ctrl+Z** geçmişini değiştirmez.
- Monitör çıkarıldığında veya kullanılabilir ekran alanı küçüldüğünde ekran dışında kalan kartlar geçici olarak en yakın boş alana yerleşir. Alan kalmazsa yer açılana kadar gizlenebilirler. Ekran düzeni sürükleme sırasında değişirse Orbit taşımayı iptal eder. Monitör geri geldiğinde eski profillerdeki dar aralıklar ve üst üste yerleştirilmiş konumlar da korunur.
- **Konumu kilitle** komutu kartın o an göründüğü yeri sabitler. Otomatik kaydırılan bir kartı kilitlersen Orbit bu konumu yeniden açılışta da kullanır. Monitör değişikliği yüzünden ekran dışında kalan bir kartın geçici yerini kilitlersen kayıtlı ekran konumu korunur.
- **Toplu seç** ile bir dikdörtgen çiz veya kartlara **Ctrl** basılıyken tıkla. Seçili kartları birlikte sürükleyebilirsin. Sağ tıkla seçim ekranından çık. **Ctrl+Z** son taşımayı geri alır. **Ctrl+F** kataloğu arar.
- Kartın sağ tık menüsünden görünümü seç, konumu kilitle veya kartı kaldır. Kaldırma o karta ait ayarları da siler.
- Katalogdaki **×** ve **−** düğmeleri Orbit’i bildirim alanına küçültür. Geri dönmek için görev çubuğundaki gizli simgeler arasında Orbit’e tıkla. Bildirim alanı yoksa görev çubuğundan geri aç. Gizli kartların sesini de durdurmak için **Alarmları sustur** düğmesine bas. Uygulamayı kapatmak için **Ayarlar → Orbit’ten çık** seç.
- Widget’lar uygulama çalışırken açılan bağımsız pencerelerdir. Windows’un **Masaüstünü göster** komutu ve bazı tam ekran uygulamalar bu pencereleri de gizleyebilir.

## Kartlar

**Çalışma ritmi.** Ders bölümünden ekle. Büyük sayı seçili günün net süresi, yanındaki halka günlük hedefindir. Altında o günün haftası durur. Bir güne tıklayınca sayı, hedef ve konular o güne geçer. **‹** ve **›** haftayı değiştirir, ilk kaydının haftasından öncesi açılmaz. **Bugün** bugüne döner. **Saatler** o günün hangi saatlerinde çalıştığını gösterir. Klavyede sol ve sağ ok tuşları gün gün gezer, Home ve End haftanın ilk ve son gününe gider.

Bir gün CS 301, sonra CS 310 ve yine CS 301 çalıştıysan o günün çubuğu aynı sırayla üç parçaya bölünür. İki CS 301 parçası aynı renktedir. Konusuz süre mavi kalır. Alttaki bir konuya tıklayınca haftada yalnızca o konu parlak kalır ve cümle onun süresini yazar. Bir daha tıklayınca hepsi geri gelir. Bir çubuğun üzerinde bekleyince konular ve süreleri görünür. **…** menüsündeki **Saat aralıkları** o günün başlangıç ve bitiş saatlerini açar. Seçili güne çift tıklamak veya Enter’a basmak da aynı listeyi açar.

Aynı anda süren dersler net süreye bir kez girer. Çalışmadığın günde **0 dk** ve kısa bir çizgi, ilk kayıttan önceki günde **—** ve daha soluk bir çizgi görünür. Henüz gelmemiş günün çubuğu da çizgisi de yoktur. Mola, normal zamanlayıcı ve uygulamanın kapalı olduğu aralıklar sayılmaz. Hedef için halkaya tıkla, 1–1.440 tam dakika girip **Kaydet** seç. Hedefi değiştirmek veya silmek çalışma kayıtlarını değiştirmez. Hedef ve konular Yakınlar’a gönderilmez.

Kart kare boyuttadır. Yatay olduğu bir sürümden geçtiysen ve altında başka bir kart varsa, ilk açılışta en yakın boş yere geçer. Diğer kartlar yerinde kalır.

**Tek çalışan sayaç.** Zamanlayıcı, Kronometre, Ders odağı ve Görevler’den başlatılan odak aynı bilgisayarda sırayla çalışır. Akan mola da bu süreye dahildir. Başka bir sayaç çalışıyorsa adını ve kalan süresini görürsün. **Duraklat** onu bulunduğun yerden durdurur, **Karta git** kaynağı açar. Ardından istediğin sayacı kendin başlat veya sürdür. Duraklatılan süre, tur ve etiket korunur. Hedef tarihli geri sayım, Nefes ve önizlemeler bu kuralın dışındadır.

Eski bir düzende birden fazla sayaç çalışıyorsa açılışta süreleri korunarak duraklatılır. Listeden birini seçip **Sürdür**’e bas veya **Duraklatılmış bırak** ile hepsini beklet.

**Zaman ve çalışma.** Zamanlayıcıda veya Ders odağında süreye tıkla. Klavyeyle Enter da aynı düzenleyiciyi açar. Karttan ayrılmadan toplam süreyi, konuyu veya etiketi ve alarmı değiştir. Ders odağının **Otomatik geçiş** ayarı **Ses** sekmesindedir. **+1** ile bir dakika ekleyip **Uygula** seç. Etkin tur devam eder, duraklatılmış tur bekler. Geçen süre korunur. Yeni toplam süre geçmiş süreden uzun olmalı. Odak turunda kısa ve uzun molaları ayrı ayarlayabilirsin. **Vazgeç** veya Esc değişiklikleri atar.

 `90`, `90:00` ve `1:30:00` aynı 90 dakikayı verir. En kısa süre 1 saniye, en uzun 24 saattir. Cam, Yumuşak, Dijital, Çan ve Sessiz seçenekleri bulunur. Çalma süresini bir kez, 10 saniye, 30 saniye veya durdurana kadar olarak ayarlayabilirsin. Uyurken veya uygulama kapalıyken ses çıkmaz. Zamanında çalışmayan alarm, Zamanlayıcı için en çok 60 saniye, Ders odağı için 5 saniye gecikmeyle çalışabilir. Uzun kesintiden sonra gözetimsiz çalışma turları eklenmez.

**Çalışma konusu.** Ders odağında sürenin üstündeki **Konu ekle** alanına tıkla veya **F2** tuşuna bas. Ne için çalıştığını yazıp Enter’a bas ya da son konularından birini seç. Sayaç çalışırken de değiştirebilirsin. Önceki süre eski konuda kalır, sonrası yeni konuya yazılır, geri sayım değişmez. **Konusuz** seçersen sonraki süre konusuz sayılır. Konu yazmak zorunda değilsin. Konusuz süre listelerde **Sınıflandırılmamış** adıyla görünür.

Aynı ad her yerde aynı rengi alır. Büyük ve küçük harf fark etmez, baştaki, sondaki ve fazladan boşluklar silinir. Bunun dışındaki her fark yeni bir konudur. `CS 301` ile `cs 301` aynı, `CS301` ayrı konudur. Sekiz renk ve bunların sekiz çerçeveli hâli vardır. Hepsi doluysa yeni konu, 60 gündür çalışılmayan veya en uzun süredir bekleyen konunun rengini alır. Odak, Focus ve Nova gibi genel adlar konusuz sayılır.

Zamanlayıcı ve Ders odağı kartlarındaki **…** düğmesi süre ayarını ve sıfırlamayı açar. Ders odağında sonraki aşamaya geçmek de buradadır. Klavyede Menü tuşu veya Shift+F10 aynı menüyü getirir. Klasik görünümde **Günlük**, Seçki görünümünde **Geçmiş** o günü konulara göre açar. Üstteki çubuk çalışma sıranı, satırlar her konunun toplamını gösterir. **‹**, **Bugün** ve **›** düğmeleriyle veya sol ve sağ ok tuşlarıyla gün değiştir, Esc ile kapat.

**Sıcaklık.** Ekran kartının sıcaklığını ve fan hızını sürücüden, bilgisayarın ısıl bölgesini Windows’tan okur. Windows normal kullanıcıya işlemci sıcaklığını vermediği için kart onu göstermez. Sıcaklık paylaşılmıyorsa işlemci yükü görünür. Kart ekrandayken arka planda gizli bir PowerShell süreci çalışır, kart kapanınca o da kapanır.

**Dosya rafı.** Explorer’dan bir veya birkaç yerel dosyayı ya da klasörü kartın üzerine bırak. **+ Ekle** ile **Dosya seç** veya **Klasör seç** diyerek klavyeyle de ekleyebilirsin. Yalnızca konumları kaydedilir. Orbit asıllarını taşımaz, kopyalamaz veya silmez. Her satır Windows’un o dosya için gösterdiği simgeyi taşır, yerinde olmayanın yanında **bulunamadı** yazar. Rafta adla arayabilir, klasör simgesiyle konumu gösterebilirsin. Dosyanın adına tıkladığında kendi programında açılır. `.exe` veya betik gibi kod çalıştıran bir öğede kart önce tam konumu gösterip sorar. **×** kısayolu kaldırır. **Geri al** son kaldırmayı eski yerine getirir. Raf en fazla 500 öğe tutar. Taşınan bir dosyanın yeni konumunu yeniden ekle.

**Görevler ve okuma.** Metni veya HTTPS bağlantısını karta yazıp Enter’a bas. Adresin başındaki `https://` bölümünü yazmasan da olur. Tamamlanan bir göreve tekrar tıklarsan görev yeniden açılır. Okuma listesinde yer imi okuduklarını işaretler. Yanlışlıkla kaldırdığın satırı **Geri al** eski sırasına koyar. Bir görev çalışırken de geri alabilirsin, süre konusunu korur.

**Uygulamalar.** **+ Ekle** ile bir uygulama veya kısayol seç. Kart kendi simgesini ve adını gösterir, imleç üstündeyken tam konumu okursun. Uygulama başka bir klasöre taşındıysa satır bunu yazar, tıklayınca yenisini seçersin. Fotoğraf kartında bir görsel seçtiğinde **Doldur** çerçeveyi kaplar, **Sığdır** görselin tamamını gösterir. Görünüm tercihi asıl dosyayı değiştirmez.

**Günlük kullanım.** Analog, dijital, kartlı, kelime ve dünya saatleri, geri sayım, dönem ilerlemesi, takvim, görevler, notlar, okuma listesi, dosya ve uygulama kısayolları, fotoğraf ve metin sayacı bulunur. Dünya saatinde Ankara, Pekin veya San Francisco gibi şehirleri Türkçe ya da İngilizce adıyla ara. Kart, seçtiğin şehrin adını gösterir. Arama internet kullanmaz. Nefes ve su takibi yereldir. Sistem kartları CPU, bellek ve Orbit’in çalışma ortamını barındıran diskle ilgili ölçümler gösterir. Takvimde ok tuşlarıyla günler ve haftalar arasında ilerlersin. Ay evresi yaklaşık hesaplanır. Küp ve yıldız animasyonlarını duraklatabilirsin.

**Araçlar.** Hesap makinesi, birim çevirici, renk seçici, aylık harcama listesi, iki metnin farklarını sırayla gezme, Base64 ve URL dönüştürme, Unix zamanı ve seçilen dosya için SHA-256 özeti vardır. Base64 şifreleme sağlamaz. Aylık harcamada **‹** ve **›** ayı değiştirir, **Bu ay** bugünkü aya döner. Yazdığın harcama gösterilen aya eklenir. **Geri al** gösterilen aydaki son değişikliği geri çevirir. Kaldırdığın kayıt yerine döner, yeni eklediğin kayıt silinir.

Şehir, birim, renk, tarih ve hedef gibi seçimler kartın üstünde açılır. **Esc** veya **Vazgeç** hiçbir şeyi değiştirmeden geri döner.

**Veri bağlantıları.**

- Hava durumunda **Şehir seç** ile adı [Open-Meteo](https://open-meteo.com/en/docs/geocoding-api) hizmetine gönder. Seçtiğin sonucun koordinatları [hava sorgusunda](https://open-meteo.com/en/docs) kullanılır. Sonradan başka bir şehir için kartın üstündeki şehir adına tıkla. Sıcaklık eğrisinin üzerindeki noktayı fareyle veya ok tuşlarıyla seç. Yağış olasılığını alttaki mavi çubuklarda inceleyebilirsin. [Saatlik veriler](https://open-meteo.com/en/docs) mevcutsa şehir saatinde 12 saate kadar görünür. Grafiği incelemek yeni istek göndermez. Sıcaklık ve rüzgâr değerleri yuvarlanır. Kaynak [Open-Meteo](https://open-meteo.com/en/license) ve veri lisansı [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) karttaki **Open-Meteo ↗** bağlantısından erişilebilir. Ücretsiz API için [ticari olmayan kullanım koşulları](https://open-meteo.com/en/terms) geçerlidir.
- Dövizde **Kurları getir** ile [Avrupa Merkez Bankası](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html) referans kurlarını alabilirsin. Döviz ve hava durumu elle yenilenir. Tarihler son verinin ne kadar güncel olduğunu gösterir.
- Müzik kartında **Bağlan** seç. Süre çubuğuna tıkla veya sürükle. Sürüklerken hedef zamanı görürsün. Tuşu bıraktığında Orbit oynatıcıya tek konum komutu gönderir. İptal için **Esc** kullan. Kapak, parça değiştirme, oynatma ve konum denetimi Windows medya oturumuna bilgi veren oynatıcının desteğine bağlıdır.
- AI Limitleri için kurulu, geçerli OpenAI imzasına sahip `codex.exe` dosyasını seçmen gerekir. Codex oturumu ayrı çalışır ve Windows kimlik bilgisi deposunu kullanır. Claude limitleri, Anthropic imzalı Claude Code’da açık olan kendi oturumundan okunur. Orbit bu oturumu kopyalamaz ve yalnızca `claude.exe` konumunu `%LOCALAPPDATA%\Orbit\claude-tool.txt` dosyasında saklar. [Ayrıntılar](../Docs/Limits.md#claude). Diğer sağlayıcılar kendi kullanım sayfalarını tarayıcıda açar. Oturum açma ve sağlayıcı sorguları internet gerektirir.
- Orbit, Windows UI Automation üzerinden yalnızca simgelerin konum ve boyutlarını ister. Katalog açıldığında ve kart yerleştirilirken simge bilgilerini arka planda yeniler. Otomatik kaydırma açıksa kart varken yaklaşık 12 saniyede bir kontrol eder. Bir değişikliği doğrulamak için aynı sınırları en az iki kez görmesi gerekir. Simge sayısı azalırsa veya masaüstü boş görünürse üçüncü bir doğrulama bekler. Tarama tamamlanana kadar önizlemede son bilinen konumlar kullanılır. Windows PowerShell erişimi kısıtlıysa simge koruması, medya ve Codex denetimi çalışmayabilir.

## Kayıtlar ve güncelleme

Windows hesabına ait düzen, favoriler ve kart verileri `%LOCALAPPDATA%\Orbit\workspace.properties` dosyasındadır. Her kartın son elle seçilen konumu kaydedilir. Ekran ve simge kaynaklı geçici konumlar bellekte tutulur. Günlük çalışma kayıtları `focus-history.tsv`, Çalışma ritmi hedefi `focus-goal.txt` içinde tutulur. Bu dosyalar şifreli değildir. Notlara parola veya erişim anahtarı yazma. Codex’in ayrı klasörü `%LOCALAPPDATA%\Orbit-Codex` konumundadır. Arşivlere kişisel dosyalar veya hesap bilgileri eklenmez.

Orbit yazdığı düzeni geri okuyamıyorsa kaydetmez. Bir önceki sağlam düzen `workspace.properties.last-good` adıyla yanında durur. Dosya hasarlanırsa Orbit okunabilen her kartı açar, büyük bölümü kayıpsa sağlam kopyayı kullanır. Dosyanın ilk hâlini `workspace.properties.kept-1` gibi yeni bir adla saklar ve bunu sana söyler. Orbit açıkken yerine konan başka bir düzen dosyası da aynı şekilde saklanır. Sakladığın bir düzene dönmek için Orbit’ten çık ve dosyayı `workspace.properties` adıyla aynı klasöre kopyala.

Elektrik kesintisi çalışma geçmişinde yarım bir satır bırakırsa Orbit onu silmeden `focus-history.tsv.fragment` dosyasına ayırır. Diğer kayıtlar ve haftan görünmeye devam eder.

Aynı kullanıcı için tek Orbit çalışır. Orbit normal çıkış sırasında diske yazılamayan çalışma geçmişini yeniden kaydetmeyi dener. Kayıt hatası sürerse çıkışı iptal edip disk alanını ve klasör izinlerini kontrol edebilirsin. Görevler kartı **Kayıt doğrulanamadı.** diyorsa **Turu bırak** ile yarım kalan turu silip kartı yeniden kullanabilirsin. Kaydedilmiş geçmiş değişmez. macOS düzeni otomatik aktarılmaz. Orbit’i kullanmak için hesap gerekmez.

### Yeni sürüm mevcut

Orbit açıldığında ve ardından saatte bir yeni sürüm arar. Yeni sürüm varsa ekranın sağ altında küçük bir bildirim açılır. **Yenilikler** değişen şeyleri aynı kartta listeler. **Şimdi Güncelle** o anki en yeni sürümü indirir, doğrular ve Orbit’i yeniden açar. **Daha sonra** seçersen bildirim bir gün boyunca çıkmaz. Katalogdaki **Yeni sürüm mevcut** düğmesi, **Ayarlar → Güncellemeleri denetle** ve bildirim alanındaki Orbit simgesi aynı kartı açar. Odak turun sürerken bildirim bekler.

Çalışan ve duraklatılmış sayaçlar yeni sürümde kaldığı yerden sürer. Bir göreve bağlı oturumu bitir ve açık düzenlemeleri kaydet. Orbit kaydı doğrulayamazsa ya da kurulum klasörüne yazamazsa güncelleme bekler. Yeni uygulama son denetimden geçemezse Orbit önceki sürümü geri yüklemeyi dener. Açık bir oturumu zorla sonlandırmaz. Sorun çıkarsa uygulamanın yanındaki `.orbit-update-` ile başlayan kurtarma klasörünü ve `%LOCALAPPDATA%\Orbit` verilerini koru.

Bu seçenek imzalı güncelleme kanalı içeren Windows paketlerinde görünür. Paketinde yoksa Orbit’i kapat, çalışma klasörünü yedekle ve güvenilir yeni paketi ayrı bir klasöre ayıkla. Veri klasörünü silme. Taşınabilir sürümde yalnızca `Orbit.jar` değişir. `Orbit.cmd` ve kurulu Java sürümün korunur.

**English** · Open **Settings → Check for updates** or right-click Orbit in the notification area. A small card opens in the corner when there is a new version. **What’s new** lists the changes, **Update now** installs the newest version and **Later** keeps the card away for a day. Running and paused timers continue in the new version. End a task session and save your edits first. If saving, verification or folder access fails, your update waits. Keep the recovery folder beside the app if reopening fails. Only packages with a trusted update key show this option.

### Etkin kurulum sayımı

Orbit günde, haftada ve ayda bir kez adı o dönem olan küçük bir dosyayı GitHub’dan ister. GitHub isteği sayar, proje sahibi yalnızca toplam sayıyı görür. Ad, hesap, cihaz kimliği, sürüm veya ayar gönderilmez. GitHub, her indirmede olduğu gibi isteğin IP adresini görür. Son sayılan üç ad ve seçimin `%LOCALAPPDATA%\Orbit\active-count.txt` dosyasında durur. **Ayarlar → Gizlilik → Etkin kurulum sayımına katıl** seçeneğinden kapatabilirsin. [Ne gönderilir, ne gönderilmez?](../Docs/Network.md#etkin-kurulum-sayımı)

**English** · Once a day, a week and a month Orbit asks GitHub for a small file, and GitHub counts the request. No name, account, device number, version or setting is sent. GitHub sees the IP address of the request, as with every download. Turn it off in **Settings → Privacy → Take part in the count of active installations**.

## Yakınlar

Sistem tepsisinden, **Arkadaşlar** menüsünden veya **Yakınlar → Yönet** ile eşleşme ekranına ulaşabilirsin. Yakınlar’da **Kodumu paylaş** ile davet oluştur veya **Daveti al** ile arkadaşının kodunu gir. İki cihazdaki doğrulama kodunu başka bir kanaldan karşılaştırıp eşleşmeyi onayla. Paylaşım her arkadaş için başlangıçta kapalıdır.

**Durumumu paylaş** açıkken sayaç çalıştığında arkadaşın seni **Çalışıyor**, molada **Molada** görür. Paylaşımı kişi başına kapatabilirsin. Arkadaşının adı bu cihazda kalır. Davet ve durum iletimi internet üzerinden şifreli olarak ntfy.sh aracılığıyla gerçekleşir. Kendi sunucunu kurman gerekmez.

## Geliştiriciler için

- macOS veya Linux kaynak klasöründe `bash Windows/portable.sh` çalıştır. Betik kurulu JDK’yı kullanır, bağımlılık indirmez. Testleri ayrı geçici bir klasörde çalıştırır. Sonuçlar `dist/Orbit-Windows-Portable.zip` ve `.build/Review/Windows.png` dosyalarıdır.
- Windows’ta tam JDK ile kaynak klasöründen `.\Windows\build.ps1 -Jdk 'C:\Program Files\Java\jdk-21'` çalıştır. Yolu kendi JDK dizininle değiştir. Betik Java çalışma ortamıyla birlikte bir uygulama imajı üretir. Ayrı bir konuma çıkarıp başlatma testini tamamlayınca `dist\Orbit-Windows.zip` dosyasını yayımlar.
Kaynak kodundaki `Windows/tests/orbit` klasörü yerleşim, etkileşim, katalog ve Çalışma ritmi testlerini içerir.

- Yerel testler kayıt kilidini, 40 ardışık düzenlemeyi, bozuk veri korumasını, 1.280 yerleştirme isteğini, farklı ekran ölçeklerini, klasörün ortaya taşınmasını, kaydırıcı ve süre çubuğu hareketlerini, çalışma geçmişini, medya ve kota yanıtlarını, 35 araç için 70 çizimi ve 41 kartın katalog önizlemesini sınar. `PlacementTest` 10 kartta 100 klasör hareketini, 50 dosya eklenmesini, geç veya eksik simge yanıtlarını, kilitleri, monitör değişimini, grup taşıma ve geri alma işlemlerini, farklı profillerde kayıtların yeniden açılmasını yapay verilerle sınar.
- `CardWordsTest` 48 görünümde çizilen her yazıyı iki dilde okur. Örnekle, yeni kartta ve uzun adlarla hiçbir yazının kesilmediğini, üst üste binmediğini ve kenara taşmadığını, düğme yazılarının ortada durduğunu ve köşelerde piksel kalmadığını denetler. `CardSheetTest` kartın üstünde açılan sayfaları ve dört listede geri almayı, `LettersTest` Windows yazı tipinin her işareti çizdiğini sınar. `FileIconsTest` bulunan, kaybolan ve geri gelen dosyaları, ayrıca 500 öğelik rafın süresini denetler.
- `InteractionTest` çalışan ve duraklatılmış sayaçları, raf işlemlerini, kart içi metin girişini ve saatlik tahminleri yapay verilerle sınar. `StudioTest` 48 görünümün köşelerini dört ölçekte, kategori düzenini beş pencere genişliğinde, hareketli önizlemeleri ve Windows simgesinin dokuz çözünürlüğünü denetler.
- `RhythmCardTest` Çalışma ritmi kartında hangi gün veya hafta seçilirse seçilsin düğmelerin yerinden oynamadığını, oklarla gezmeyi, gelecek haftanın ve ilk kayıttan önceki haftaların kapalı kaldığını, hedefi, konuları ve iki dilde her yazıyı sınar.
- `GuideProof` ile `RhythmProof` test değildir. İlki rehberdeki kart görsellerini, ikincisi Çalışma ritmi kartının zor durumlarını örnek verilerle verdiğin klasöre çizer.
- `RhythmTest` gece yarısını, yaz saati geçişini, iki çakışan çalışma aralığını, duraklamayı ve hedefin kaydedilememesini ayrı ayrı sınar. Uykuda ya da kilitliyken geçen süre, sistem olayı sağlanırsa dışarıda tutulur. Beş saniyeden uzun gözlem boşlukları da net süreye eklenmez. Zorla kapatmada kaydedilmemiş açık bölüm eksik kalabilir.
- `StudyTopicsTest` konu adlarını, gün içindeki sırayı, renklerin dağıtımını, çalışırken konu değiştirmeyi, konu satırını ve günlük listeyi iki dilde sınar.
- JAR’ın kendi kontrolü için `java -jar .\Orbit.jar --self-test .\kontrol.ok` çalıştır. Hedef dosya önceden var olmamalı. Başarılı çalışmada `OK` yazar. Bu test Windows görev çubuğunu, canlı Explorer oturumunu, gerçek alarm çıkışını, müzik oynatıcısını, dış servisleri veya gerçek hesap girişini sınamaz.


## Geliştirme kontrolleri

macOS veya Linux üzerinde mevcut bir tam JDK ile `bash Windows/portable.sh` çalıştır. Grafik oturumu üzerinde katalog açma, iki pencereyi aynı konuma bırakma ve yerleşimi kaydetme testini de çalıştırmak için `ORBIT_GUI_TEST=1 bash Windows/portable.sh` kullan. Bu deneme geçici dosyalar ve yapay simge konumları kullanır.
