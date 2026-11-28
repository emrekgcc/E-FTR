# E-FTR arayüz akışları

28 Kasım 2026. Ürün analizi ve ekran taslağı aşaması. Geliştirici Emre Küçükgöçer.

## Uzman akışı

1. Hastalar listesinde onaylı hasta ve bekleyen katılım istekleri ayrı durumlarla gösterilir.
2. Uzman hasta dosyasını açar. Bu ilişkiye ait değerlendirmeleri, ölçümleri, programları, uygulama kayıtlarını, mesajları ve dosyaları görür.
3. Program hazırlarken hazır egzersiz seçer veya kendi içeriğini ekler. Hasta özelinde set, tekrar, süre, uygulama günleri ve açıklama belirler.
4. Hasta, egzersiz ve uygulama ayarları atama öncesinde gözden geçirilir.
5. Sunucu kaydı başarılı olduğunda atama tamamlanır. Başarısız işlem başarı mesajı göstermez. Yeniden deneme aynı atamayı iki kez oluşturmaz.
6. Uygulama kayıtları hasta dosyasındaki takip bölümünde görünür. Kaydın hastadan geldiği ve ait olduğu uygulama tarihi gösterilir.

## Hasta akışı

1. Hasta birden fazla uzmanı varsa takip almak istediği uzmanı seçer.
2. Bekleyen üyelikte onay bekleme durumu gösterilir. Program ve sağlık kayıtlarına erişim onaydan sonra başlar.
3. Günlük programda yalnızca ilgili tarihe planlanmış uygulamalar gösterilir. Program atanmaması ve o gün uygulama planlanmaması farklı boş durumlardır.
4. Egzersiz ayrıntısında medya, açıklama ve hastaya atanan uygulama ayarları görünür.
5. Hasta tamamlandı, kısmen uygulandı veya uygulanamadı durumunu bildirir. Açıklama ve ağrı kaydı ekleyebilir.
6. Kayıt sunucuya ulaştığında kaydedildi bilgisi gösterilir. Çevrimdışı kayıt tasarlanırsa bekleyen gönderim durumu ayrıca görünür.

## Mobil ve Windows yerleşimi

- Windows'ta hasta listesi ve hasta dosyası geniş ekrana uygun olarak yan yana düzenlenebilir. Form ve atama özeti birlikte incelenebilir.
- Mobilde hasta listesi, dosya, program formu ve atama özeti ardışık ekranlardır. Aynı alan ve iş kuralları korunur.
- Hasta için bugünkü program ve uygulama bildirimi önceliklidir. Uzman için hasta dosyası ve takip bilgilerine erişim önceliklidir.
- Farklı cihazdan gelen güncelleme, açık bir formdaki kaydedilmemiş değişikliği sessizce ezmez. Çakışma çözümü veri sözleşmesinde tanımlanacaktır.

## Kütüphane, şablon ve atama önerisi

- Kütüphane hareketin temel içeriğini barındırır. Klinik içeriklerin kaynağı ve kullanım hakkı kaydedilecektir.
- Şablon yeniden kullanılabilen program düzenidir.
- Atama hastaya özgü programı ve uygulama ayarlarını temsil eder. Geçmiş takip korunur. Sonraki değişikliklerde hangi sürümün hangi tarihte geçerli olduğu izlenir.
- Program güncellemesinin tamamlanmış ve gelecekteki uygulamalara etkisi geliştirme öncesi ayrıca netleştirilecektir.

## Örnek kabul koşulları

- Katılım onaylanmadan hasta atanan programlara erişemez.
- Başka uzmanla olan ilişki kimliği kullanılarak mesaj, ölçüm veya dosya okunamaz.
- Uzman geçerli egzersiz, hasta ve program ayarlarıyla atama yapabilir.
- Hasta başka bir uzmanla takip seçtiğinde önceki takibin verileri gösterilmez.
- Hasta bildirimi doğru atama, uygulama tarihi ve egzersize bağlanır.
- 0 ağrı geçerli kayıttır. Boş alan ölçüm yok anlamındadır. Eksik günler grafiklerde 0 yapılmaz.
- Aynı ölçümün farklı tarafları, farklı birimleri ve karşılaştırılamayan yöntemleri tek seride karıştırılmaz.
- İki cihazda aynı uygulama kaydedildiğinde veya işlem tekrar gönderildiğinde yinelenen kayıt oluşmaz. Değişiklik geçmişi korunur.
- Erişim kontrolleri sunucuda doğrulanır. Menülerin gizlenmesi tek başına erişim kontrolü sayılmaz.

