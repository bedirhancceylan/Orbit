# Yerel Git durumu ve sistem komutları

macOS · [Kart dizini](README.md#kartlar) · [Kart ekle ve düzenle](Arayuz.md)

<img src="assets/screens/kart-gorunumu-m056.webp" width="320" alt="Örnek feature/atlas dalında üç staged, bir unstaged ve iki untracked dosya var. Altta son commit’ler sıralanıyor.">

*Orbit’in macOS kartı · Örnek veriler.*

## Commit öncesi dalı kontrol et

1. **Yerel Git durumu** kartını ekle. **Klasör seç** ile güvendiğin bir yerel Git deposunu aç.
2. Dal adını, değişiklikleri ve son commit’leri incele. Örnekte `feature/atlas` dalında commit için hazırlanmış üç dosya, hazırlanmamış bir değişiklik ve Git’in izlemediği iki dosya var.
3. Çakışan dosya varsa kart bunu sayıların üstünde ayrıca yazar. Çakışmayı kendi düzenleyicinde gider. Kart dakikada bir kendiliğinden okur, hemen görmek için **…** menüsünden **Yenile**’yi seç. Başka bir depo seçmek de aynı menüdedir.

Kart uzak depoya bağlanmaz. **2 önde** gibi uzak dalla ilgili bilgiler son fetch’teki duruma dayanır. **Kısmi sonuç** uyarısı gördüğünde tüm değişikliklerin listelendiğini varsayma.

## Mac’ine soru sor

**Sistem komutları** kartı dokuz soruyla açılır. Örneğin **macOS sürümü**’ne tıklayınca `sw_vers` bir kez çalışır ve yanıt kartta büyük olarak görünür. Başka bir soru için karttaki ada tıkla. Üç nokta menüsünde komutun tam çıktısı ve 5, 15 veya 60 saniyelik tekrar var. Tekrarı **Çalıştır** ile başlat, **Durdur** ile bitir. Kart yalnızca önceden belirlenmiş dokuz salt okunur komutu çalıştırır.

## Çöp Sepeti’ni kontrol et

**Çöp Sepeti** kartında **Öğeleri say**’a tıkla. macOS bir kez Finder için izin sorar. Kart sayıyla birlikte ne zaman sayıldığını da gösterir. Dairesel ok yeniden sayar. İzin kapalıysa **İzni aç** Otomasyon ayarlarını açar. İçeriği görmek için **Finder’da aç**’ı seç.

[Klasik kartlar ve araçlar](Klasik.md#gelistirme) · [Çalışma alanı ve araçlar](../Work.md) · [Kart kataloğu](../Catalog.md)
