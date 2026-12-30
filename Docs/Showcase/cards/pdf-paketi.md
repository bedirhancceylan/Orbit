# PDF Paketi

**macOS** · [Dosya İskelesi](dosya-iskelesi.md)

## Görselleri ve PDF’leri tek dosyada topla

Bir raporun kapağı görsel, ana metni PDF, son grafiği yine görselse üçünü aynı dosyada birleştirebilirsin.

<img src="../assets/next/dosya-iskelesi.webp" width="520" alt="Dosya İskelesi’nde üç örnek öğeden ikincisi seçili. Üç nokta düğmesi İskele seçenekleri menüsünü açar.">

*macOS · PDF Paketi’ne Dosya İskelesi üzerinden ulaşılır · [İngilizce görünüm](../assets/next/dosya-iskelesi-en.webp)*

1. Görselleri ve korumasız PDF’leri aynı iskeleye bırak.
2. **İskele seçenekleri → PDF Paketi…** yolunu izle. Dosyaları seç. **Yukarı** ve **Aşağı** ile bu PDF’deki sıralarını düzenle. İskeledeki sıra değişmez.
3. **Paketi kontrol et** görünümünde her dosyanın çıktıdaki sayfa aralığını incele. Bir kaynağı seçtiğinde ilk ve son sayfanın örneğini görürsün. Tek sayfalık kaynakta bir örnek yeterlidir.
4. Dışarıda kalan öğe varsa nedenini kontrol et. Bu öğeleri eklemeden ilerlemek istiyorsan **Seçilenlerle sürdür**’ü seç. Seçimi veya sırayı değiştirirsen yeniden onaylaman gerekir.
5. **Yeni PDF kaydet…** ile kullanılmayan bir dosya adı ve kayıt konumu seç. **Kaydet**’e bas.

### Örnek paket

Üç kaynağın sırası başlangıçta A, B, C olsun. B’yi seç ve bir kez **Yukarı**’ya bas. Altı sayfalık yeni PDF’nin sırasını şu tablodan kontrol edebilirsin.

| Kaynak | Kaynaktaki sayfa sayısı | Yeni PDF’deki sayfalar |
| --- | ---: | ---: |
| B | 1 | 1 |
| A | 3 | 2–4 |
| C | 2 | 5–6 |

Birleştirme Mac’inde yapılır. Kaynak dosyalar korunur. Şifreli, kilitli veya kopyalamaya izin vermeyen PDF’ler bu işlem için kullanılamaz. Orbit yalnızca yeni bir PDF kaydeder. PDF sayfaları göründükleri haliyle işlenir. Formlar ve dosya ekleri yeni belgeye taşınmaz.

### PDF Paketi’nin sınırları

| Kapsam | Sınır |
| --- | --- |
| Girdi | Raftaki ilk 16 uygun yerel dosya |
| Dosya boyutu | Dosya başına 24 MiB, toplam 96 MiB |
| Çıktı | En fazla 120 sayfa |
| Görsel | İlk kare en fazla 48 MP, uzun kenar en fazla 2.400 px |

İskelede 48 öğe tutabilirsin. Desteklenmeyen, okunamayan veya sınırı aşan öğelerin neden dışarıda kaldığını listede görebilirsin. Uygun bir sayfa seçilmediyse kaydetme açılamaz.

---

[Kart rehberi](../README.md#kartlar) · [Dosya İskelesi](dosya-iskelesi.md) · [Kart ayarları](../Arayuz.md)