## Bu turdaki ekran taslağının sınırı

Konuşma içindeki etkileşimli taslak, tek örnek hasta ile program atama ve geri bildirim akışını gösterir. Tüm kayıtlar örnektir. Uzman-hasta ve Windows-mobil geçişleri aynı yerel durumu paylaşır. Medya ekleme alanı yalnızca ekran yapısını gösterir. Gerçek dosya yükleme, hesap, yetkilendirme, bildirim, cihaz senkronizasyonu ve veri saklama bağlantısı bulunmaz.

Hasta dosyası sekmeleri, mesajlaşma, katılım onayı ve beslenme planının ayrıntılı ekranları sonraki taslaklara aittir. Muayene/ölçüm taslağı aşağıda tanımlanmıştır. Buradaki örnek hasta ve egzersiz değerleri klinik öneri değildir.

## Muayene ve ölçüm akışı

1. Uzman ilgili hastanın kendi takip alanını açar. Seçili ölçüm ve yöntem için tarihli geçmiş ve grafik gösterilir.
2. Yeni değerlendirmede tarih, yöntem, alana uygun ölçümler ve takip notu girilir. Yapılmayan ölçümler boş kalabilir. Ölçüm içermeyen taslak kaydedilmez.
3. Kaydedilen değerlendirme geçmişe yeni kayıt olarak eklenir. Önceki kayıtlar değişmez.
4. Ölçüm seçimiyle ilgili seri açılır. Yöntem değiştirildiğinde yalnızca o yöntemle elde edilen kayıtlar karşılaştırılır.
5. Hasta kendi uzmanıyla olan takipte paylaşılabilir ölçümleri görebilir. Uzman değerlendirmesi oluşturma işlemi hasta görünümünde bulunmaz.
6. Hasta başka uzmanını seçtiğinde o takibe ait ölçüm tanımları ve geçmiş gösterilir.

Windows'ta hasta özeti ve takip alanı solda, ölçüm/grafik ve yeni değerlendirme sağda yer alır. Mobilde bölümler dikey sıralanır. Görünüm değişince örnek kayıtların durumu korunur.

Örnek fizyoterapi alanları boyun sağa dönüş hareket açıklığı ve hareket sırasındaki boyun ağrı şiddetidir. Örnek beslenme alanları kilo, vücut yağ oranı ve kas kütlesidir. Bu örnekler kesin klinik ölçüm listesi değildir. Gerçek şablon ve yöntem tanımları uzmanla doğrulanacaktır.

Taslakta aynı tarih/yöntemle ikinci değerlendirme engellenir. Üründe aynı gün birden fazla muayene desteklenecek, tekrar gönderim benzersiz işlem kimliğiyle yönetilecektir. Bu prototip kolaylığı ürün kuralı sayılmaz.

Ölçüm taslağındaki notlar hasta tarafından görülebilir örnek notlar olarak sunulmuştur. Özel uzman notunun görünürlüğü ayrıca kararlaştırılacaktır. Veri ilişkileri ve erişim taslağı `VERI_VE_YETKILER.md`, iş sırası `GELISTIRME_PLANI.md` belgesindedir.

## 28 Kasım 2026 - Klinik çalışma ekranları

Güncel Flutter uygulamasında açılış tek giriş formudur. Slogan alanı, karşılama cümleleri ve işlemle ilgisi olmayan alt açıklamalar kaldırılmıştır. Hasta listesi tabloya dönüşür; dar ekranda satırlar alt alta düzenlenir. Arama, mesaj filtresi ve katılım istekleri aynı listede bulunur.

