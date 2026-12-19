# E-FTR geliştirme planı

28 Kasım 2026. Geliştirici Emre Küçükgöçer.

## Mevcut durum

İlk Flutter istemcisi ve FastAPI ortak servisi geliştirildi. Windows uygulaması derlendi; uzman/hasta akışı ve yetkili MP4 oynatımı native testte çalıştırıldı. Mobil yerleşimler otomatik testte kontrol edildi. Android/iOS cihaz derlemeleri ve gerçek klinik dağıtımı tamamlanmadı. Veriler örnektir.

## İlk planın kabul koşulları ve tarihsel durum

| İş | Durum | Kabul koşulu |
| --- | --- | --- |
| Klinik/uzman kurulumu ve hasta katılımı | Ürün kararı alındı, ekran taslağı bekliyor | Uzman daveti, hasta isteği, kabul/ret, geçersiz kod ve bekleyen durumlar birlikte gözden geçirilir. |
| Program atama ve hasta bildirimi | Ekran taslağı kontrol edildi | Uzmanın atadığı ayarlar hasta ekranında görünür. Hastanın 0 ağrı değeri ve açıklaması uzman tarafında korunur. |
| Muayene ve ölçüm takibi | Ekran taslağı kontrol edildi | Yeni değerlendirme geçmişe eklenir. 0 ve eksik ölçüm ayrılır. Grafik doğru yöntem ve takip ilişkisini gösterir. |
| Profil, avatar ve fotoğraf | Ürün kararı alındı, ayrıntı bekliyor | Hasta profili ve uzmanla paylaşılan alanlar netleşir. Fotoğraf isteğe bağlıdır. |
| Veri ilişkileri ve yetkiler | Analiz taslağı hazır | Her işlem için sahiplik ve erişim sınırı incelenir. Açık kararlar kaydedilir. |
| Beslenme planı düzenleme | Analiz bekliyor | Diyetisyenin planı oluşturma, güncelleme ve hastanın takip akışı çizilir. |
| Mesajlaşma ve dosya paylaşımı | Analiz bekliyor | Gönderim, başarısızlık, yeniden deneme, yetki ve dosya erişimi durumları tanımlanır. |
| Teknik mimari seçimi | Önceki seçenekler değerlendirmeye açık | Hedef platform, veri modeli, yetkilendirme ve senkronizasyon ihtiyaçlarına göre seçim gerekçelendirilir. |
| Uygulama geliştirme | Başlamadı | Onaylanan akışlar üzerinden küçük ve uçtan uca çalışan parçalar geliştirilir. |

## Önceki turdan kapanan kontrol

Program ataması, hasta ekranından kısmi uygulama bildirimi, 0/10 ağrı ve açıklamanın uzman takibine yansıması 28 Kasım 2026 tarihinde yerel önizlemede doğrulandı.

## Bu turda kontrol edilenler

- Ölçüm içermeyen değerlendirmenin kaydedilmemesi.
- Yeni muayenede 55 derece hareket açıklığı ve 0/10 ağrı girilmesi, geçmişin korunması.
- Eksik ölçümün grafikte sıfır noktasına dönüşmemesi.
- Yöntem B seçildiğinde yöntem A kayıtlarının gösterilmemesi.
- Beslenme takibine geçildiğinde ölçüm listesi ve geçmişin değişmesi.
- Hasta görünümünde yeni uzman değerlendirmesi düğmesinin bulunmaması.
- Aynı tarih/yöntem için prototipteki tekrar kaydı uyarısı.
- 360 piksel mobil görünümde profil, form seçicileri, ağrı grafiği ve kayıt listesinin incelenmesi.

Bu kontroller arayüz taslağına aittir. Ürün uygulamasında sunucu erişim kontrolleri, gerçek dosya aktarımı, eşzamanlı cihaz işlemleri ve kalıcı veri saklama ayrıca doğrulanacaktır.

## Yakın sıradaki çalışma

