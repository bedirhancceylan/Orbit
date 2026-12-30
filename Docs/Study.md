# Orbit ile Bugünün Üçü

İlk üç iş otomatik sabitlenir. Dördüncü işi eklediğinde **Hangisinin yerine?** sorusunu görürsün. Bir satır seçersen önceki iş **Diğer görevler** bölümüne geçer. **Vazgeç**’i seçersen ilk üç satır korunur ve yeni iş diğer görevlerde kalır.

Satır menüsünden işleri sırala veya bir işi yarına bırak. Erteleme, yerel takvimde yarının başlangıcına göre yapılır. Kutucuğa tekrar basarak tamamlamayı geri alabilirsin. Tamamlanan son 20 iş geçmişte gösterilir.

## Bir işle çalış

Yerel bir görevde **Bu işle çalış**’ı seç, süreyi belirle ve **Başlat**’a bas. **Ders** alanına yazdığın ad [Ders Odak](Focus.md) turunun konusu olur. Bu alan boşsa yerel görev adı kullanılır. Katalogda ders adını aradığında eşleşen yerel görevler için Bugünün Üçü kartını bulabilirsin.

### Kayıtlı planı kullan

**Kayıtlı plan** satırında ilk süre çalışma, ikincisi moladır. Örneğin 25 dakika 30 saniye çalışma ve 7 dakika 30 saniye mola ayarladıysan **Başlat**’a bastığında iki süre de saniyesiyle korunur.

Bir kez farklı çalışmak için 25/5, 50/10 veya 90/15 dakika seçeneklerinden birini seç. **Yalnız bu tur** yazısı, değişikliğin sonraki tura taşınmayacağını gösterir. Kayıtlı planın 90/15 ise aynı seçeneği listede bir kez görürsün. **Vazgeç** ile tur başlatmadan çıkabilirsin.

## Oturumluk not

Yerel görevin menüsünde **Nerede kaldım?**’ı aç. En fazla 200 karakter yaz ve **Bu oturumda tut**’u seç. Aynı görevdeki not simgesi ile yazdığını okuyabilir, değiştirebilir veya silebilirsin. Not çalışma geçmişine ya da kaydedilen masaüstü düzenine eklenmez. Ekran kilitlendiğinde, Mac uyuduğunda, görevi sildiğinde veya Orbit kapandığında temizlenir.

[Örnek görev, odak turu ve not simgesi](Showcase/cards/01-bugunun-ucu.md)

## Anımsatıcılar

Varsayılan liste yereldir. İstersen her oturumda **Anımsatıcılar’a bağlan** ile EventKit erişimi isteyebilirsin. macOS izin ayarı bağlantıyı kesince kendiliğinden değişmez. Orbit, seçilebilecek en fazla 200 açık görevi ve bağlantılı öğeleri gösterir. Uzak görev başlığı yerel düzene yazılmaz. Eşleştirme için görev kimliği saklanır. Tamamlamak ve geri almak onay gerektirir. Kaynak arada değişmişse veya kayıt başarısızsa Orbit kendi tamamlanma durumunu değiştirmez. Erteleme ve listeden ayırma yalnız Orbit’i etkiler.

## Doğrulama

`swift test --filter StudyTests` yerel görevleri eski kayıt biçiminden yüklemeyi, konu aramasını, görev sınırını, gün değişimini, izin durumlarını ve uzak kayıt çakışmasını sınar. Testler geçici veriler kullanır. Gerçek izin iptali ve bulut eşitlemesi bu testlerin dışında kalır.

Teknik başvuru için Apple’ın [EventKit izinleri](https://developer.apple.com/documentation/eventkit/accessing-the-event-store) belgesine bakabilirsin.
