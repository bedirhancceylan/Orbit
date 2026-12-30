# Orbit özellik teslimi

Her yeni özellik için aşağıdaki sırayı izle.

1. **Product** kullanıcıya ne kazandırdığını, nasıl kullanılacağını ve sınırlarını Markdown olarak yazar.
2. **Design Studio** [tanıtım şablonuna](Docs/Showcase/Sablon.md) göre son Markdown düzenini, özelliği gösteren görseli ve kullanım örneğini hazırlar. Görsellerde örnek veri kullanır.
3. **Engineering** özelliği ve tanıtım dosyalarını birlikte inceler. İlgili testleri ve paket doğrulamasını çalıştırır. Etkilenen platformları ve doğrulanamayan noktaları kaydeder.
4. **Engineering** yalnızca ilgili dosya ve değişiklikleri seçer. Her özellik için ayrı, çalışır bir commit hazırlar. Özel verileri, hesap ve cihaz kimliklerini, sırları, makineye özel yolları, kurulum kayıtlarını ve derleme çıktılarını Git dışında tutar.
5. **Engineering** onaylanan değişiklikleri normal push ile GitHub'a aktarır. Yerel teslim SHA'sını ve uzak `main` SHA'sını karşılaştırır. Geçmişi zorla değiştirmez.
6. **Engineering** GitHub Actions sonucunu, etkilenen paketleri ve GitHub Releases sayfasını denetler. Yayın akışının kapsamadığı belge değişikliklerinde bağlantı ve görüntü kontrolleri yeterlidir.

## Çalışma alanı ve depolama

Bu kurallar Product, Design Studio, Engineering ve Product Owner için geçerlidir.

- Kalıcı kaynak GitHub'dır. Bu Mac'e uygulama, otomatik yerel güncelleyici veya kalıcı proje kopyası kurma. Önceki yerel teslim talimatı yalnızca kullanıcı açıkça yeniden etkinleştirirse geçerlidir.
- Her görevliye aynı anda tek iş ver. Çalışan bir görevliyi bölme. Teslimi denetleyip eksik varsa yalnızca aynı iş için revizyon iste.
- Mümkünse GitHub üzerinde çalış. Yerel araç gerekiyorsa sistemin geçici alanında göreve özgü bir dizin oluştur. Masaüstü, Belgeler ve bulutla eşitlenen dizinlerde kaynak kopyası, build, test veya geçici dosya oluşturma.
- macOS kontrollerinde proje kökünden `python3 -IB Tools/check.py space`, `test`, `test PublicUpdateTests`, `qa smoke`, `bench` veya `build` kullan. Araç her işlemden önce boş alanı denetler. 8 GiB altında yeni derlemeyi başlatmaz. Kaynakların geçici bir kopyasını çalıştırır ve çıkarken yalnızca kendi ürettiği kopyayı temizler. Çıktılarını saklamak gerekiyorsa işlemi ayrı, geçici bir alanda çalıştır.
- Görev kapanırken açık süreç ve bağlı disk kalmadığını denetle. GitHub'daki commit ile yerel teslimi ve gerekiyorsa özel arşivin SHA-256 değerini doğrula. Doğrulanmamış değişiklikleri, başka görevlinin dosyalarını, kullanıcı profilini veya bulut uygulamasının sistem klasörlerini silme. Yalnızca kendi geçici çalışma alanını kaldır ve kalan boş alanı bildir.
- Ücretli hizmet ve ücretli runner açma. Test ve build çıktıları arşivlenmez. Özgün teslim ve yerel değişiklikler gerekirse kullanıcıya ait paylaşılmayan arşive alınır. Hesap verileri ve sırlar repoya girmez.