1. Klinik kurulumu, uzman daveti ve hasta katılım isteğinin durumlarını çizmek.
2. Profil alanlarının paylaşımı ile hasta/uzman notlarının görünürlüğünü netleştirmek.
3. Mesaj/dosya akışını ve beslenme planını ayrıntılandırmak.
4. Veri modeli ile Android/iOS/Windows teknik seçeneklerini birlikte değerlendirip mimari kararı yazmak.

## İlk çalışan sürümde kapanan işler

- Ortak giriş, hasta kaydı ve operatör davetinden uzman aktivasyonu.
- Klinik koduyla katılım ve uzman kabul/ret ekranı.
- İzole bakım ilişkileri ve sunucuda erişim kontrolleri.
- Egzersiz/beslenme görevi düzenleme, kütüphane, kendi içerik/görsel/video ekleme.
- Program sürümleri, hastanın tam/kısmi/yapamadı bildirimi ve ağrı 0–10.
- Tarihli muayene, özel ölçüt, yöntem/cihaz, grafik ve ayrı uzman notu.
- Mesaj, okunmamış sayısı, yetkili dosya, avatar ve profil fotoğrafı.
- Klinik değişimi/çıkışta eski yanıtlara karşı koruma; tekrar gönderim ve sürüm kontrolleri.
- Uzun hasta dosyasında görünür kalan sekmeler ve yenileme.
- Yerel başlatıcı, yalıtılmış native test aracı ve GitHub doğrulama iş akışı.

## Açık işler

1. Alan uzmanıyla gerçek ölçüm/hareket/beslenme şablonlarını ve not görünürlüğünü doğrulamak.
2. Klinik sahipliği değişikliğini ve hasta tarafından tarihli kilo girişini ayrıca tasarlamak.
3. Program revizyonunun geçmiş gün planına etkisini ve program sonlandırma kurallarını netleştirmek. Kapalı takipler için üretim saklama süreleri ayrıca belirlenmeli.
4. Android SDK lisansları sonrasında Android cihaz derlemesi; macOS/Xcode ile iOS testi.
5. Üretimde SMTP teslimi ve kalıcı girişin fiziksel telefonlarda doğrulanması.
6. HTTPS sunucusu, PostgreSQL/göçler, şifreleme, yedekleme/geri yükleme, veri politikaları ve bağımsız güvenlik incelemesi.
7. Sayfalama, kapasite, çevrimdışı kuyruk ve push bildirimleri.

Bu sürüm ürün değerlendirmesi için çalışır; klinik üretim kabulü olarak değerlendirilmez. Eski tablo ve taslak kontrolleri kararların geçmişini göstermek için korunmuştur.

## FTR ilk ticari sürümü

İlk ürün, muayene ve takip yapan tek fizyoterapistli ofisler ile ekipli FTR klinikleri için ortak sürüm olacak. Aynı ürün içinde rol, klinik ayarı, kütüphane ve şablon kullanılacak. İlk satıştan önce bir müşteriye özel özellik veya ayrı sürüm geliştirme planı yok. Diyetisyen kliniklerine çıkış FTR sürümünün ardından ele alınacak.

| Aşama | Kabul koşulu |
| --- | --- |
| Klinik kurulumu ve ekip | Tek uzman kendi takibini yönetir. Klinik sahibi ekip üyesi davet edebilir. Hasta doğru uzmana katılır. Ekipten ayrılma ve hasta devri yetkileri ile geçmiş kayıtların görünürlüğü doğrulanır. |
| Günlük FTR akışı | Hasta arama, takip açma ve kapatma, muayene/ölçüm geçmişi, yeniden kullanılabilir klinik programları ve hasta geri bildirimi masaüstü ve mobilde tamamlanır. Standart alanlar, kliniklerin kendi içerik ve ölçütlerini eklemesine izin verir. |
| Üretim ve cihaz doğrulaması | Uzak HTTPS servisi, veritabanı geçişi, güvenli oturum ve hesap kurtarma, yedek geri yükleme, kayıt dışa aktarma ve saklama kuralları doğrulanır. Android ve iOS fiziksel cihazlarında hasta akışı çalışır. Klinik kayıt sistemi ve sağlık verisi yükümlülükleri kullanım biçimine göre netleşir. |
| Ürün kabulü | Tek uzmanlı ve ekipli örnek kurulumda aynı sürüm kullanılır. Önce kurmaca verilerle kurulum, hasta ve uzman akışları sınanır. İlk gerçek klinik kurulumu, üretim koşulları tamamlandığında açılır. |

