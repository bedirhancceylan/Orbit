# Orbit 4.4.0 · Derleme 15

29 Aralık 2026 · Apple Silicon Mac · Geçici kullanıcı dizinleri ve örnek veriler

## İşlev ve paket kontrolleri

| Kapsam | Sonuç |
| --- | --- |
| Swift | 308 XCTest geçti. 116 katalog görünümü, 27 ana kartın Türkçe ve İngilizce adları, dört yeni Seçki kartı, PDF Paketi, Palet ve Yakınlar sınandı. |
| Codex CLI | Sistem ve kullanıcı uygulama klasörlerindeki aday sırası doğrulandı. ChatGPT ile gelen imzalı CLI, ağ erişimi kapalı ve oturum dizini boşken çalıştı. |
| Mac masaüstü | Dar pencere, koyu görünüm, arama, favoriler, dört kartı birlikte ekleme ve katalog kapalıyken kilitli kartın ayarları kontrol edildi. Metin Merceği, Dosya İskelesi ve klasik dosya kartına örnek dosya bırakma benzetiminde özgün veri korundu. |
| Mac paketi | Geçici universal uygulamada arm64 ve x86_64 dilimleri vardı. Ad hoc imza, DMG yerleşimi ve içindeki uygulamanın kopyası doğrulandı. İki açılışta eski düzenin 24 kart kimliği ve yedeği korundu. 66 görüntünün bölge kontrollerinde uyarı çıkmadı. Bu kontrol yazıların doğruluğunu ölçmez. |
| Windows | macOS üzerinde JDK 25.0.3 ile Java 17 hedefi için 13 test programı, taşınabilir JAR’ın `--self-test` ve `--preview` kipleri geçti. 46 görünüm, 4 ölçek, 5 genişlik, 14 hareketli önizleme, 9 simge boyutu ve 86 etkileşim kontrol edildi. |
| Yakınlar | Mac ve Java testlerinde onay, kişi başına paylaşım, çalışma ve mola önceliği, durumun zaman aşımı, çevrimdışı üç kişi, gönderim sınırı ve yeniden bağlanınca durum kaldırma sınandı. Özel hesap akışı ayrıca yerel test sunucusunda çalıştırıldı. |

## Köşeler ve hareket

[Köşe testinde](../../Scripts/QA/InkCorners.swift) 16 kart sıvı cam yüzeyde, Ders Odak ayrıca diğer beş yüzeyde sınandı. %75, %100 ve %125 ölçekler, seçili ve seçilmemiş durumlar ile 1× ve 2× çizimler toplam 252 kombinasyon oluşturdu. Konturun dışında incelenen 6.993.672 pikselde sızıntı bulunmadı. 1× görüntüler WindowServer’dan, 2× görüntüler ekran dışındaki AppKit çiziminden alındı.

[Hareket kaydında](../../Scripts/QA/InkMotionQA.swift) 144 Hz ekrandaki tek bir test penceresinde sekiz kart birlikte çalıştı. Yaklaşık dört saniyede 374 kare kaydedildi. Video kodlayıcı kare düşürmedi. Aşağıdaki değerler kayıtta ölçülen görünür değişimlerdir.

| Alan | Saniyedeki değişim | Ortanca aralık | 95. yüzdelik |
| --- | ---: | ---: | ---: |
| Ağ, müzik, yağış, servis ve AI Limitleri | 91,85 | 11,41 ms | 14,95 ms |
| Ders Odak ve sayaç | 89,88 | 12,36 ms | 15,10 ms |
| Pil | 67,72 | 11,04 ms | 14,95 ms |

Ayrı bir iki saniyelik ölçümde görünür sayaç saniyede 144 ekran saati güncellemesi aldı. Gizli ve duraklatılmış durumlarda bu sayı sıfırdı. Hareketi Azalt açıkken saniyede bir güncelleme yapıldı. Kısa ölçümlerin sonuçları cihaz yüküne ve ekran hızına bağlıdır.

50 Hızlı erişim açılışı, 50 profil değişikliği, 50 veri güncellemesi ve beş arama kontrolü tamamlandı. Isınma turu dahil izlenen 366 pencere ve 376 hosting view serbest bırakıldı.

## Kapsam sınırları

Dosya bırakma testinde uygulamanın kendi test penceresi ve özel bir sürükleme panosu kullanıldı. macOS bu benzetimde `sandbox_extension_consume` uyarısı verdi. Üç hedef de örneği kabul etti. Finder’dan gerçek bir dosyayı elle sürükleme ayrıca doğrulanmadı.

Bu turda fiziksel Windows masaüstü, Intel Mac veya Retina ekran kullanılmadı. Kişisel hesaplarla giriş yapılmadı. Yakınlar testlerinde dış hizmete yeni bir ileti gönderilmedi. [Tanıtım videosu](../Showcase/assets/next/ornek.mp4) örnek verilerle hazırlanmıştır. Hareket ölçümü ayrı bir test penceresinden alınmıştır.

[Doğrulama geçmişi](../Validation.md) · [Performans testleri](../Performance.md) · [Windows testleri](../../Windows/README.md)
