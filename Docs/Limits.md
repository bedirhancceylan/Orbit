# AI kullanım sınırları

Katalogda **Geliştirme → AI Limitleri** kartını masaüstüne ekle. Kartın başlığı sağlayıcının adıdır. Ona tıklayıp başka bir sağlayıcı seçebilirsin. Kısa dönemin kalan hakkı büyük yazar, daha uzun dönemler altında durur. Bir dönem bittiğinde yeri değişmez, yalnız rengi değişir. **Yenile**, **Kullanım sayfasını aç** ve oturum kapatma sağ üstteki **…** menüsündedir. Kart oturum dosyalarını veya editördeki konuşmaları taramaz. Eski token sayacı kaldırıldı.

## Codex

1. **ChatGPT ile giriş yap** düğmesine bas. [Kullanım dönemlerini karşılaştır](Showcase/cards/11-ai-limitleri.md). Orbit önce Codex uygulamasını, ardından `/Applications` veya `~/Applications` içindeki ChatGPT uygulamasıyla gelen Codex CLI’ı arar. Bazı bağımsız CLI kurulumları ve VS Code’un resmi uzantısı da desteklenir. Yalnızca OpenAI imzası doğrulanan program çalıştırılır. Uygun program bulunamazsa tarayıcı seçeneği kalır.
2. Tarayıcıdaki [ChatGPT oturumunu](https://learn.chatgpt.com/docs/auth) tamamla. Giriş akışını Codex yönetir. Orbit parolanı istemez ve API anahtarı almaz. Bu işlem sağlayıcıya bağlanır.
3. Kartta her dönem için kalan yüzdeyi görürsün. Bütün çubuklar sağlayıcının rengindedir. Yalnız %15’in altına inen dönem uyarı rengine geçer, listedeki yeri rengini değiştirmez. Sağlayıcı bir yenilenme zamanı bildirirse geri sayım her saniye ilerler. Yüzde yalnızca yeni bir ölçüm geldiğinde değişir. Süre dolunca ilgili dönemde **Yenileniyor** görünür. Diğer dönemi izlemeye devam edebilirsin.

### Mac’te eşzamanlama

Aynı Codex hesabını gösteren halkalar ve çubuklar tek bağlantıyı paylaşır. İlk kart görünür olduğunda Orbit limitleri okur. [Codex App Server](https://learn.chatgpt.com/docs/app-server) değişiklik bildirdiğinde açık kartlar birlikte güncellenir. Orbit ayrıca görünür kartlar için normalde dakikada bir doğrulama yapar. Son kartı gizlediğinde dinleme durur. Kartı tekrar açtığında veya Mac uykudan uyandığında Orbit güncel değerleri ister.

**Yenile** devam eden okumayı paylaşır. Bağlantı kesilirse Orbit yeniden denemeden önce bekler. Sağlayıcının belirttiği bekleme süresi de geçerlidir. Bir dönem yenilenirse veya o dönemin son doğrulanmış ölçümü 15 dakika eskirse eski oranın yerini **—** alır. Yeni değer gelene kadar kalan hak tahmin edilmez.

Saniyelik geri sayım Mac’in saatini kullanır. Başka bir uygulamadaki kullanımın ne zaman yansıyacağı Codex’in yeni bir ölçüm sağlamasına bağlıdır. Gerekirse [Codex kullanım sayfasına](https://chatgpt.com/codex/settings/usage) bakabilirsin.

Orbit [Codex App Server](https://learn.chatgpt.com/docs/app-server) ile yerel bir süreç üzerinden konuşur. Codex’in çalışma dizini ve `CODEX_HOME` değeri `~/Library/Application Support/Orbit-Codex` olur. macOS’un oturum açma anahtar zincirini bulabilmesi için `HOME` kullanıcının Mac’teki ana klasörü olarak kalır. Editördeki Codex oturum dizini ve ortam değişkenlerindeki API anahtarları devralınmaz. Orbit’te çıkış yalnızca bu ayrı oturumu hedefler.

### Girişten sonra kaydetme hatası

Tarayıcıda `persist_failed` veya `A default keychain could not be found` gördüysen güncel Orbit’i aç. Önceki giriş sekmesini kapat ve **AI kullanım sınırları → Codex → Tekrar dene** veya **ChatGPT ile giriş yap** üzerinden yeni bir giriş başlat. Önceki sürümde Codex’in ana klasörü yanlış ayarlanıyordu. Bu sorun nedeniyle macOS, mevcut anahtar zincirini bulamayabiliyordu.

Hata sürerse Spotlight’tan **Anahtar Zinciri Erişimi** uygulamasını aç. Oturum açma anahtar zincirinin mevcut ve kilidinin açık olduğunu kontrol et. [Apple’ın anahtar zinciri kılavuzuna](https://support.apple.com/tr-tr/guide/keychain-access/kyca2429/mac) göre sıfırlama kayıtlı parolaları silebilir. Bu hata için anahtar zincirini sıfırlama. **Tarayıcıda aç** seçeneğiyle limitlerini doğrudan tarayıcıdan da kontrol edebilirsin.

Orbit, [Codex’in `keyring` seçeneğini](https://learn.chatgpt.com/docs/auth) zorunlu tutar. Güvenli kayıt başarısız olursa oturum bilgilerini düz metin dosyasına yazmaz. Kart hata türünü gösterir ve sağlayıcının ham hata metnini saklamaz.

## Claude

Kart, Pro ve Max aboneliğinin **kalan** kullanımını gösterir. Haftalık hakkının %6’sını kullandıysan kartta %94 görünür. Oturum, haftalık ve hesabın bildiriyorsa modele özel limitler ayrı satırlardır.

### Mac’te bağlan

1. [Claude Code](https://code.claude.com/docs/en/setup) kurulu değilse kur. Sürüm 2.1.273 veya üstü olmalı. Orbit bilinen kurulum konumlarına ve VS Code uzantısına bakar. Yalnızca Anthropic imzası doğrulanan programı çalıştırır.
2. **Claude → Claude Code ile giriş yap** düğmesine bas ve açılan tarayıcıda girişi tamamla. Girişi Claude Code yönetir. Orbit parola, çerez veya erişim anahtarı almaz.
3. Bir kez giriş yapman yeterli. Oturum, Orbit’e ayrılmış bir kayıtla macOS Anahtar Zinciri’nde kalır ve Orbit yeniden açıldığında kullanılır. Kendi Claude Code oturumun bundan etkilenmez. Claude oturumun süresi dolduğunda kart yeniden giriş ister.

Anahtar Zinciri kaydı reddederse Claude Code oturumu bir dosyaya yazar. Orbit bu durumda oturumu kapatır ve hatayı gösterir.

### Windows’ta bağlan

Claude Code, Windows’ta oturumunu [kendi profil klasöründeki bir dosyada](https://code.claude.com/docs/en/authentication#credential-management) saklar. Windows kimlik bilgisi deposunu kullanmaz. Bu nedenle Orbit Windows’ta yeni bir oturum açmaz ve bu dosyayı okumaz. Önce Claude Code’da kendin giriş yap, sonra kartta **Claude → Bağlan** seç. Program standart konumda değilse `claude.exe` dosyasını seçmen istenir. **Bağlantıyı kes** yalnızca Orbit’i ayırır.

### Veriler nasıl alınır

Orbit, Claude Code’un [`/usage` raporunu](https://code.claude.com/docs/en/agent-sdk/typescript#sdkusagereport) çalıştırır ve yalnızca yapılandırılmış limit satırlarını okur. Komut bir modele ileti göndermez, kullanım hakkından düşmez ve API ücreti oluşturmaz. Anthropic bu raporun biçimini deneysel olarak tanımlar. Biçim değişirse kart tahmini bir oran göstermez, hatayı bildirir.

- Kart görünürken limitler iki dakikada bir okunur. Claude Code aynı yanıtı bir dakika boyunca yinelediği için daha sık istek yeni bilgi getirmez. Geri sayım her saniye ilerler.
- Okuma başarısız olursa Orbit 75 saniyeden başlayıp en çok 30 dakikaya kadar artan aralıklarla yeniden dener. Rapor, istek sınırı ile bağlantı kopmasını ayırmaz.
- Son geçerli ölçüm en çok 15 dakika gösterilir. Sonrasında oranın yerini **—** alır.
- Claude ve Codex bağlantıları ayrıdır. Birindeki hata, bekleme veya çıkış diğerini değiştirmez.

## Diğer hesaplar

[Cursor](https://cursor.com/dashboard/spending) ve [GitHub Copilot](https://github.com/settings/copilot) seçenekleri sağlayıcının sayfasını tarayıcıda açar. Girişi orada yap. Orbit çerezlerini okumaz. Bu iki hesap için kart içinde canlı oran yoktur. Görünen kullanım bilgisi plana ve kurum izinlerine bağlıdır.

## Doğrulama

[Claude testleri](../Tests/Limits/ClaudeLimitsTests.swift) örnek raporlarla yüzde hesabını, eksik verileri, oturumun bitmesini, iki sağlayıcının bağımsızlığını, yeniden açılışı ve yeniden denemeyi denetler. Bu testler Claude Code’u başlatmaz ve gerçek hesap kullanmaz.

[Eşzamanlama testleri](../Tests/Limits/LimitSyncTests.swift) örnek veriler ve yerel iletişim kanallarıyla çalışır. Birden çok kartı, gecikmiş yanıtları, dönem değişimini, yeniden denemeyi ve oturum kapatmayı sınamak için `swift test --filter LimitSyncTests` çalıştırabilirsin. Bu testler Codex’i başlatmaz.

[Limit testleri](../Tests/Limits) sağlayıcı yanıtı, yüzde hesabı, eksik veriler, süre aşımı, oturum akışı ve imza kurallarını denetler. Gerçek hesapla oturum açmadan yerel Codex bağlantısını sınamak için imzalı yerel programın yolunu aşağıdaki gibi ver.

```sh
ORBIT_TEST_CODEX="$(command -v codex)" swift test --filter LimitTests
```

Test geçici bir hesap dizini ve kapalı ağ kullanır. Sağlayıcıdan gerçek kota alınmaz.
