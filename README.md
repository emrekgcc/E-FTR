# E-FTR

E-FTR’yi özel kliniklerde hasta takibini kolaylaştırmak için geliştiriyorum. Hastanın aynı hesapla farklı uzmanlara katılabilmesini sağladım. Her kliniğin programını, ölçümlerini, mesajlarını ve dosyalarını ayrı tuttum.

Geliştirici: **Emre Küçükgöçer** · Sivas Cumhuriyet Üniversitesi Bilgisayar Mühendisliği

[GitHub deposu](https://github.com/emrekgcc/E-FTR)

## Çalışan ilk sürüm

Uygulamayı Flutter ve Dart ile geliştirdim. Mobil ve masaüstü uygulamalarının aynı veriye erişmesi için FastAPI ile ortak bir servis yazdım. Windows sürümünü derledim; telefon boyutlarındaki ekranları otomatik testlerle kontrol ettim. Gerçek Android ve iOS cihaz denemelerini henüz tamamlamadım.

- Hasta ve uzmanın aynı yerden giriş yapmasını sağladım. Hasta kaydını ve tek kullanımlık davetle uzman hesabı açmayı ekledim.
- Klinik koduyla katılım isteği göndermeyi ekledim. İsteği kabul etme veya reddetme kararını uzmana bıraktım.
- Aynı hastanın farklı kliniklerdeki takip alanlarını ayrı tuttum.
- Uzmanın hazır hareketlerden veya kendi eklediği görsel ve MP4’lerden program hazırlamasını sağladım.
- Egzersiz ve beslenme görevlerini ekledim. Set, tekrar, süre, gün ve açıklama alanlarını hastaya göre düzenlenebilir yaptım.
- Programın önceki sürümlerini ve tarihli hasta geri bildirimlerini sakladım. Ağrı için 0–10 seçimini ekledim; hasta değer girmemişse bunu sıfır saymadım.
- Muayene ölçümlerine bölge, taraf, birim, yöntem ve cihaz bilgilerini ekledim. Eski ölçümlerin grafik üzerinden karşılaştırılmasını sağladım.
- Hastanın ağrı bildirimlerini görev ve bölgeye göre grafikte gösterdim. Bildirim yapılmayan günleri sıfıra çevirmedim.
- Hastanın görebildiği notlarla uzmanın özel notlarını ayırdım.
- Mesajlaşmayı, okunmamış mesaj sayısını ve yetkiye göre dosya paylaşımını ekledim. Profilde simge seçme veya fotoğraf yükleme seçeneğini de koydum.

Uygulama açıkken verileri 12 saniyede bir yenilettim; elle yenileme düğmesi de var. Çevrimdışı kayıt ve uygulama kapalıyken bildirim gönderme kısmını henüz yapmadım. Tanı koyan veya tedavi öneren bir sistem kurmadım. Programı uzman hazırlıyor; örnek kurulumdaki içerikler tedavi önerisi değil.

## Bu bilgisayarda açma

Denemeyi kolaylaştırmak için köke **`EFTR-Demo.cmd`** dosyasını ekledim. Kurulum ve Windows derlemesi hazırsa bu dosyayı açmak yeterli. FTR ve beslenme örneklerini ayrı servis ve veritabanında çalıştırdım. Açılışta Selin Aydın, Deniz Yılmaz, Arda Ergin veya Elif Demir hesabı seçilebiliyor. Parola kopyalamaya gerek bırakmadım; üstteki hesap değiştirme düğmesiyle diğer hesaba geçilebiliyor.

- FTR örneğinde Deniz için altı muayene, hareket açıklığı ve ağrı ölçümleri hazırladım. İki program sürümü, dört haftalık tamamlandı/kısmen/yapılamadı kayıtları ve mesajlar ekledim. Uzman hesabına ikinci hasta olarak Mert’i, bekleyen katılım isteği olarak da Ece’yi koydum.
- Beslenme: Elif için beş görüşme, kilo/yağ oranı/kas kütlesi/bel çevresi, vardiyaya göre güncellenen görevler ve öğün geri bildirimleri. Deniz'in ayrı beslenme takibi klinikler arasındaki ayrımı gösterir.
- Örneklerdeki bütün kişileri ve kayıtları kurmaca olarak hazırladım. Bunlar tedavi veya beslenme önerisi değil. Eksik değerleri, ağrı 0 kaydını ve eski program sürümlerini de denemelere dahil ettim.

Örnek ortam `.local/scenarios/clinical-workbench-v1` altında tutulur; deneme sırasında yaptığınız değişiklikler sonraki açılışta kalır. Hesap dosyaları ve rastgele parolalar GitHub'a veya uygulama paketine eklenmez. Başlatıcı her açılışta boş bir yerel port kullanır, yalnızca kendi servisini kapatır ve günlük geliştirme veritabanına dokunmaz.

Eski hesaplarla giriş yapabilmek için **`EFTR-Baslat.cmd`** dosyasını da bıraktım. Bu dosya `services/api/data` ortamını açıyor. Eski örnek hesapların erişim bilgileri `.local/demo-accounts.json` içinde.

Başlatıcının, uygulama kapanınca yalnızca kendi servisini durdurmasını sağladım. Önceden çalışan bir servise bağlanmışsa onu kapatmıyor. Giriş bilgilerini kalıcı dosyaya yazmadım; uygulama yeniden açıldığında tekrar giriş gerekiyor.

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

GitHub Actions’a API testlerini, Flutter analizini, arayüz testlerini ve Windows derlemesini ekledim. Her gönderimde veya pull request’te çalışıyor; Windows çıktısı geçici artifact olarak saklanıyor. Yerel hesap dosyalarını bu akışa eklemedim. Sonucu Actions sayfasından kontrol ediyorum; iş akışının tanımlı olması tek başına testlerin geçtiği anlamına gelmiyor.

## Sınırlar ve sonraki işler

Şu an yerel geliştirme ve deneme sürümü üzerinde çalışıyorum. Gerçek hasta verisiyle klinikte kullanıma hazır hâle getirmedim. E-posta doğrulama, parola sıfırlama, güvenli sunucu kurulumu, kalıcı güvenli oturum, veritabanı sürüm geçişleri ve yedekleme/geri yükleme işleri duruyor. Veri saklama-silme kurallarını ve bağımsız güvenlik incelemesini de tamamlamam gerekiyor. Yerel veritabanını ve dosyaları uygulama içinde disk üzerinde şifrelemedim. Klinik şablonların ve not görünürlüğünün de alan uzmanı tarafından kontrol edilmesi gerekiyor.

İlk uygulamada klinik başına bir uzman sahibi vardır. Çok uzmanlı klinik ekipleri, tedavi grupları/duyurular, grup atamaları, eski verilerin kontrollü aktarımı, ayrıntılı beslenme planı şablonları, çevrimdışı kuyruk, push bildirimleri ve sona erdirilen takiplerin yetkileri sonraki çalışmalardır. Önceki belgelerdeki Firebase/web planı bu yeni native uygulamada kullanılmamıştır.

Bu bilgisayarda Android SDK lisanslarını henüz tamamlamadım. iOS derlemesi için macOS ve Xcode gerekiyor. Dosya seçici nedeniyle alt sınırı iOS 14 yaptım. Windows’ta MP4 oynatımı sistemin codec desteğine bağlı; uygulamaya otomatik codec kurma işlemi eklemedim.

## Belgeler

- [Proje kapsamı](docs/PROJE_KAPSAMI.md)
- [Arayüz akışları](docs/ARAYUZ_AKISLARI.md)
- [Veri ve yetkiler](docs/VERI_VE_YETKILER.md)
- [Teknik kararlar](docs/TEKNIK_KARARLAR.md)
- [Geliştirme planı](docs/GELISTIRME_PLANI.md)
- [Çalışma kaydı](docs/CALISMA_KAYDI.md)
- [Önceki arayüz Word belgesi](docs/E_FTR_Kullanici_Arayuzu_ve_Istemci_Tarafi_Dokumani.docx)

Güncellemelerde yaptığım işi kontrol edip çalışma kaydına ekliyorum. Commit mesajlarını da neyi değiştirdiğimi anlatacak şekilde yazıyorum. Gerçek hasta verilerini, parolaları ve servis anahtarlarını bu depoya koymuyorum.

## Bağımsız native test ortamı

Depo kökünde `tools/Test-Native.ps1` çalıştırılır. Python API ortamı, Flutter, Windows derleme araçları ve ffmpeg gerekir. Araç `.local/qa` altında ayrı bir veritabanı, rastgele hesaplar ve yalnızca renk desenlerinden oluşan teknik video oluşturur. Ayrı yerel portta kendi servisini açar, iki Windows testini sırayla çalıştırır ve kendi servisini kapatır. Günlük örnek veritabanına bağlanmaz. Test dosyaları Git'e eklenmez. Grafik ve form yerleşimleri `flutter test` ile ayrıca kontrol edilir.

`tools/Test-Native.ps1 -Scenarios` dört demo kimliğiyle gerçek Windows arayüzünde hesap değiştirme, klinik ayrımı, özel not görünürlüğü ve beslenme geri bildirimi kaydetme akışını ayrı bir ortamda dener.