Hasta dosyası Genel bakış, Programlar, Ölçümler, Mesajlar ve Dosyalar bölümlerinden oluşur. Genel bakış son ölçümleri, muayeneyi, programı ve son kayıtları toplar. Ölçüm kartından ilgili yöntemle grafiğe geçilir. Özel uzman notu hasta yanıtına eklenmez. Ölçüm grafiğinde aynı yöntem korunur; eksik değer çizgiyi keser. Ağrı ölçeği 0–10 kalır; kilo gibi diğer seriler verinin aralığında çizilir. Değişim yönü otomatik klinik değerlendirme olarak etiketlenmez.

Arayüzde Inter yazı tipi, nötr yüzeyler, dar kenarlıklar ve sınırlı mavi vurgu kullanılır. Masaüstünde kalıcı gezinme ve kayıt kısayolları vardır; telefon görünümünde alt gezinme ve yatay kaydırılabilir dosya sekmeleri kullanılır. Beslenme görevlerinde ağrı alanı varsayılan olarak gösterilmez; eski bir ağrı kaydı varsa düzenleme olanağı korunur.

Tasarım incelemesinde [Karri Saarinen ve Linear ekibinin yeniden tasarım çalışması](https://karrisaarinen.com/posts/how-we-redesigned-the-linear-ui/), [Rauno Freiberg'in etkileşim örnekleri](https://rauno.me/craft) ve [Jane'in klinik dokümantasyon ekranları](https://jane.app/features/clinical-documentation) referans alınmıştır. Gezinme hiyerarşisi, yoğunluk ve kayıt geçmişinin gruplanması incelenmiş; marka veya ekran varlıkları kopyalanmamıştır. Inter, [resmî kaynağından](https://github.com/rsms/inter) alınmıştır; OFL lisansı uygulamanın font klasöründedir.

Örnek ortamda dört ana hesap açılıştan seçilir. Bu işlem gerçek yerel oturum açma isteği gönderir. Hesap değişiminde oturum, dosya görünümü ve görsel önbellek temizlenir. Normal girişten ayrı kurulan FTR/beslenme örnekleri `.local/scenarios` altında kalır; yukarıdaki eski web taslaklarının sınırlamaları güncel Flutter ekranlarını tanımlamaz.

## 28 Kasım 2026 - Hareket seçimi ve öğün planı

FTR program düzenleyicisindeki Hareket kütüphanesi, bölge ve isim aramasıyla açılır. Hareketler + ile ya da masaüstünde seçilenler alanına sürüklenerek toplanır. Seçilenler sıralanabilir ve çıkarılabilir. Programa eklendikten sonra set, tekrar, süre, gün ve hasta açıklaması ayrı düzenlenir. Hazır hareketlerin şeması ve kaynak YouTube bağlantısı hasta programında da görünür. Uzmanın kendi görsel/MP4 yükleme akışı devam eder.

Beslenme takiplerinde Programlar sekmesi yedi günlük öğün planlarını da gösterir. Uzman haftayı seçer; kahvaltı, iki gündüz ara öğünü, öğle, akşam ve gece öğünü alanlarına besin ekler. Masaüstünde soldaki kütüphaneden sürüklenebilir; telefonda öğünün + düğmesi seçim panelini açar. Satırda gram, kaynakta varsa porsiyon ve hastaya açıklama bulunur. Besin veya miktar değişince günlük toplamlar yenilenir ve günün tamamlandı işareti kaldırılır.

Günü kopyala aynı haftanın seçilen günlerine aktarır. Liste olarak kaydet kliniğe özel şablon oluşturur; hasta açıklamalarını, enerji gereksinimini ve tamamlandı işaretlerini taşımaz. Hazır liste yükle mevcut taslak doluysa değiştirme onayı ister. Atanan planın hasta görünümü salt okunurdur. Önceki sürümler görülebilir; farklı cihazda eski sürümle kaydetme 409 ile reddedilir.

Ürün / tarif ekle ile isim, hazırlanış, toplam gram ve makrolar girilir. Referans besin açıklaması ve uzman girdisi birbirinden ayırt edilir. Enerji ihtiyacı ayrı formdadır; manuel uzman değeri veya gerekli bilgilerle denklem tahmini alınır. Yedi gün tamamlanmadan haftalık açık hesaplanmaz. Kaynak ve hesap ayrıntıları `KUTUPHANE_KAYNAKLARI.md` içindedir.
