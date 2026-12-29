# Orbit özellik teslimi

Her yeni özellik için aşağıdaki sırayı izle.

1. **Product** kullanıcıya ne kazandırdığını, nasıl kullanılacağını ve sınırlarını Markdown olarak yazar.
2. **Design Studio** [tanıtım şablonuna](Docs/Showcase/Sablon.md) göre son Markdown düzenini, özelliği gösteren görseli ve kullanım örneğini hazırlar. Görsellerde örnek veri kullanır.
3. **Engineering** özelliği ve tanıtım dosyalarını birlikte inceler. İlgili testleri ve paket doğrulamasını çalıştırır. Etkilenen platformları ve doğrulanamayan noktaları kaydeder.
4. **Engineering** yalnızca ilgili dosya ve değişiklikleri seçer. Her özellik için ayrı, çalışır bir commit hazırlar. Özel verileri, hesap ve cihaz kimliklerini, sırları, makineye özel yolları, kurulum kayıtlarını ve derleme çıktılarını Git dışında tutar.
5. **Engineering** onaylanan değişiklikleri normal push ile GitHub'a aktarır. Yerel teslim SHA'sını ve uzak `main` SHA'sını karşılaştırır. Geçmişi zorla değiştirmez.
6. **Engineering** [yerel teslim kontrolüyle](Scripts/DeveloperUpdate/README.md) bu Mac'teki kurulu kopyayı doğrular. Bekleyen güncellemeyi ve engelini açıkça bildirir. Aktif ya da duraklatılmış oturumu sonlandırmaz.
