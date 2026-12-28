# Orbit ile Bugünün Üçü

İlk üç iş otomatik sabitlenir. Dördüncü iş **Diğer görevler** içinde kalır. İğneyle seçim değiştir. Satır menüsünden işlerin sırasını düzenle, bir işi yarına bırak veya odak oturumu başlat. Kutucuğa tekrar basarak tamamlamayı geri alabilirsin. Tamamlanan son 20 iş geçmişte gösterilir. Erteleme yerel takvimde ertesi günün başlangıcına göre yapılır.

**Ders** alanına yazdığın ad, görev üzerinden başlattığın 25 veya 50 dakikalık [Ders Odak](Focus.md) turunun konusu olur. Bu alan boşsa yerel görev adı kullanılır. Anımsatıcılar’dan bağlanan bir görev için özel başlık yerine “Anımsatıcı” yazılır. Katalogda ders adını aradığında eşleşen yerel görevler için Bugünün Üçü kartını bulabilirsin.

Varsayılan liste yereldir. İstersen her oturumda **Anımsatıcılar’a bağlan** ile EventKit erişimi isteyebilirsin. macOS izin ayarı bağlantıyı kesince kendiliğinden değişmez. Orbit, seçilebilecek en fazla 200 açık görevi ve bağlantılı öğeleri gösterir. Uzak görev başlığı yerel düzene yazılmaz. Eşleştirme için görev kimliği saklanır. Tamamlamak ve geri almak onay gerektirir. Kaynak arada değişmişse veya kayıt başarısızsa Orbit kendi tamamlanma durumunu değiştirmez. Erteleme ve listeden ayırma yalnız Orbit’i etkiler.

## Doğrulama

`swift test --filter StudyTests` yerel görevleri eski kayıt biçiminden yüklemeyi, konu aramasını, görev sınırını, gün değişimini, izin durumlarını ve uzak kayıt çakışmasını sınar. Testler geçici veriler kullanır. Gerçek izin iptali ve bulut eşitlemesi bu testlerin dışında kalır.

Teknik başvuru için Apple’ın [EventKit izinleri](https://developer.apple.com/documentation/eventkit/accessing-the-event-store) belgesine bakabilirsin.
