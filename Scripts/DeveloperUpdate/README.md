# Mac için yerel geliştirme güncellemeleri

Bu özellik yalnızca kaydedilen proje klasöründe çalışır. Standart DMG ve müşteri kurulumları değişmez. Gerekli araçlar Xcode, Git ve sistem Python 3'tür. Komutları projenin kökünde çalıştır.

## Bir kez etkinleştirme

İlk komut imzalı yardımcıyı hazırlar. Hazır bir paket kullanıyorsan `helper` değişkenine o paketin yolunu ver. `setup-local` bu çalışma ağacını kaydeder ve kullanıcıya ait 10 dakikalık LaunchAgent'ı sessizce etkinleştirir. `deliver` mevcut doğrulanmış paketi teslim eder.

```sh
bash Scripts/DeveloperUpdate/setup.sh --prepare
helper="$PWD/dist/Orbit-Developer-Setup.app"
/usr/bin/python3 -IB "$helper/Contents/Resources/runner.py" setup-local
/usr/bin/python3 -IB Scripts/DeveloperUpdate/local.py deliver
```

İlk teslim için uygulama, yardımcıyla birlikte hazırlanan sürümle eşleşmelidir. Henüz standart paket yoksa veya kaynak kaydı eksikse `bash Scripts/build.sh` çalıştır. `--prepare` tek başına kayıt yapmaz. Kurulumda seçilen GitHub origin adresi imzalı yardımcıya sabitlenir.

## Her değişiklikte

Özelliğin testlerine ek olarak güncelleme akışını ve kurulu kopyayı kontrol et.

```sh
/usr/bin/python3 -IB Scripts/DeveloperUpdate/test_update.py
bash Scripts/build.sh
bash Scripts/verify.sh
/usr/bin/python3 -IB Scripts/DeveloperUpdate/local.py status
```

Başarılı yayın sonrasında kayıtlı klasör, uygulamayı ve DMG'yi doğrular. Yalnızca özel kopyaya canlı devir işaretini ekleyip yeniden imzalar. En son tam paket kuyruğa girer ve mevcut görev hemen denetime çağrılır. `--stage`, `--developer` ve diğer çalışma kopyaları teslim yapmaz.

`status` imzaları, iki mimariyi, canlı devir işaretini ve kurulu içeriği denetler. **0** doğrulanmış eşleşme, **75** bekleyen işlem, **1** farklı içerik veya hata anlamına gelir. Devam eden veya duraklatılmış oturum, ön planda kullanım, kaydedilemeyen değişiklik ya da sürükleme varsa doğal bitişi bekle. Canlı devri desteklemeyen sürümün normal biçimde kapatılması gerekir. Tetikleme hatasında `deliver` tekrar çalıştırılabilir.

Yerel paket önceliklidir. Aynı build numarası kullanılabilir. Kaynaklar `main` ile aynıysa yardımcı yalnızca commit kaydını günceller. Yerel kaynakların uzak geçmişe dahil olduğu doğrulanmadan farklı bir uzak sürüm kurulmaz. Her normal push sonrasında `git rev-parse HEAD` ile `git ls-remote --exit-code origin refs/heads/main` sonucunu karşılaştır ve kurulu kopyayı tekrar kontrol et.
