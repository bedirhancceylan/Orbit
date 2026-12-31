# Kurulum, kayıtlar ve güncelleme

[Ink 01](README.md) · [İlk kullanım](Baslangic.md) · [Windows](Windows.md) · [Masaüstü](Masaustu.md) · [Klasik kartlar](Klasik.md)

## Mac’e kurulum

macOS 15 veya daha yeni bir sürümde, Apple Silicon ya da Intel işlemcili Mac’inde **Orbit.dmg** dosyasını aç. Orbit’i **Applications** klasörüne sürükle, disk imajını çıkar ve uygulamayı oradan aç. Yerel inceleme paketinde Developer ID imzası ve Apple noter onayı bulunmadığından Gatekeeper başka bir Mac’te açılışı engelleyebilir.

[Mac kurulum rehberi](../Distribution.md)

## Windows’ta başlangıç

ZIP dosyasının tamamını ayıkla. **Orbit-Windows-Portable.zip** için Java 17 veya daha yenisini kullan ve **Orbit.cmd** dosyasını aç. Kendi Java ortamını içeren **Orbit-Windows.zip** paketinde **Orbit.exe** dosyasını çalıştır.

[Windows kurulumu ve özellikleri](../../Windows/README.md)

<a name="kayitlar"></a>

## Yerel kayıtlar

Düzenin ve çalışma geçmişin kullandığın bilgisayarda kalır. Mac ve Windows arasında otomatik eşitleme yok.

[Mac’te ilk açılış ve kayıtlar](../Distribution.md) · [Windows’ta çalışma verileri](../../Windows/README.md) · [Çalışma geçmişi](Baslangic.md#gecmis)

## Güncelleme · macOS ve Windows

Mac’te en kolay yol katalogdaki **Yeni sürüm mevcut** düğmesidir. Orbit güncellemeyi indirir, doğrular ve kendini yeniden açar. Mac parolan istenmez.

Elle kurmak istersen önce Orbit’ten çık ve çalışma verilerini yedekle. Mac’te yeni DMG’yi aç, Orbit’i **Applications** klasörüne sürükle ve Finder sorarsa **Değiştir**’i seç. Windows’ta yeni ZIP’i ayrı bir uygulama klasörüne ayıkla. Kayıtlarının bulunduğu `%LOCALAPPDATA%\Orbit` klasörünü silme.

[Mac’te güncelleme](../Distribution.md) · [Windows’ta kayıtlar](../../Windows/README.md)

## Bağlantılar ve gizlilik · macOS ve Windows

Yerel görevlerin ve sayaçların için bir arkadaş sunucusuna bağlanman gerekmez. Orbit yeni sürümü denetlemek ve [etkin kurulumları saymak](../Network.md#etkin-kurulum-sayımı) için GitHub’a bağlanır. Sayıma katılmak istemezsen **Ayarlar → Gizlilik** bölümünden kapat. Hava tahmini istediğinde seçtiğin konumun bilgileri hava hizmetine gönderilir. Dosya yolları ve notlar bilgisayarında saklanır. Notlara parola veya erişim anahtarı yazma.

[Mac bağlantıları](../Network.md) · [Hesaplar](../Accounts.md) · [Windows kayıtları](../../Windows/README.md)

---

[Geliştirici notları](Gelistirme.md) · [Doğrulama kapsamı](../Validation.md)
