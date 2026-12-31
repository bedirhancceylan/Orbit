# Yerel Git durumu ve sistem komutları

macOS · [Kart dizini](README.md#kartlar) · [Kart ekle ve düzenle](Arayuz.md)

<img src="assets/screens/yerel-komutlar.png" width="320" alt="Örnek feature/atlas dalında üç staged dosya, iki untracked dosya ve bir çakışma görünüyor.">

*Orbit Design Studio · Örnek verilerle hazırlanmış macOS katalog tasarımı.*

## Commit öncesi dalı kontrol et

1. **Yerel Git durumu** kartını ekle. **Klasör seç** ile güvendiğin bir yerel Git deposunu aç.
2. Dal adını, değişiklikleri ve son dört commit’i incele. Örnekte `feature/atlas` dalında commit için hazırlanmış üç dosya, Git’in izlemediği iki dosya ve bir çakışma var.
3. Çakışmayı kendi düzenleyicinde gider. Karta dönüp **Yenile**’yi seç.

Kart uzak depoya bağlanmaz. Uzak dalla ilgili sayılar varsa yerel referanslara dayanır. **Kısmi sonuç** uyarısı gördüğünde tüm değişikliklerin listelendiğini varsayma.

## Sistem çıktısını izle

**Sistem komutları** kartında **Komut seç**’e tıkla. Örneğin `sw_vers` ile macOS sürümünü görebilirsin. **Elle**’yi seçip **Çalıştır**’a tıklarsan komut bir kez çalışır. Tekrar için 5, 15 veya 60 saniyeyi seç. **Durdur** ile bitir. Kart yalnızca önceden belirlenmiş dokuz salt okunur komutu çalıştırır.

## Çöp Sepeti’ni kontrol et

**Çöp Sepeti** kartında **Öğeleri say**’a tıkla. macOS bir kez Finder için izin sorar. Kart sayıyla birlikte ne zaman sayıldığını da gösterir. Dairesel ok yeniden sayar. İzin kapalıysa **İzni aç** Otomasyon ayarlarını açar. İçeriği görmek için **Finder’da aç**’ı seç.

[Klasik kartlar ve araçlar](Klasik.md#gelistirme) · [Çalışma alanı ve araçlar](../Work.md) · [Kart kataloğu](../Catalog.md)
