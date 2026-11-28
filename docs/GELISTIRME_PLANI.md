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
2. Çok uzmanlı klinik ekipleri, hasta tarafından tarihli kilo girişi ve muayene düzeltme akışını tasarlamak.
3. Program revizyonunun geçmiş gün planına etkisini ve program/takip sonlandırmayı netleştirmek.
4. Android SDK lisansları sonrasında Android cihaz derlemesi; macOS/Xcode ile iOS testi.
5. E-posta doğrulama, parola sıfırlama, güvenli kalıcı giriş ve oturum ekranları.
6. HTTPS sunucusu, PostgreSQL/göçler, şifreleme, yedekleme/geri yükleme, veri politikaları ve bağımsız güvenlik incelemesi.
7. Sayfalama, kapasite, çevrimdışı kuyruk ve push bildirimleri.

Bu sürüm ürün değerlendirmesi için çalışır; klinik üretim kabulü olarak değerlendirilmez. Eski tablo ve taslak kontrolleri kararların geçmişini göstermek için korunmuştur.
