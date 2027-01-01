# Sıcaklık · Temperature

[Mac sistem kartları](../System.md) · [Windows’ta sıcaklık](WindowsKartlari.md#sıcaklık)

<img src="assets/cards/pil-sicakligi.png" width="320" alt="Pil sıcaklığı 32,4 °C. Sistem normal. Son ölçümler sıcaklığa göre renklenen bir çizgide gösteriliyor.">

*Örnek ölçüm · macOS*

**Sistem → Sıcaklık** kartını ekle. Üstteki **Pil**, **İşlemci** ve **GPU** seçenekleri arasında geç. Ortadaki büyük sayı seçtiğin parçanın derecesini, çizgi son beş dakikayı gösterir. Kart yalnızca Mac’inde gerçekten ölçülen parçaları listeler. Bir sensör o an yanıt vermezse **Ölçüm bekleniyor** yazar, altında son okuma ve ne kadar eski olduğu durur.

Renk sıcaklığa göre değişir. Açık mavi serin, turkuaz ve yeşil normal, sarı ve turuncu sıcak demektir. Kırmızı yalnızca macOS sistemin kritik durumda olduğunu bildirdiğinde görünür. Pil ile işlemcinin sıcaklık aralıkları farklı olduğu için renk ölçekleri de ayrıdır.

Sağ üstteki okla en sıcak noktayı, sensör sayısını, fan hızını, son ölçüm saatini ve macOS’un bildirdiği ısıl durumu inceleyebilirsin.

İşlemci ve grafik değeri, o an çalışan sensörlerin ortalamasıdır. Orbit uyuyan çekirdeklerin bildirdiği sabit değerleri ölçüm saymaz. Pilde yalnızca sanal sıcaklık varsa kartta **Tahmini** yazar. Farklı kaynakların ölçümleri çizgide birleştirilmez. Kart ekranda değilken ölçüm durur.

Mac’in sıcaklık paylaşmıyorsa kart, macOS’un bildirdiği ısıl durumu dört kademede gösterir. Yönetici izni gerekmez. Orbit donanım denetleyicisinden yalnızca okur, fan veya güç ayarı değiştirmez.

## English

<img src="assets/cards/battery-temperature.png" width="320" alt="Example battery temperature of 32.4 °C, recent measurements and nominal system thermal state.">

Add **System → Temperature** and switch between **Battery**, **CPU** and **GPU**. The large number is the current temperature and the line shows the last five minutes. The card lists only the components your Mac really measures. When a sensor is silent the card says **Waiting for a reading** and gives the last value with its age.

Light blue is cool, turquoise and green are normal, yellow and orange are warm. Red appears only when macOS reports a critical thermal state. Select the arrow for the hottest spot, the number of sensors, fan speed, the time of the last reading and the system thermal state.

CPU and GPU values are the average of the sensors that are awake. Fixed values from sleeping cores are ignored. Virtual battery readings are marked **Estimated**. On a Mac without readable sensors the card shows the macOS thermal state in four steps. No administrator rights are needed.

### Windows

<img src="assets/windows-kartlari/gpu-temperature.png" width="286" alt="Graphics processor at 58.3 °C, 44 to 58.8 degrees over the last five minutes, fan at 1,240 rpm.">

Add **System → Temperature** on Windows for the graphics processor and the thermal zone of the PC. Red appears when the graphics driver’s own warning temperature is reached. Windows does not give the processor temperature to a normal user, so Orbit never labels the thermal zone as the CPU. If the PC shares no temperature, the card shows the CPU load instead.
