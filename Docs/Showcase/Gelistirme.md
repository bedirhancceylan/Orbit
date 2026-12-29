# Geliştirici notları

[Ink 01](README.md) · [İlk kullanım](Baslangic.md) · [Windows](Windows.md) · [Masaüstü](Masaustu.md) · [Klasik kartlar](Klasik.md) · [Kurulum ve kayıtlar](Kurulum.md)

## Derleme ve paketleme

Mac istemcisi SwiftUI ve AppKit, Windows istemcisi Java 17 ve Swing kullanır. Mac’te paketi `bash Scripts/build.sh` ile oluşturup `bash Scripts/verify.sh` ile doğrulayabilirsin. Windows’un taşınabilir paketini macOS veya Linux’ta kurulu JDK ile `bash Windows/portable.sh` üzerinden oluşturabilirsin. Java ortamını içeren Windows paketi için Windows’ta `Windows/build.ps1` betiğini kullan.

## Projeden otomatik güncelleme · macOS

Kişisel geliştirici yardımcısı yalnızca kurulduğu Mac’te çalışır. Güncellemeleri Orbit projesinden alır. Standart DMG kurulumu bu yardımcıyı etkinleştirmez.

[Geliştirici kurulum betiği](../../Scripts/DeveloperUpdate/setup.sh) · [Mac’te güncelleme](../Distribution.md) · [Windows’ta güncelleme](Kurulum.md#kayitlar)

## Önizlemeler ve doğrulama

Katalog önizlemeleri örnek verilerle üretilir. Bir kartın çizim testinden geçmesi canlı hesap, gerçek aygıt veya izin akışının çalıştığını doğrulamaz. Test ortamını ve denenen senaryoları doğrulama raporundan kontrol et.

Kapakta ve sessiz kesitte macOS için SwiftUI ile çizilen kartlar yer alır. Windows görselleri, taşınabilir paketin JAR dosyasından macOS’ta headless modda üretildi. Windows masaüstündeki etkileşimler bu önizlemelerde sınanmadı.

[Derleme ve paketleme](../Distribution.md) · [Doğrulama kapsamı](../Validation.md) · [Performans](../Performance.md) · [Windows derlemesi](../../Windows/README.md)