## FTR teslim sırası ve kabul ölçütleri

1. **Ortak kapsam.** Bir FTR kliniğinin kurulumdan hasta kaydını kapatmaya kadar aynı ürünü kullanması hedeflenir. Tek uzman ve ekipli klinik aynı sürümde desteklenir. İlk sürüm egzersiz atama, takip ve ölçüm üzerine kurulur. Müşteriye özel geliştirme ilk satış sonrasında ayrı değerlendirilir.
2. **Günlük çalışma.** Önce klinik egzersiz şablonları, ardından muayene düzeltmesi ve takip listesi iyileştirmeleri. Kabul için bir uzman standart programı ikinci hastaya yeniden yazmadan hazırlayabilmeli, atamadan önce hastaya göre düzenleyebilmeli ve ilk hastanın eski kaydı değişmemeli.
3. **Klinik ekipleri ve kayıt ömrü.** Mevcut uzman hesabının katılımı, ekipten ayrılma, yetkili hasta devri ve takip kapatma. Kabul için iki farklı uzmanla devrin kim tarafından yapıldığı izlenebilmeli, başka klinik erişimi açılmamalı, kapatılan takibin okuma ve yazma kuralları ayrı doğrulanmalı. Özel notların devirde görünürlüğü önce netleştirilir.
4. **Üretim ve cihazlar.** Sağlık verisi ve kayıt sistemi kapsamını netleştir, sonra güvenli barındırma, veritabanı göçü, hesap kurtarma, yedek ve dışa aktarma işlerini tamamla. Kabul için yedekten geri dönme denenir, bağımsız erişim incelemesi yapılır ve aynı örnek takip fiziksel Android/iOS cihazları ve Windows arasında baştan sona doğrulanır.
5. **İlk klinik kabulü.** Bir tek uzmanlı ve bir ekipli kurulumda aynı sürüm denenir. Klinik sahibi kurulum, atama, geri bildirim, devir ve kapatma akışlarını tamamlayabilmeli. Canlı hasta kullanımı üretim kabulünden sonra açılır. Ücretli FTR kullanımı başladıktan sonra beslenme ürünü için ayrı kabul listesi hazırlanır.

İlk geliştirme dilimi klinik egzersiz şablonlarıdır. Şablon günleri, kütüphane hareketlerini, set, tekrar ve süreyi saklar. Hasta bilgileri, atama tarihleri, özel açıklamalar ve mevcut görev kimlikleri şablona aktarılmaz. Şablon yeni atama taslağı olarak açılır. Şablonun silinmesi önceki atamaları ve geri bildirimleri etkilemez.

Muayene düzeltme akışında ilgili uzman mevcut kaydı gerekçe yazarak günceller. Geçmişte ölçümün önceki hâli, işlemi yapan uzman ve düzeltme zamanı korunur. Hasta dosyası ve grafikler düzeltilen kaydı bir kez gösterir.

Hasta listesinde Türkçe arama ve klinik kapsamına bağlı filtreler var. Uzman muayenesi olmayanları ve güncel FTR egzersiz programı bulunmayanları ayırabilir. İstanbul tarihine göre başlayıp henüz bitmemiş etkin egzersiz programları güncel sayılır. Listede son muayene, hasta adı ve son katılım isteğine göre sıralama bulunur.

