# Desk

## Minik ekran

1. Galeriden **Desk** ekle ve masaüstünde görebildiğin bir yere koy. Kartı başka bir pencere tamamen kapatıyorsa kenara taşı veya üstte tut.
2. Kartın üzerine geldiğinde sağ üstte beliren **Yansıt** düğmesini aç. Aynı kontrolleri kart ayarlarındaki **Mini ekran** bölümünde de bulabilirsin.
3. **Pencere veya ekran seç…** düğmesine bas. macOS seçicisinde yalnızca göstermek istediğin içeriği seç. macOS 15.0 ve 15.1’de tek pencere seçilebilir. Ekran seçimi 15.2 ve üzerindedir.
4. Minik ekranda seçimin ve imleç görünür. **Durdur** düğmesi anında özgün çizime döner. Seçim sırasında **İptal** ile vazgeçebilirsin.

Görüntü masaüstündeki gerçek kartta gösterilir. Ayarlar, Hub ve katalogda minik ekran çizimi korunur. Aynı anda bir kart yansıtabilir. Tam ekran seçtiğinde kişisel bildirimler de minik ekranda görünebilir. Özel içerik için yalnız ilgili pencereyi seç. Ekranda tekrar eden görüntüleri önlemek amacıyla kartın kendi küçük LCD bölgesine denk gelen alan yerel bir maske ile kapatılır. Bu bölgenin önüne gelen pencereler de orada kısmen gizlenebilir.

Orbit, [macOS içerik seçicisini](https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker) kullanır. [Apple’ın seçim bazlı izin açıklaması](https://developer.apple.com/videos/play/wwdc2023/10053/?time=629) oturumun sınırlarını anlatır. Desk otomatik ekran erişimi istemez, pencere listesini toplamaz, ses veya mikrofon kullanmaz. Kareler bellekte işlenir. Ekran görüntüleri ve seçim bilgileri dosyaya, bir hesaba veya arkadaşlara aktarılmaz. Oturum açılışta geri yüklenmez.

Kart tamamen örtülünce, kaldırılınca, görünüm değiştirince, ekran kilitlenince, Mac uyuyunca veya ekran düzeni değişince oturum sonlandırılır. Yeniden başlatmak için tekrar seçim yap. Korumalı video, erişim kısıtları veya gizlenmiş bir pencere boş görüntüye ya da kesintiye yol açabilir. Kartın görünür kaldığını kontrol et ve yeniden seç. Orbit izinleri kendi başına değiştirmez.

## Çizim ve hareket

- Desk çiziminde saatin ibreleri Mac saatini gösterir. Pil bilgisi ölçülebiliyorsa minik ekranın sağ üstünde yer alır. Adaptör harici güce göre görünür. **Saat ve pil bilgisi** seçeneği kartın altına okunaklı bir şerit ekler.
- Fincanın üzerinde küçük bir alanda üç ayrı buhar şeridi kıvrılır. İmleci fincanın iki yanına yaklaştırdığında buhar yön değiştirir. **Kahve buharını canlandır** kapalıyken, Hareketi Azalt veya Düşük Güç Modu açıkken sabit çizim kullanılır. Masa ve klavye buharın her karesinde tekrar çizilmez.

![Solda yerel Desk çizimi, sağda sentetik bir sayaç karesinin ekran düzlemine yansıtılması](Previews/DeskProjection-Fixture.png)

*Görsel doğrulama için SwiftUI ile üretilmiş kartlar. Sağdaki sentetik sayaç karesi görüntü yönünü, oranları ve ekran kenarlarını kontrol etmek için kullanıldı. Gerçek ekran erişimi açılmadı.*

## Sınırlar ve doğrulama

Video en fazla 376 × 248 pikseldir. Akış başlangıcında Düşük Güç Modu veya Hareketi Azalt açıksa en fazla 3 fps, diğer durumlarda 8 fps istenir. ScreenCaptureKit kuyruğu üç karedir. Ana iş parçacığına geçmeyi bekleyen en fazla bir dönüştürülmüş kare tutulur. Buhar 64 × 84 noktalık alanda en fazla 20 fps hedefler. Örnek sayısı, video boyutu ve kuyruk derinliği sabittir. İşlem ve bellek yükü geçen süreyle artmaz.

`swift test --filter DeskAnimationTests` görüntü oranını, ikinci ekranın negatif konumunu, maske hesabını, ses ve görüntü sınırlarını, görünmeyen kartta izin akışının başlamamasını ve buharın hareketini doğrular. Bu testler gerçek ekranı yakalamaz.

Gerçek ekran için isteğe bağlı kabul kontrolünde hassas bilgi içermeyen bir pencere seç. Minik ekranda imlecin ve pencere içeriğinin değiştiğini kontrol et. **Durdur** düğmesinin çizime dönmesini, ardından yeni oturumda kart tamamen örtülünce paylaşımın kesilmesini ve kart tekrar görünür olduğunda seçimin yenilenmesini doğrula.
