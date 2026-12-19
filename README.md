# E-FTR

E-FTR’yi özel kliniklerde hasta takibini kolaylaştırmak için geliştiriyorum. Hastanın aynı hesapla farklı uzmanlara katılabilmesini sağladım. Her kliniğin programını, ölçümlerini, mesajlarını ve dosyalarını ayrı tuttum.

Geliştirici: **Emre Küçükgöçer** · Sivas Cumhuriyet Üniversitesi Bilgisayar Mühendisliği

[GitHub deposu](https://github.com/emrekgcc/E-FTR)

[Vize sunumu](docs/E_FTR_Vize_Sunumu.pptx)

## Güncel arayüz

Hasta ve uzman ekranlarında aynı açık temayı kullandım. Bilgisayarda egzersiz kütüphanesini atama formunun yanına, öğün toplamlarını da planın sağına yerleştirdim. Telefon ekranında menüyü ve kütüphaneyi daha rahat kullanılacak şekilde düzenledim.

![Egzersiz atama ekranı](docs/ekranlar/native-exercise-assignment.png)

![Öğün planlama ekranı](docs/ekranlar/native-nutrition-editor.png)

## Çalışan ilk sürüm

Uygulamayı Flutter ve Dart ile geliştirdim. Mobil ve masaüstü uygulamalarının aynı veriye erişmesi için FastAPI ile ortak bir servis yazdım. Windows sürümünü derledim; telefon boyutlarındaki ekranları otomatik testlerle kontrol ettim. Gerçek Android ve iOS cihaz denemelerini henüz tamamlamadım.

- Hasta ve uzmanın aynı yerden giriş yapmasını sağladım. Hasta kaydını ve tek kullanımlık davetle uzman hesabı açmayı ekledim.
- Klinik koduyla katılım isteği göndermeyi ekledim. İsteği kabul etme veya reddetme kararını uzmana bıraktım.
- FTR kliniklerinde sahibin Profil üzerinden uzman daveti oluşturmasını ekledim. Her fizyoterapist kendi hasta katılım kodunu oluşturup isteği kendi ekranından onaylayabiliyor.
- Aynı hastanın farklı kliniklerdeki takip alanlarını ayrı tuttum.
- Uzmanın hazır hareketlerden veya kendi eklediği görsel ve MP4’lerden program hazırlamasını sağladım.
- 14 tane 2D hareket şeması hazırladım. İsim veya bölgeye göre arama, birden fazla hareket seçme ve sürükleyerek ekleme kısmını yaptım. Hazır hareketlere NHS kaynak sayfalarındaki YouTube bağlantılarını ekledim.
- USDA verisinden seçtiğim 500 besini kütüphaneye ekledim. Gram veya porsiyonla öğün hazırlama, yedi günlük plan ve hazır liste kaydetme kısmını yaptım. Günlük enerji ve makroları planda gösterdim.
- Uzmanın kendi ürününü veya tarifini besin değerleriyle ekleyebilmesini sağladım. Enerji ihtiyacı girilmiş ve haftanın tamamı planlanmışsa tahmini enerji farkını da hesaplattım.
- Egzersiz ve beslenme görevlerini ekledim. Set, tekrar, süre, gün ve açıklama alanlarını hastaya göre düzenlenebilir yaptım.
- Programın önceki sürümlerini ve tarihli hasta geri bildirimlerini sakladım. Ağrı için 0–10 seçimini ekledim; hasta değer girmemişse bunu sıfır saymadım.
- Muayene ölçümlerine bölge, taraf, birim, yöntem ve cihaz bilgilerini ekledim. Eski ölçümlerin grafik üzerinden karşılaştırılmasını sağladım.
- Hastanın ağrı bildirimlerini görev ve bölgeye göre grafikte gösterdim. Bildirim yapılmayan günleri sıfıra çevirmedim.
- Hastanın görebildiği notlarla uzmanın özel notlarını ayırdım.
- Mesajlaşmayı, okunmamış mesaj sayısını ve yetkiye göre dosya paylaşımını ekledim. Profilde simge seçme veya fotoğraf yükleme seçeneğini de koydum.
- Uzman hasta listesine Türkçe arama, muayenesi ya da güncel egzersiz programı olmayanları bulma ve hasta adı, son muayene veya son katılım isteğine göre sıralama ekledim.

Uygulama açıkken yeni mesajı, katılım isteğini, uzman onayını ve okunmamış sayısını kendiliğinden güncelliyorum. Diğer çalışma alanı değişikliklerini düzenli olarak yeniliyorum. Gerçek Firebase projesinden Android emülatöründe arka plan bildirimi ve uygulamaya dönüşte mesaj teslimini doğruladım. Fiziksel Android/iOS kabulü ve çevrimdışı kayıt açık işler. Egzersiz programını fizyoterapist hazırlıyor.

## Bu bilgisayarda açma

Denemeyi kolaylaştırmak için köke **`EFTR-Demo.cmd`** dosyasını ekledim. Kurulum ve Windows derlemesi hazırsa bu dosyayı açmak yeterli. FTR ve beslenme örneklerini ayrı servis ve veritabanında çalıştırdım. Açılışta Selin Aydın, Deniz Yılmaz, Arda Ergin veya Elif Demir hesabı seçilebiliyor. Parola kopyalamaya gerek bırakmadım; üstteki hesap değiştirme düğmesiyle diğer hesaba geçilebiliyor.

- FTR örneğinde Deniz için altı muayene, hareket açıklığı ve ağrı ölçümleri hazırladım. İki program sürümü, dört haftalık tamamlandı/kısmen/yapılamadı kayıtları ve mesajlar ekledim. Uzman hesabına ikinci hasta olarak Mert’i, bekleyen katılım isteği olarak da Ece’yi koydum.
- Beslenme örneğinde Elif için beş görüşme, kilo, yağ oranı, kas kütlesi ve bel çevresi ölçümleri girdim. Yedi günlük öğün planı, örnek tarif, hazır liste ve geri bildirimler ekledim. Kliniklerin ayrımını denemek için Deniz’e ayrıca bir beslenme takibi açtım.
- Örneklerdeki bütün kişileri ve kayıtları kurmaca olarak hazırladım. Bunlar tedavi veya beslenme önerisi değil. Eksik değerleri, ağrı 0 kaydını ve eski program sürümlerini de denemelere dahil ettim.

Yeni örnekleri `.local/scenarios/clinical-workbench-v2` klasörüne aldım. Deneme sırasında yapılan değişiklikler sonraki açılışta da kalıyor. Eski `clinical-workbench-v1` klasörünü ve kayıtlarını silmedim. Hesap dosyalarını ve rastgele parolaları GitHub’a ya da uygulama paketine koymadım. Başlatıcıya boş bir yerel port seçtirdim; yalnızca kendi açtığı servisi kapatmasını sağladım. Günlük kullandığım geliştirme veritabanını ayrı tuttum.

Eski hesaplarla giriş yapabilmek için **`EFTR-Baslat.cmd`** dosyasını da bıraktım. Bu dosya `services/api/data` ortamını açıyor. Eski örnek hesapların erişim bilgileri `.local/demo-accounts.json` içinde.

Başlatıcının, uygulama kapanınca yalnızca kendi servisini durdurmasını sağladım. Önceden çalışan bir servise bağlanmışsa onu kapatmıyor. Yerel örnek uygulama yeniden açıldığında tekrar giriş gerekiyor.

## İlk kurulum

Geliştirme ortamında Python 3.13, Flutter 3.38.3 ve Windows C++ derleme araçlarını kullandım.

```powershell
cd services/api
python -m venv .venv
.venv/Scripts/python.exe -m pip install -r requirements-lock.txt
.venv/Scripts/python.exe -m eftr.cli seed-demo
cd ../../apps/eftr
flutter pub get --enforce-lockfile
flutter build windows --release
```

Kurulum komutunu sadece boş veritabanında çalışacak şekilde yazdım; mevcut kayıtların üzerine yazmıyor. Kurulumdan sonra kökteki başlatıcı kullanılabilir. Servisi ayrı açma ve uzman daveti oluşturma komutlarını [API kurulumuna](services/api/README.md) ekledim.

Farklı sunucu için `flutter run -d windows --dart-define=API_BASE_URL=https://sunucu-adresi` kullanılabilir. Mobil cihazlar aynı HTTPS servisine bağlanmalıdır; bu depoda uzaktaki bir sağlık sunucusu yayımlanmış değildir. Android emülatöründe yerel geliştirme için `http://10.0.2.2:8765` kullanılabilir. Düz HTTP yalnızca yerel adreslerde kabul edilir; Android debug yapılandırması bu adresleri kapsar. Release hedefinde HTTPS kullanılmalıdır.

## FTR klinik sürümü

Tek uzmanlı ve ekipli klinikler aynı uygulamayı kullanır. İlk klinik sahibine servis üzerinden uzman daveti oluşturuyorum. Klinik sahibi Profil ekranından diğer fizyoterapistleri davet edebilir. Fizyoterapist kendi katılım kodunu paylaşır, hastanın isteği ilgili uzmana gider. Bir hasta aynı hesabıyla başka kliniğe de katılabilir. Her klinikteki takip ayrı saklanır.

Klinik paketi için `apps/eftr` altında aşağıdaki komutta örnek adresi üretim servisinin kök HTTPS adresiyle değiştirin. Windows, Android ve iOS derlemelerine aynı iki ayarı verin.

```powershell
flutter build windows --release --dart-define=FTR_CLINIC_RELEASE=true --dart-define=API_BASE_URL=https://ftr.example.com
```

Klinik paketinde örnek hesap seçimini ve beslenme menülerini kapattım. Sunucunun üretim modunda FTR klinikleri açılıyor. Klinik oluşturma adımları ve servis ayarları [API kurulumunda](services/api/README.md).

Ortak sunucunun kurulumu için [Docker Compose dağıtımını](deploy/README.md) hazırladım. Veri tabanı, uygulama servisi, HTTPS yönlendirmesi, klinik daveti ve yedekleme aynı kurulumda yer alıyor.

Android dağıtımı için `apps/eftr/android/key.properties` içinde `storeFile`, `storePassword`, `keyAlias` ve `keyPassword` alanlarını tanımlayın. `storeFile` için anahtar deposunun tam yolunu kullanın. Windows yollarında ileri eğik çizgi kullanabilirsiniz. Anahtar deposunu ve parola dosyasını Git dışında saklayın. [Flutter imzalama kılavuzu](https://docs.flutter.dev/deployment/android#sign-the-app)

```powershell
flutter build apk --release --dart-define=FTR_CLINIC_RELEASE=true --dart-define=API_BASE_URL=https://ftr.example.com
```

Bu komutta örnek alan adını kliniğin bağlanacağı ortak servis adresiyle değiştirin. Android release derlemesine imza ayarlarını ve kök HTTPS adresini zorunlu tuttum. Geliştirme sırasında `flutter run` ile debug sürümünü açabilirsiniz.

Telefon bildirimli klinik paketinde Firebase projesinin `EFTR_FCM_PROJECT`, platforma ait `EFTR_FCM_APP_ID`, `EFTR_FCM_API_KEY` ve `EFTR_FCM_SENDER_ID` değerlerini derlemeye ekleyin. Android için aynı projenin `google-services.json` dosyasını `apps/eftr/android/app/` altında Git dışında saklayın. Örnek yapılandırma ve iOS kurulum adımları [sunucu dağıtım belgesinde](deploy/README.md) yer alıyor.

Kayıtlı sürümü yerel PostgreSQL ve geçici HTTPS sertifikasıyla, Windows uygulaması ve Android emülatöründe birlikte sınamak için [Test-ClinicDevices.ps1](tools/Test-ClinicDevices.ps1) kullanılabilir. Test bağımsız kurmaca kayıtlar üretir. Windows Flutter araçları, Android SDK'da Pixel 7 emülatörü, PostgreSQL 17 komutları ve OpenSSL gerektirir. `-PhonePush` seçeneği gerçek FCM projesini kullanarak Android arka plan bildirimini ayrıca sınar.

Ücretli bir sunucu almadan kurmaca klinik kabulü için yerel PostgreSQL, API ve FCM işçisini bilgisayarda çalıştıran [test kurulumunu](deploy/README.md#kendi-bilgisayarında-ücretsiz-klinik-testi) ekledim. Ücretsiz ngrok geliştirme adresine bağlanan Windows ve imzalı Android paketlerini hazırladım. Bilgisayar test sürümü yalnız `example.com` hesaplarını kabul eder. `EFTR-Klinik-Test.cmd` ile Windows test paketini açıyorum. `-ExistingPilot` ile cihaz kabulünü aynı internet HTTPS adresinde çalıştırabiliyorum.

## Kontroller

```powershell
# services/api içinde
.venv/Scripts/python.exe -m pytest -q

# apps/eftr içinde
flutter analyze
flutter test
flutter build windows --release
```

`integration_test/workflow_test.dart` Windows uygulamasında örnek uzman/hasta hesaplarıyla gerçek API akışını dener. `integration_test/media_test.dart` özel bir MP4'ün yetkili hasta ekranında açılmasını, boyutunu, oynatım ilerlemesini ve kapatılmasını doğrular. Bu testler yalnızca kurmaca örnek ortamında, API açıkken çalıştırılmalıdır. `DEMO_ACCOUNTS_FILE` ve video testi için `DEMO_VIDEO_FILE` mutlak yerel yolları `--dart-define` ile verilir. Videonun test beklentisi 320×180 boyutlu kısa MP4/H.264 dosyasıdır.

GitHub Actions’a API testlerini, Flutter analizini, arayüz testlerini, Windows derlemesini, kurmaca anahtarla imzalanan Android paket kontrolünü ve HTTPS sunucu kabul testini ekledim. Her gönderimde veya pull request’te çalışıyor; Windows çıktısı geçici artifact olarak saklanıyor. Yerel hesap dosyalarını bu akışa eklemedim. Sonucu Actions sayfasından kontrol ediyorum.

## Sınırlar ve sonraki işler

Şu an yerel geliştirme ve deneme sürümü üzerinde çalışıyorum. PostgreSQL şema geçişini, yedeklemeyi ve ayrı veritabanına geri yüklemeyi ekledim. E-posta doğrulama ve parola sıfırlamayı kurmaca e-posta teslimiyle denedim. HTTPS ile çalışan Windows, Android ve iOS uygulamasında kullanıcı kendi cihazında geçerli oturumunu saklamayı seçebiliyor. Sunucu oturum süresi 12 saat. Cihazda yalnızca oturum anahtarını saklıyorum. Yerel örnekler SQLite ile çalışıyor.

Gerçek e-posta teslimi, güvenli sunucu kurulumu ve fiziksel telefon doğrulaması açık. Üretim ortamında yedek saklamayı ve geri dönüşü ayrıca doğrulamam gerekiyor. Veri saklama ve silme kuralları, disk şifreleme ve bağımsız güvenlik incelemesi açık. Klinik şablonları ve not görünürlüğünü alan uzmanıyla doğrulamam gerekiyor. Gerçek hasta verisiyle klinik kullanımı henüz açmadım.

Her kliniğin bir sahibi var. FTR kliniği yeni uzman hesabı veya mevcut uzman hesabı davet edebiliyor. Mevcut hesap daveti Profil ekranından kabul eder. Aynı klinikte her uzman yalnızca kendi hastalarının kayıtlarına erişir. Atanmış uzman hasta dosyasından devir başlatabilir. Hasta ve yeni uzman, üst menüdeki **Hasta devirleri** ekranından onaylar. Devredilmemiş takip veya hasta isteği kalmadıysa uzman klinikten ayrılabilir ya da klinik sahibi üyeliği kaldırabilir. Diğer klinik üyelikleri korunur. Tedavi grupları, duyurular, grup ataması, eski kayıtların kontrollü aktarımı ve çevrimdışı kuyruk açık işler. Firebase Android arka plan teslimi emülatörde doğrulandı. Üretim ortamı ve fiziksel cihaz kabulü açık.

Bu bilgisayarda Android SDK ile paket derledim. iOS derlemesi için macOS ve Xcode gerekiyor. Firebase bildirim kütüphanesinin alt sınırı nedeniyle iOS 15 ve üzerini hedefliyorum. Windows’ta MP4 oynatımı sistemin codec desteğine bağlı; uygulamaya otomatik codec kurma işlemi eklemedim.

## Belgeler

- [Proje kapsamı](docs/PROJE_KAPSAMI.md)
- [Arayüz akışları](docs/ARAYUZ_AKISLARI.md)
- [Veri ve yetkiler](docs/VERI_VE_YETKILER.md)
- [Teknik kararlar](docs/TEKNIK_KARARLAR.md)
- [Besin ve hareket kaynakları](docs/KUTUPHANE_KAYNAKLARI.md)
- [Geliştirme planı](docs/GELISTIRME_PLANI.md)
- [Çalışma kaydı](docs/CALISMA_KAYDI.md)
- [Önceki arayüz Word belgesi](docs/E_FTR_Kullanici_Arayuzu_ve_Istemci_Tarafi_Dokumani.docx)

Güncellemelerde yaptığım işi kontrol edip çalışma kaydına ekliyorum. Commit mesajlarını da neyi değiştirdiğimi anlatacak şekilde yazıyorum. Gerçek hasta verilerini, parolaları ve servis anahtarlarını bu depoya koymuyorum.

## Bağımsız native test ortamı

Depo kökünde `tools/Test-Native.ps1` çalıştırılır. Python API ortamı, Flutter, Windows derleme araçları ve ffmpeg gerekir. Araç `.local/qa` altında ayrı bir veritabanı, rastgele hesaplar ve yalnızca renk desenlerinden oluşan teknik video oluşturur. Ayrı yerel portta kendi servisini açar, iki Windows testini sırayla çalıştırır ve kendi servisini kapatır. Günlük örnek veritabanına bağlanmaz. Test dosyaları Git'e eklenmez. Grafik ve form yerleşimleri `flutter test` ile ayrıca kontrol edilir.

`tools/Test-Native.ps1 -Scenarios` dört demo kimliğiyle gerçek Windows arayüzünde hesap değiştirme, klinik ayrımı, özel not görünürlüğü ve beslenme geri bildirimi kaydetme akışını ayrı bir ortamda dener.

`tools/Test-Native.ps1 -Libraries` besini öğüne sürükleme, plan güncelleme, hazır liste kaydetme, hastanın planı okuması ve FTR hareketi atama akışını ayrı veritabanında dener.

## Kütüphaneleri kullanma

Selin hesabında Deniz → Programlar → Program hazırla → Hareket kütüphanesi yolunu izleyin. Hareketleri seçin veya seçilenler alanına sürükleyin; programa ekledikten sonra set, tekrar, gün ve hasta açıklamasını düzenleyin. Kaynak video kullanıcının isteğiyle dış tarayıcıda açılır; videolar yeniden barındırılmaz. Çizimler özgün şemalardır; klinik teknik doğrulamasının yerine geçmez.

FTR programında **Şablon olarak kaydet** ile kütüphane hareketlerini, günleri, seti, tekrarı ve süreyi kliniğiniz için saklayabilirsiniz. Kendi hareketinizi önce klinik kütüphanesine ekleyin. Yeni programda **Şablondan başla** ile şablonu seçin ve hastaya göre düzenleyin. Hasta notları ve tarihler şablona taşınmaz. Şablon silindiğinde daha önce atanmış programlar korunur.

Arda hesabında Elif → Programlar → Düzenle yolunu izleyin. Yeni hafta için Öğün planı hazırla kullanılır. Soldaki aramadan besin seçin; masaüstünde öğüne sürükleyin veya + düğmesine basın. Telefonda öğünün + düğmesi kütüphaneyi açar. Gram/porsiyon değişince enerji, protein, karbonhidrat, yağ ve lif yeniden hesaplanır. Günler kopyalanabilir; Liste olarak kaydet ve Hazır liste yükle ile klinik şablonları kullanılır. Ürün / tarif ekle alanında besin değerlerinin hangi toplam gram ağırlığına ait olduğu belirtilir; sistem 100 grama çevirir.

500 besini USDA FoodData Central SR Legacy verisinden seçip Türkçe aranabilir hâle getirdim. Bunları Türkiye’de yapılmış laboratuvar analizi veya TürKomp verisi olarak kullanmadım. Her besinde özgün açıklamayı, çiğ/pişmiş ayrımını, kaynak kimliğini ve sürümünü sakladım. Türk yemeklerinin tarif değerlerini uzman ayrıca girebiliyor. Kaynakta lif değeri yoksa sıfır yazmadım. Ayrıntıları [kaynak belgesinde](docs/KUTUPHANE_KAYNAKLARI.md) anlattım.

Enerji ihtiyacını uzmanın girebileceği şekilde hazırladım. Uygun yetişkinler için Mifflin–St Jeor denklemi ve seçilen aktivite katsayısıyla tahmin seçeneği de ekledim; yalnızca boy ve kiloyu yeterli saymadım. Haftalık açığı, uzman yedi günün tamamını planlandı olarak işaretlediğinde gösterdim. Bu hesap planlanan alımın tahmini dengesi; gerçek tüketim veya kesin kilo kaybı değil.