İlgili uzman bir takibi gerekçeyle kapatıp yeniden açabiliyor. Kapalı takip iki tarafa da geçmişi okuma imkânı veriyor, yeni klinik kaydı kabul etmiyor ve yeniden katılım koduyla kendiliğinden açılmıyor. Durum geçmişini ve gerekçelerini yalnızca ilgili uzman görebiliyor.

Mevcut uzman hesabı kendi e-postasına bağlı daveti kabul ederek başka bir FTR kliniğine katılabiliyor. Klinik sahibi bekleyen davetleri listeleyip iptal edebiliyor. Kullanılmış veya yenilenmiş bir davet eski ekrandan iptal edilemiyor.

Hasta devrinde mevcut uzman isteği dosyadan başlatıyor. Hasta ve hedef uzman **Hasta devirleri** ekranından sırasıyla onaylıyor. Devirde paylaşılan kayıtlar korunuyor, eski uzmanın dosya erişimi sona eriyor ve yeni uzman önceki özel notlara erişemiyor.

Uzman ekipten ayrılabiliyor veya klinik sahibi üyeliğini kaldırabiliyor. Bekleyen hasta isteği, açık veya kapalı takip uzmana bağlıysa ayrılma engellenir. Kapalı takip hasta ve yeni uzmanın onayıyla devredilebilir ve salt okunur kalır. Ayrılma tamamlanınca üyelik, hasta katılım kodu ve uzmana yönelen açık devir istekleri kapanır. Diğer kliniklerdeki üyelikler korunur.

Devir için kabul ölçütleri:

1. Yalnızca atanmış uzman, aynı kliniğin etkin uzmanlarından birine devir isteği başlatabilir. İstek beklerken hasta dosyasının mevcut yetkileri korunur.
2. Hasta hedef uzmanı görüp devri kabul edebilir veya reddedebilir. Hedef uzman da devri üstlenmeyi onaylar. İki onay gelmeden dosya açılmaz.
3. Başarılı devirde tek takip kaydı ve geçmiş sürümler korunur. Eski uzmanın dosya erişimi kapanır. Yeni uzman paylaşılan geçmişi görür. Takip açıksa yeni kayıt ekleyebilir. Önceki özel notlar ve bu notları içeren düzeltme geçmişi erişim dışında kalır.
4. İptal, ret, tekrarlı istek, kapanan takip ve ekipten ayrılmış hedef uzman ayrı ayrı sınanır. Eski mesajların yazarı devirden sonra da doğru gösterilir.

PostgreSQL için ilk şema ve `python -m eftr.cli migrate` komutu var. API yalnızca beklediği PostgreSQL şema sürümüyle açılıyor. Yerel SQLite örnekleri kendi dosyalarında çalışmaya devam ediyor. PostgreSQL 17 ile boş kurulum, şema eşleşmesi, yeniden çalıştırma ve kurmaca hesabın korunması sınanıyor.

PostgreSQL ve bağlı ek dosyalar birlikte yedeklenebiliyor. Yedekten dönüş ayrı, boş bir PostgreSQL hedefi ve yeni bir dosya klasörü kullanıyor. Yedekten açılan örnek takipte klinik kayıtları ve dosya erişim kuralları doğrulanıyor. Üretim yedeklerinin alınacağı şifreli ortam, saklama süreleri ve canlı sistemde geri dönüş provası açık.

E-posta doğrulama ve hesap kurtarma için uygulamada tek kullanımlık kod kullanılıyor. Parola sıfırlaması önceki oturumları kapatıyor. Yerel testlerde kurmaca teslim kullanılıyor. Üretim göndereni, teslim provası ve klinik kabulü açık.

Kullanıcı Profil ekranından etkin oturumlarını görüyor ve diğer cihazlardan tek tek veya toplu çıkış yapabiliyor. Windows, Android ve iOS istemcileri HTTPS sunucusunda açılan oturumu kullanıcı seçerse cihazın güvenli deposunda saklıyor. Uygulama yeniden açıldığında sunucu oturumu doğruluyor. Fiziksel telefon denemesi açık.

