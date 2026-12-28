# Masaüstü yerleşimi

## Tek kart

Katalogdan kartın önizlemesini veya adını sürükle. **Konum seç** ile yerleştirirken kesik çizgili önizleme kartın bırakılacağı konumu gösterir. İmleç dolu bir alanın üzerindeyse önizleme yana kayabilir. Tıkla veya Return tuşuna bas. Esc ve sağ tık yerleştirmeyi iptal eder.

Yerleştirilmiş bir kartı düğmesinden de tutup taşıyabilirsin. Sürgü, dosya alanı ve metin kutusu gibi kendi sürükleme hareketi olan alanlarda ⌥ basılı tut. **Konumu kilitle** seçiliyse önce sağ tık menüsünden kilidi kaldır.

## Birden fazla kart

1. Boş masaüstünden başlayarak istediğin kartları içine alan bir dikdörtgen çiz. Çerçeveyle kesişen, kilidi açık Orbit kartlarının kenarı vurgulanır. ⌘ veya ⇧ ile tıklayarak seçime kart ekle ya da çıkar.
2. Seçili bir kartı sürükle. Grup içindeki aralıklar korunur. Seçili kartların arasına sığan bir simge grubu itmez.
3. Bıraktığında konumlar birlikte kaydedilir. Sürükleme sırasında Esc’ye basarsan hepsi eski konumlarına döner. Katalogdaki **… → Son düzeni geri al** grubun son hamlesini tek seferde geri alır.

Fare hareketini macOS iletmezse katalogda **Toplu seç** düğmesine bas. Sağ tık menüsünden **Seçime ekle** ile de kart ekleyebilirsin. Bu modda Orbit kendi seçim çerçevesini çizer. **Bitti** o düzenleme oturumunu kaydeder. **İptal** önceki düzene döner. Seçim bir ekrandaki kartlarla sınırlıdır. Bir grup bütünüyle sığarsa başka bir ekrana taşınabilir. Aynı boydaki kartları tek görünür kart olarak kullanmak için sağ tık menüsünde **Yığın oluştur** komutu bulunur. Bir kartı diğerinin üzerine sürüklemek yığın oluşturmaz.

## Dosyalar ve klasörler

Katalogda **Simgeleri koru** veya **Ayarlar → Yerleşim → Finder’a izin ver** seçeneğini kullan. Orbit yalnızca bu düğmeyle macOS’tan Finder için Otomasyon izni ister. İzin daha önce reddedildiyse **Sistem Ayarları → Gizlilik ve Güvenlik → Otomasyon → Orbit → Finder** seçeneğini kontrol et, sonra Orbit’te yeniden dene.

Orbit önce Finder’ın masaüstü merkez koordinatlarını, simge boyutunu ve etiket yönünü ister. Merkez bilgisi eksikse bildirilen sınırlara başvurur. Simge yerleşimi bellekte tutulur. Dosyaların adlarını veya içeriğini okumaz. Simge geometrisi diske yazılmaz. Orbit yerleşiminin parçası olarak widget’ın son konumu kaydedilir. Fare hareketi sırasında Finder’a her karede istek gönderilmez. Masaüstünde sürükleme bittiğinde konumlar tekrar sorulur. Finder geç güncellerse 320 ms sonra ikinci kez okunur. Etkin masaüstünde görünür kartlar varken yaklaşık dört saniyede bir ve yerleştirme başlarken ek kontrol yapılır. Dosyanın yeni konumu bir kartla çakışırsa kart en yakın boş noktaya geçer. Katalogdaki ızgara düğmesi geçerli alanları bir haritada gösterir.

- Her simgenin etiket alanı dahil etrafında 16 puan ayrılır. Finder eksiksiz konum bildirdiğinde ekranın boş kenarları da kullanılabilir. Finder erişilemez veya eksik bilgi verirse **Finder kullanılamıyorsa kenarları koru** seçeneği iki kenarda en fazla 136’şar puan ayırır. Bu durumdaki yedek koruma, bildirilmeyen orta bölümdeki simgeleri algılayamaz.
- Finder yalnızca kare simge alanı bildiriyorsa etiket alanı tahmini hesaplanır. Çok uzun etiketler, otomatik sıralama, macOS yığınları veya gecikmiş Finder yanıtları konum doğruluğunu etkileyebilir. Başka uygulamaların widget’ları izlenmez.
- Finder’daki seçim hareketini algılamak için yalnızca sol fare basma, sürükleme ve bırakma olayları dinlenir. Hareketin Finder masaüstünde başlayıp başlamadığı hedef pencere ve katmanından denetlenir. Orbit bu olayları engellemez, kaydetmez veya dışarı göndermez. Ekran kaydı veya global klavye takibi kullanılmaz.

## Boş alan hesabı

[Konum çözücüsü](../Sources/Desk/Desktop/FreePlacement.swift) Dock ve menü çubuğu dışındaki görünür alanda geçerli konumları ekran ölçeğine göre hesaplar. Diğer Orbit kartlarıyla 6 puan, korunan simge ve etiketlerle 16 puan ara kalır. İstenen konuma doğrusal uzaklığı en küçük uygun nokta seçilir. Grup taşımada her üye ayrı hesaplanır. Dolu bir ekrana bırakma yeni kart eklemez ve sürüklenen kartları geri alır. Ekran küçülür veya yeni bir simge yüzünden bir kartın sığacağı hiç alan kalmazsa kartın kaydı korunur ve panel yer açılana kadar gizlenebilir.

[Geometri testleri](../Tests/Desktop/FreePlacementTests.swift) ve [Finder yanıt testleri](../Tests/Desktop/FinderIconsTests.swift) sentetik veriler kullanır. Gerçek pencere testlerinin yalnızca bu özelliğe ait bölümünü çalıştırmak için proje klasöründe `bash Scripts/placement.sh --layout-only` komutunu kullan.

## Denetimler

Sürgü üzerindeki normal sürükleme değeri değiştirir. Seçili veya konumu kilitli kartlarda da sürgü çalışır. Yerleşim düzenleme modunu önce **Bitti** ile kapat. Normal kullanımda kartı sürgü üzerinden taşımak için ⌥ basılı tut. `bash Scripts/qa.sh controls` komutu dört 3B kartın sürgülerini ve not alanını üç ölçekte sınar.
