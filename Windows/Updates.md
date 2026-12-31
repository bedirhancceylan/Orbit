# Orbit Windows sürüm kanalı

Kullanıcı adımları [Windows kılavuzunda](README.md#yeni-sürüm-mevcut) yer alır. Bu belge paket hazırlama, doğrulama ve kurtarma içindir.

## Paket hazırlama

Windows uygulama imajı için `Windows/build.ps1`, Java 17 ve üzerini kullanan taşınabilir paket için `Windows/portable.sh` çalışır. Her ikisi de aşağıdaki değerleri okuyup `Orbit.jar` içine `META-INF/orbit-update.properties` kaydı yazar.

| Değer | Kaynak |
| --- | --- |
| product | `local.kiyi.desktop.windows` |
| version | `Resources/Info.plist` içindeki `CFBundleShortVersionString`, yayında son bölümü build olur |
| build | `ORBIT_BUILD_NUMBER`, artan tam sayı, uygulama imajında en çok beş basamak |
| pin | `ORBIT_UPDATE_PUBLIC_KEY`, 32 ham Ed25519 açık anahtar baytının standart, dolgulu Base64 gösterimi |

Açık anahtar boşsa kanal kapalıdır. Otomatik denetim ve menü görünmez. Anahtar tanımlıysa eksik ya da biçimi geçersiz bir alan derlemeyi durdurur. Özel anahtar bu adımlara verilmez. İlk kurulum güvenilir bir paket gerektirir. Anahtar değişikliği ayrı bir güvenilir kurulumla yapılır.

## Ortak GitHub yayını

Mac paketiyle aynı kararlı yayında etiket `orbit-mac-B` olmalı. B, iki platformda kullanılan aynı build numarasıdır. GitHub’daki en son kararlı yayına hem `Orbit-Windows.zip` hem `Orbit-Windows.json` eklenir. Yalnızca kaynak kodu göndermek güncelleme başlatmaz.

- ZIP, Windows üzerinde `build.ps1` ile üretilen tek bir `Orbit` klasörü içerir. İçinde `Orbit.exe`, `app/Orbit.cfg`, `app/Orbit.jar`, `runtime/bin/javaw.exe` ve `runtime/bin/server/jvm.dll` bulunur. Platform imzası uygulanıyorsa önce tamamlanır. Arşivin son hâli için boyut ve SHA-256 hesaplanır.
- UTF-8 JSON içeriğinde `schema` 1, `product` yukarıdaki değer, `build` B, `version` paket sürümü, `archive` tam olarak `Orbit-Windows.zip`, `byteCount` bayt sayısı, `sha256` 64 küçük harfli onaltılık karakterdir. Sayısal alanlar tırnaksız tam sayı olmalı.
- İmzalama hizmeti içerik baytlarını Ed25519 ile imzalar. Dış JSON iki standart Base64 dizesinden oluşur. `payload` orijinal içerik baytlarını, `signature` 64 imza baytını taşır. Zarf için 16 KiB, ZIP için 192 MiB ve açılmış dosyalar için toplam 640 MiB sınırı vardır.
- [Manifest adresi](https://github.com/bedirhancceylan/Orbit/releases/latest/download/Orbit-Windows.json) sabittir. ZIP adresini istemci doğrulanmış B değerinden `/bedirhancceylan/Orbit/releases/download/orbit-mac-B/Orbit-Windows.zip` olarak üretir. Yalnızca ilgili GitHub yayın yollarına ve `release-assets.githubusercontent.com` üzerindeki yayın varlıklarına HTTPS yönlendirmesi kabul edilir. Kullanıcı verileri, cihaz veya hesap kimlikleri isteğe eklenmez.

## Kurulum ve kurtarma

Sürüm bildirimi yalnızca geçerli imzalı ve daha yüksek build numaralı bir sürüm için görünür. Kullanıcı güncellemeyi seçtiğinde uygulama ZIP boyutunu, özetini, dosya yollarını ve içindeki JAR’ın kimliğini, sürümünü ve anahtarını denetler. İndirilen dosyaların içeriğini doğrulamadan yeni uygulamayı çalıştırmaz. Yükleyici [Java Signature](https://docs.oracle.com/en/java/javase/17/docs/api/java.base/java/security/Signature.html) ile manifesti doğrular. Windows Authenticode doğrulaması ayrıca yapılmaz.

- Dosyalar, kullanıcının yazabildiği ve sahibi olduğu yerel kurulumun yanında hazırlanır. Uygulama dizini kullanıcı kayıtlarından ayrı olmalı. Ağ yolları, bağlantılar, bilinmeyen kök dosyaları ve yazma hataları kurulumu engelleyebilir. Yetki yükseltilmez.
- Taşınabilir sürüm, imzalı ZIP’in `Orbit/app/Orbit.jar` dosyasını alır. Mevcut `Orbit.cmd`, kurulu Java ve komşu dosyalar kalır. Kendi çalışma ortamını içeren sürümde uygulama klasörünün adı `Orbit` kalmalıdır.
- Kurulu JAR’ın kopyası ayrı bir yardımcı süreçte çalışır. ZIP’i yeniden doğrular ve ayrı bir hedefe açar. Canlı ve diskteki oturumlar, kayıt sonucu ve tek örnek kilidi kontrol edilir. Orbit kapanmadan dosyalar değiştirilmez. Kayıt klasörüne yeni paket açılmaz.
- [Atomik taşıma](https://docs.oracle.com/en/java/javase/17/docs/api/java.base/java/nio/file/Files.html) desteklenmiyorsa dosyalar kopyalanarak zorlanmaz. İki ayrı taşıma arasında eski paket kurtarma klasöründe tutulur. Son dosya denetimi, başlatıcı öz sınaması veya açılış başarısız olursa ve yeni süreç kapalıysa önceki paket geri yüklenmeye çalışılır. Canlı bir uygulama zorla kapatılmaz.
- Başarılı yeniden açılıştan sonra da eski uygulama `.orbit-update-<kimlik>/previous` veya `previous.jar` olarak kalır. Eski uygulamanın ya da geçici dosyaların gerektiği durumlarda bu klasörü koru. Elle kurtarmada tüm Orbit pencereleri kapalıyken önceki imajı eski adı `Orbit` ile veya önceki JAR’ı `Orbit.jar` olarak özgün yerine döndür. `%LOCALAPPDATA%\Orbit` altındaki kullanıcı verilerini değiştirme.

## Doğrulama

`Windows/tests/orbit/UpdateTest.java` geçici bellek anahtarları ve çalıştırılmayan örnek ZIP dosyalarıyla imza, kaynak, bozuk içerik, sürüm, iki paket düzeni, kayıt kilidi, oturumlar ve iki geri alma aşamasını çevrimdışı sınar. Paketleme betikleri aynı testi ve paketli başlatıcının `--self-test` kontrolünü çalıştırır.

Gerçek Windows kabulünde iki kullanıcı kurulumunda ayrı ayrı şu akışı uygula. Daha eski build ile başla. Çalışan ve duraklatılmış sayaçların yeni sürümde sürdüğünü, göreve bağlı oturumda güncellemenin beklediğini kontrol et. Kaydetme engelini ve kısıtlı klasörü de dene. Oturum bittikten sonra güncelle, masaüstünün tekrar açıldığını ve kayıtların korunduğunu doğrula. Başlatma hatasında önceki paketin geri geldiğini ve kartların kaldığını denetle.