Hasta ve atanmış fizyoterapist, açık veya kapalı FTR takibinin paylaşılabilir kayıtlarını ZIP olarak dışa aktarabiliyor. Muayene, egzersiz programı ve sürümleri, geri bildirim ve mesajlar JSON dosyasında yer alıyor. Ek dosyalar isteğe bağlı. Başka klinik veya uzmanın dosyası, özel notlar ve kapatma gerekçeleri arşiv dışında kalıyor.

Tek uzmanlı ve ekipli kurmaca klinikler API'de hasta kabulünden kapalı takip arşivine kadar aynı sürümle sınandı. Ekipli akışta iki onaylı hasta devri de denendi. Windows örnek akışları çalıştı ve Android debug APK derlendi.

API'nin üretim modu PostgreSQL, açık veri klasörü, e-posta göndereni ve HTTPS adresi bekliyor. Üretimde örnek veri yüklenemiyor. Güvenilen vekilin HTTPS bilgisiyle çalışan istekleri ve yanlış sunucu adının reddedildiğini otomatik testlerle sınadım. Ayrıca geçici sertifikayla gerçek yerel HTTPS açılışını denedim.

FTR pilotuna geçiş için ayrı bir HTTPS ortamında kurmaca kayıtlarla tekrar kabul yapılır. Gerçek göndericiyle SMTP, üretim yedeğinin şifreli saklanması ve geri yüklenmesi, saklama ve silme kuralları, bağımsız güvenlik incelemesi ve fiziksel Android/iOS cihaz senaryoları açık.

Uygulama açıkken konuşma ve okunmamış sayaçları yeni mesaj geldiğinde kendiliğinden yenilenir. İstemci bağlantı yeniden kurulduğunda son değişiklik işaretinden devam eder.

FTR klinik paketi kök HTTPS adresiyle derlenir ve örnek hesapları açmaz. Üretim sunucusu yalnız FTR kliniklerinin katılım ve takip akışını sunar. Gerçek sunucu adresiyle dağıtım ve fiziksel cihaz doğrulaması açık.

Ortak sunucu için PostgreSQL, API ve Caddy içeren Docker Compose yapılandırmasını ekledim. Kurmaca HTTPS ortamında hesap, kodla katılım, uzman onayı, iki yönlü mesaj teslimi ve yedekten dönüş otomatik doğrulanıyor. Telefon bildirim istemcisi ve teslim kuyruğu eklendi. Firebase proje ayarlarıyla gerçek arka plan bildirimi kabulü, gerçek alan adında kurulum ve ilk klinik kabulü açık.

Windows fizyoterapist uygulaması ve Android Pixel 7 emülatöründeki hasta uygulaması aynı geçici HTTPS/PostgreSQL servisine bağlandı. Hasta kodla katıldı, uzman onayladı ve iki tarafta da gelen mesaj kendiliğinden göründü. ARM64 ve x86_64 Android release paketleri kurmaca imza ve Firebase ayarlarıyla derlenip doğrulandı. Gerçek Firebase proje erişimi 401 hatası döndüğü için fiziksel telefonlarda arka plan teslimi sınanamadı.

19 Aralık 2026'da gerçek Firebase projesinin erişimi düzeltildi ve ücretlendirmesi kapalı kaldı. Android emülatöründe gerçek arka plan mesaj bildirimi, uygulamaya dönünce mesaj teslimi ve hesabın yerel test oturumundan çıkışı doğrulandı. Bilgisayar tabanlı, yalnız kurmaca hesapları kabul eden ücretsiz ngrok HTTPS test servisini açtım. İnternet üzerinden hasta katılımı, uzman onayı, iki yönlü mesaj teslimi, kurmaca e-posta doğrulaması ve parola sıfırlama geçti. Sabit test adresine bağlı Windows ve imzalı Android paketleri hazır. Fiziksel telefon, iOS/APNs, gerçek SMTP, bağımsız şifreli yedekleme ve güvenli üretim ortamı klinik kullanımı öncesinde açık.
