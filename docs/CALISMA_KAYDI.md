# Çalışma kaydı

## Depo başlangıcı

- E-FTR için ayrı Git deposu yapısı hazırlandı.
- Güncel kullanıcı arayüzü ve istemci tarafı Word belgesi `docs` klasörüne alındı.
- Proje kapsamı, teknik kararlar ve her geliştirme turu sonunda commit/push yapılması kuralı yazıldı.
- Gizli anahtarlar, yerel ayarlar ve gerçek hasta verileri için `.gitignore` eklendi.
- Bu aşamada uygulama kodu veya çalışır Firebase bağlantısı bulunmuyor.

Doğrulama: Word belgesinin kaynakla birebir aynı olduğu SHA-256 özetiyle doğrulandı. Ortam dosyaları, gizli anahtar klasörü, hasta verisi ve derleme çıktılarının Git tarafından dışarıda bırakıldığı kontrol edildi. İlk yerel commit `56d17b3` ile oluşturuldu.

## GitHub bağlantısı

- `emrekgcc/E-FTR` özel GitHub deposu oluşturuldu.
- Yerel `origin`, `https://github.com/emrekgcc/E-FTR.git` adresine bağlandı.
- Ana dal `main` olarak kullanılıyor.
- Her geliştirme turunun sonunda kontrol, commit, push ve uzak commit doğrulaması uygulanacak.
- Bu adımda uygulama geliştirilmedi; proje belgeleri ve depo ayarları hazırlandı.

Sonraki geliştirme: Flutter iskeleti ve örnek verilerle hasta/uzman ekranları.

## Arayüz belgesinin anlatım dili

- Birinci tekil şahıs ifadeleri resmî ve edilgen anlatıma dönüştürüldü.
- Proje kapsamı, teknik kararlar, tablolar, başlıklar ve biçim ayarları korundu.
- Belgenin 11 sayfası görsel olarak kontrol edildi. İçindekilerdeki 24 bağlantı korundu.
- Bu turda uygulama kodunda geliştirme yapılmadı.

## 28 Kasım 2026 - Ürün akışları ve ekran taslağı

- Android, iOS ve Windows hedefleri, teknik yöneticiyle klinik kurulumu, uzman daveti ve uzman onaylı hasta katılımı belgelendi.
- Bir hastanın farklı uzmanlarla ilişkilerinin ayrı tutulması, profil görseli, tarihli muayene ölçümleri ve ağrı şiddeti takibi kapsama işlendi.
- Hazır egzersiz ve uzmanın kendi içeriğiyle program hazırlama akışı yazıldı. Şablon ve atama geçmişi kuralları öneri olarak işaretlendi.
- `ARAYUZ_AKISLARI.md` içinde uzman/hasta ekranları, mobil/Windows yerleşimi ve kabul koşulları hazırlandı.
- Konuşmada örnek kayıtlarla etkileşimli ekran taslağı hazırlandı. Ürün kodu ve canlı servis bağlantısı bu çalışmaya dahil değildir.
- Önceki Word belgesi değiştirilmedi. Güncel planın Markdown belgelerinde olduğu teknik kararlar belgesine işlendi.

Doğrulama: Yerel önizlemede hasta dosyasından program düzenlemeye geçiş, değiştirilen set/tekrarın atama özetine yansıması, program atama ve hasta programına erişim kontrol edildi. Windows program formu ve mobil hasta bildirim formu görsel olarak incelendi. Tarayıcı oturumu kesildiğinden hasta bildirimini kaydedip uzman ekranında görme adımının son kontrolü tamamlanamadı. Gerçek cihaz senkronizasyonu ve sunucu yetkilendirmesi henüz uygulanmadı. Git boşluk kontrolü çalıştırıldı.

## 28 Kasım 2026 - Muayene takibi ve veri ilişkileri

- Önceki turdaki hasta bildirimi kontrolü tamamlandı. Kısmi uygulama, 0/10 ağrı ve açıklama uzman ekranında doğrulandı.
- Tarihli değerlendirme, ölçüm girişi, yöntem seçimi, geçmiş ve değişim grafiği için etkileşimli taslak hazırlandı.
- Örnek fizyoterapi ve beslenme takipleri ayrı kayıtlarla gösterildi. Taslakta klinik referans aralığı veya otomatik klinik yorum kullanılmadı.
- `VERI_VE_YETKILER.md` ile kavramsal kayıtlar, erişim matrisi ve açık kararlar yazıldı.
- `GELISTIRME_PLANI.md` ile tamamlanan analiz, açık işler ve kabul koşulları kaydedildi.
- 360 piksel mobil görünüm ve Windows yerleşimi görsel olarak incelendi. Boş ölçüm, 0 değer, yeni kayıt, yöntem ayrımı ve tekrar kayıt uyarısı denendi. Tarayıcı hata günlüğünde hata görülmedi.
- Her iki taslağın JavaScript sözdizimi ve grafik yapılandırmasını üreten aynı fonksiyonun beş ölçüm için çıktısı yerelde kontrol edildi. Sıfır, eksik değer ve gün farkı hesapları doğrulandı. Bileşenin ek şema doğrulayıcısı sistemde `python3` komutu bulunamadığı için çalıştırılamadı; bu kontrol başarılı sayılmadı.
- Hasta görünümü bu taslakta paylaşılabilir uzman notlarını da gösterir. Özel uzman notu görünürlüğü henüz kararlaştırılmadı.

Uygulama kodu, gerçek kimlik doğrulama, sunucu yetkileri ve cihazlar arasında canlı veri aktarımı bu aşamada bulunmuyor. Ekranlardaki bütün hasta ve ölçüm kayıtları örnektir. Kesin klinik şablonlar alan uzmanıyla doğrulanacaktır.

## 28 Kasım 2026 - Ortak servisin ilk çalışan sürümü

- Hasta kaydı, parola ile giriş, oturum sonlandırma ve operatör davetiyle uzman aktivasyonu eklendi.
- Kodla katılım, uzman onayı, bağımsız bakım ilişkileri ve sunucu erişim kontrolleri uygulandı.
- Program ve değişmez sürüm geçmişi, hasta geri bildirimi, klinik ölçütleri ve tarihli muayeneler yazıldı.
- Özel uzman notu hasta API yanıtından çıkarıldı. Sıfır ve eksik ölçüm ayrı tutuldu.
- Mesajlar, okunmamış sayısı, yetkili dosya yükleme/indirme ve sınırlı denetim olayları eklendi.
- Yazma tekrarları için atomik işlem kimliği; program ve geri bildirim için sürüm kontrolü eklendi.
- Rastgele parolalı, tamamı kurmaca örnek kurulum ve klinik açma komutları hazırlandı.

Doğrulama: 7 API entegrasyon testi geçti. Başka klinik erişimi, onay öncesi erişim, rol yükseltme reddi, özel not filtresi, sıfır/eksik değer, dosya yetkileri, oturum iptali/süresi, giriş denemesi sınırı ve eşzamanlı aynı mesajın tek kayda dönüşmesi kontrol edildi. İlk testte Windows saat dilimi verisi eksikti; `tzdata` eklenerek düzeltildi. Starlette TestClient bağımlılığının httpx geçişi için bir kullanımdan kaldırma uyarısı vardır; test başarısını engellemez. Kısıtlı terminalde Windows yerel soketi engellendiğinden testler izinli yerel süreçte çalıştırıldı.

Flutter Android/iOS/Windows projesi oluşturuldu; istemci çalışması sürüyor. Henüz E-FTR Windows derlemesi doğrulanmadı. Android SDK lisansları kabul edilmemiştir; iOS için macOS/Xcode gerekir. Gerçek hasta kullanımı, uzaktaki barındırma ve üretim güvenliği tamamlanmış değildir.

## 28 Kasım 2026 - Windows uygulaması ve medya

- Android/iOS/Windows Flutter kaynakları ile ortak giriş, hasta/uzman alanları ve responsive yerleşimler geliştirildi.
- Hasta katılım onayı, program hazırlama/güncelleme, kendi hareketini kütüphaneye kaydetme ve hasta bildirimi servise bağlandı.
- Hazır içerik, kişisel set/tekrar/süre/gün/not, görsel ve MP4 dosyası ayrı ele alındı. Kütüphane şablonuna hastanın özel parametreleri kopyalanmıyor.
- Tarihli muayene ve yöntem/cihaz ayrımı, özel ölçütler, muayene ve hasta bildirimi ağrı grafikleri eklendi. Ağrı eksikliği ile 0 farklıdır.
- Programın eski sürümleri görünür; tamamlanan görevin eski adı kendi sürümünden alınır.
- Mesajlar, okunmamış sayısı, dosya kaydetme, isteğe bağlı profil fotoğrafı ve simge seçimi eklendi.
- Profil görselleri sunucuda boyut/biçim kontrolünden ve metadata temizliğinden geçiyor. Atanmamış kütüphane videosu hasta tarafından okunamıyor.
- Klinik değişiminde ve çıkışta geç gelen istek sonuçları yok sayılıyor; görsel önbelleği temizleniyor. Anahtar kalıcı dosyaya yazılmıyor.
- Eşzamanlı giriş sınırı atomik veritabanı işlemiyle düzeltildi; SQL hata çıktısında parametre gösterimi kapatıldı.
- Windows video paketinin URL portu/şema hatası kaynak ve lisans korunarak yerel pakette düzeltildi. Sertifika kontrolü gevşetilmedi.
- Uzun dosyada sekmelerin kaybolması giderildi; sekmeler ve yenileme kaydırırken görünür kalıyor. Sabit başlığın büyük yazı yüksekliği yerleşim testiyle düzeltildi.
- Varsayılan Flutter simgeleri E-FTR hareket simgesiyle değiştirildi; vektör kaynak ve üretim aracı eklendi.
- Yerel başlatıcı, ayrı örnek veritabanında native test aracı ve sürümü sabitlenmiş GitHub Actions kontrolleri eklendi.

Doğrulama: 13 API entegrasyon testi, 6 Flutter birim/yerleşim testi geçti. Uzman/hasta native testinde farklı oturumdan mesaj ve 5'ten 0'a ağrı seçimi doğrulandı. Ayrı native MP4 testi dosyanın 320×180 açıldığını, zamanın ilerlediğini, duraklatmayı ve oynatıcının kapanmasını doğruladı. Windows hasta grafiği ve sabit sekmeler görsel olarak incelendi. Son yalıtılmış test ve release sonuçları aşağıdaki kapanışta kaydedilecektir.

İlk video testleri başarısız oldu; neden oynatıcının her URL'yi HTTPS/443'e yönlendirmesiydi. Bu hata düzeltilmeden başarılı olarak sayılmadı. İlk native tıklama/kaydırma kontrollerindeki uyarılar giderildi; son hasta testi hedefe ulaşmayan tıklamaları hata kabul eder. Starlette TestClient için httpx geçiş uyarısı sürmektedir.

Gerçek hasta yayını yapılmadı. Android lisansları ve iOS derleme ortamı eksiktir; üretim güvenliği ve açık ürün kararları README ve geliştirme planında tutulur.

Kapanış doğrulaması: Kilitli paketlerle temiz Windows release derlemesi geçti. Statik analiz temiz; 13 API ve 6 Flutter testi geçti. Yalıtılmış örnek veritabanında iki native Windows akışı da geçti; gerçek geliştirme veritabanı bu son testlerle değiştirilmedi. Windows grafik/sekme görünümü görsel olarak incelendi. Önceki teknik QA program/mesaj/dosyaları yalnızca ayrılmış örnek kayıtlardan temizlendi, öncesindeki yerel yedek korundu. Başlatıcı dosya kontrolü ve release açılış kontrolü yapıldı. Bilinen gizli anahtar biçimleri, yerel veritabanı/hesap dosyaları ve build çıktılarını stage dışı tutma kontrolü uygulandı. Üçüncü taraf paketin özgün biçimi ve lisansı korunmuştur; upstream kaynakta yalnızca belirtilen HTTP dosyası değiştirilmiştir. GitHub doğrulama sonucu gönderimden sonra ayrıca izlenecektir.

## 28 Kasım 2026 - Mesajın okundu sınırı

Son incelemede, mesajlar yüklenirken araya giren yeni iletinin sunucu saatiyle yanlışlıkla okundu sayılabildiği görüldü. Önce bu durumu gösteren test çalıştırıldı ve hata doğrulandı. Okuma isteği artık ekranda yüklenen son gelen mesajın kimliğini gönderir. Sunucu yalnızca bu mesaja kadar ilerler; eski bir cihaz isteği okuma konumunu geriye alamaz. Mesaj alanı açıkken yeni yüklenen gelen mesajlar da işaretlenir; başarısız isteklerde tekrar denemesi sınırlandırılır.

API testi 14'e çıktı ve geçti. Flutter analiz/yerleşim kontrolleri ve bağımsız native akışlar son kodla yeniden çalıştırılıyor. Önceki commit'in GitHub API/Windows kontrolleri başarılıdır; bu düzeltmenin gönderimi ayrıca doğrulanacaktır.

Bu düzeltmenin son kontrolü: 14 API testi ve 6 Flutter testi geçti; analiz temiz. Ayrı örnek ortamında iki native Windows akışı yeniden geçti ve release derlemesi üretildi. Gönderim öncesinde kayıt sınırı, klinik aidiyeti ve geriye giden okuma isteği kontrol edildi.

## 28 Kasım 2026 - Arayüz ve örnek vakalar

- Yeşil bölünmüş giriş sayfası kaldırıldı. Giriş/kayıt/uzman daveti aynı sade form yapısında tutuldu; slogan ve karşılama açıklamaları çıkarıldı.
- Inter yazı tipi, nötr yüzeyler, koyu gezinme ve sınırlı mavi vurgu içeren ortak tasarım uygulandı. Fontun OFL lisansı kaynakla ve uygulama varlıklarıyla dağıtılır.
- Hasta listesi masaüstünde tabloya, dar ekranda okunabilir satırlara dönüştü. Ad/klinik/tanı araması, okunmamış mesaj filtresi ve katılım istekleri eklendi. Liste özetleri yalnızca onaylı ve yetkili ilişki için gönderilir.
- Hasta dosyasına Genel bakış eklendi: ölçüm kartları/grafikler, son muayene, program, görüşme geçmişi ve son geri bildirimler. Karttan ölçümün yöntemine geçilir; sekme değişiminde kaydırma konumu sıfırlanır.
- Sekmeler düğme ve alt çizgi düzenine geçti. Program geçmişi başlangıçta sekiz kayıt gösterir; diğer kayıtlar açılabilir. Ağrı 0 ve ölçülmemiş değer ayrı kalır. Grafik eksenleri okunabilir adımlara yuvarlanır; farklı yöntemler birleştirilmez.
- Beslenme görevlerinin yeni geri bildiriminde ağrı sorulmaz. Daha önce ağrı içeren bir beslenme kaydının düzenlenmesi korunur.
- FTR ve beslenme için ayrı yerel senaryo veritabanı, rastgele parolalar ve gerçek oturum açan dört hesaplı seçim ekranı eklendi. Mevcut geliştirme kayıtları sıfırlanmadı.
- FTR vakasında altı muayene, iki program sürümü, dört haftalık görev kayıtları, eksik ölçüm, 0 ağrı ve mesajlar bulunur. Beslenme vakasında beş görüşme, dört ölçüt, vardiya değişikliğiyle program güncellemesi ve öğün geri bildirimleri vardır. Ek hasta ve bekleyen katılım isteği de bulunur.
- EFTR-Demo.cmd örnek ortamı boş bir yerel portta başlatır. EFTR-Baslat.cmd önceki geliştirme ortamını korur. Yerel hesap/parola dosyaları Git'e veya uygulama paketine alınmaz.

Doğrulama: 15 API testi ve 6 Flutter birim/yerleşim testi geçti. Bu turda üç bağımsız Windows native testi geçti: uzman/hasta mesaj ve ağrı akışı, yetkili MP4 oynatımı ve dört demo hesabıyla FTR/beslenme geçişi. Yeni API testi özel not, klinik ayrımı, onay bekleyen kayıtların özeti, geçmiş sürümler, 0/eksik ölçüm ve beslenme kayıtlarını doğrular. Son küçük görsel düzenlemeler sonrasında statik analiz temizdir ve Windows release yeniden derlenmiştir. Testler ayrı veritabanlarında çalıştı.

Açılış, hasta tablosu ve FTR grafik ekranı gerçek Windows uygulamasında görsel olarak incelendi. Kullanıcının Esc tuşuyla ekran kontrolünü durdurması üzerine başka masaüstü girdisi yapılmadı; son küçük düzenlemelerin görsel incelemesi tekrar edilmedi. Android/iOS cihaz doğrulaması ve gerçek hasta yayını bu turun kapsamında yapılmadı. Önceki üretim sınırlamaları sürer.

## 28 Kasım 2026 - Hareket kütüphanesi ve öğün planlama

- FTR için 14 özgün 2D hareket şeması, bölge/isim araması, çoklu seçim, seçilenleri sıralama ve sürükleyerek ekleme eklendi. Hazır hareketlerin YouTube bağlantıları resmî NHS kaynak sayfalarından alındı. Videolar indirilmez; kullanıcı isteğiyle dış tarayıcıda açılır. Kaynak bilgisi program sürümüne kaydedilir. Özel görsel/MP4 akışı korunmuştur.
- USDA FoodData Central SR Legacy kaynağından 500 farklı besin seçildi. Türkçe başlık, özgün kaynak tanımı, çiğ/pişmiş ayrımı, kaynak kimliği/sürümü, 100 g değerleri ve kaynak porsiyonları saklandı. Türkiye ürünü laboratuvar analizi veya TürKomp verisi olarak sunulmadı. TürKomp ticari kullanım koşulları nedeniyle kopyalanmadı. İçe aktarıcı, öncelik listesi ve CC0 kaynak belgesi depoya eklendi.
- Kahvaltı, ara öğünler, öğle, akşam ve gece öğünü için yedi günlük plan hazırlandı. Masaüstünde besini öğüne sürükleme veya + ile ekleme, telefonda öğünün seçim paneli, gram/porsiyon düzenleme ve günlük enerji/protein/karbonhidrat/yağ/lif toplamları eklendi. Bilinmeyen değer sıfır sayılmıyor.
- Kliniğe özel hazır listeler, gün kopyalama ve uzmanın ürün/tarif eklemesi uygulandı. Tarifin toplam gramına girilen değerler sunucuda 100 grama çevrilir. Enerji boşsa yaklaşık 4/4/9 hesabı etiketlenir. Hasta açıklamaları, enerji ihtiyacı ve tamamlandı işareti hazır listeye kopyalanmaz.
- Enerji ihtiyacı manuel uzman değeriyle veya gerekli bilgiler ve uygunluk onayıyla Mifflin–St Jeor tahminiyle belirlenir. Yaş, cinsiyet katsayısı ve aktivite çıkarımla doldurulmaz. Yedi gün tamamlanmadan haftalık açık gösterilmez. Sonuç planın tahmini enerji dengesidir; gerçek tüketim veya kilogram kaybı tahmini değildir.
- Plan sürümleri, işlem tekrarında tek kayıt, farklı cihaz çakışması ve başka kliniğin özel besin/hareketini kullanma sınırları sunucuda uygulandı. Hasta atanmış planı ve geçmişi okur; uzman planlar.
- Yeni `clinical-workbench-v2` örnek ortamında Elif'in yedi günlük planı, örnek yoğurtlu yulaf tarifi ve hazır liste bulunur. FTR örneğine kaynaklı hareket eklendi. Önceki v1 ve normal geliştirme veritabanları korunur. Başlatıcı v2'yi açar.

Doğrulama: 22 API testi ve 14 Flutter birim/yerleşim testi geçti; analiz temizdir. Dört ayrı Windows native akışı geçti: yeni besin sürükleme/plan/şablon/hasta okuması/FTR ataması, dört demo hesabı, uzman-hasta mesaj/ağrı akışı ve yetkili MP4 oynatımı. Testler rastgele hesaplı ayrı veritabanlarında çalıştı. İlk yeni native denemede şablon adı penceresi kapanırken erken bırakılan metin denetleyicisi hatası bulundu; kendi yaşam döngüsüne sahip pencereyle düzeltildi ve aynı akış yeniden geçti. Tam sayı yaşın `25,0` yazımı için ek form regresyonu geçti. Telefon ve masaüstü büyük yazı yerleşimleri otomatik test edildi.

Bu turda pencere görüntüsü örtüldüğünden yeni ekranların bağımsız görsel incelemesi tamamlanmış sayılmadı. Android/iOS cihaz denemesi, klinik hareket tekniği onayı ve üretim yayını yapılmadı. Referans ve hesap sınırlamaları `KUTUPHANE_KAYNAKLARI.md` içinde açıklanmıştır.

Kapanış: Windows 0.3.0 release derlemesi ve başlatıcının dosya kontrolü geçti. İçe aktarıcının resmî arşivden yeniden hesapladığı 500 kayıt depodaki katalogla birebir aynı çıktı. Git boşluk kontrolü ve bilinen gizli anahtar biçimleri taraması temizdir. Yerel hesap/parola/veritabanı dosyaları ve indirilmiş arşivler stage dışındadır. Gönderimden sonra uzak commit ve GitHub Actions sonucu ayrıca okunacaktır.

## 28 Kasım 2026 - Vize sunumu

Vize şablonundaki başlıklar E-FTR'ye göre dolduruldu. Sunumda 10 veri gereksinimi, 10 işlevsel gereksinim ve beş senaryo akışı bulunuyor. Beş örnek fonksiyon servis kodundan gövdeleriyle alındı; girdi, sonuç ve örnek kullanım eklendi. Fizyoterapist ve diyetisyen aynı uzman rolünün ayrı kullanımları olarak listelendi. Üç arayüz sayfası ve bir mobil görünüm örneği kullanıldı. Toplam 23 slayt var.

Kod örneklerinin uygulama kaynağıyla aynı olduğu Python sözdizimi ağacı karşılaştırmasıyla kontrol edildi. Besin hesabı ve Türkçe arama örnekleri çalıştırıldı. PowerPoint paket, font ve yerleşim kontrolleri geçti. Uygulama ekranları kurmaca verilerle alındı. Masaüstü uygulamasının kodu bu turda değişmedi. Sunum bağlantısı README'ye eklendi. Commit başlıklarının kısa Türkçe yazılması çalışma kuralına işlendi; geçmiş commit'ler değiştirilmedi.


## 30 Kasım 2026 - Arayüz güncellemesi

Hasta ve uzman için hazırlanan 36 ekranlık tasarımı netleştirip Flutter uygulamasına aktardım. Ortak temayı, beyaz sol menüyü, mobil kısayolları ve hasta klinik kartlarını düzenledim. Uzman paneline kayıt sayılarını ekledim. Egzersiz kütüphanesini geniş ekranda atama formunun yanına aldım; hareket eklemeyi ve sürüklemeyi mevcut kayıt akışına bağladım. Telefonda kütüphaneyi ayrı açılacak şekilde bıraktım. Beslenme toplamlarını bilgisayarda sağ sütuna taşıdım. Yazı büyüyünce taşan gün tamamlama satırını ve geniş alanda oranı bozulan hareket şemasını düzelttim.

14 Flutter testi geçti. Kurmaca servis kayıtlarıyla altı güncel görünümü ayrıca render edip kontrol ettim. Bu işlem fiziksel telefon testi değil. Dart analizinde hata kalmadı ve Windows release derlemesini aldım. Sunumun 16–19. sayfalarındaki görüntüleri yeni Flutter ekranlarıyla değiştirdim. Rol tablosunu ve son durum açıklamasını da güncelledim; sunumu 23 slaytta tuttum.

Uzak sunucu kurulumunu, gerçek Android/iOS cihaz denemelerini ve üretim yayınını henüz yapmadım. Yerel örnek servisi ve mevcut kullanıcı kayıtlarını korudum.

## 30 Kasım 2026 - Proje açıklamaları

README’deki açıklamaları, neyi yaptığımı daha doğrudan anlatacak şekilde düzenledim. Uzun ve resmî cümleleri sadeleştirdim. Kurulum komutlarını, bağlantıları, kaynak bilgilerini ve tamamlamadığım işleri korudum. Commit başlıklarını da “ekle” ve “yenile” yerine “ekledim” ve “yeniledim” gibi yazdım.

## 14 Aralık 2026 - FTR klinik ekibi

FTR kliniğinin sahibine Profil ekranından ek fizyoterapist davet etme ve etkinleşen ekip üyelerini listeleme imkânı ekledim. Uzman kendi hasta katılım kodunu oluşturuyor. Hasta kodu girdiğinde istek doğrudan o uzmana gidiyor. Klinik sahibi de dahil olmak üzere ekipteki diğer uzmanlar hastanın takip kaydına otomatik erişemiyor. Klinik hareket kütüphanesini ekip için ortak tuttum. Mevcut tek uzmanlı kurulumlar ve önceki takipler aynı şekilde çalışıyor.

Tek uzmanlı ve ekipli kliniklerin kullanacağı ortak ilk sürümün kabul koşullarını geliştirme planına ekledim. Mevcut hesabın bir ekibe katılması, ekipten ayrılma, hasta devri, takip kapatma, fiziksel cihaz denemeleri ve üretim kurulumu açık.

Doğrulama: 23 API testi geçti. Yeni test, yenilenen davet ve hasta kodlarının eskilerini geçersiz bıraktığını, davetin farklı e-postayla kullanılamadığını ve klinik sahibinin diğer uzmanın hasta dosyasına ve ekine erişemediğini doğruladı.

Dart biçim ve analiz kontrolleri temiz. 14 Flutter testi geçti. Görsel çıktı için ayrı kurulum isteyen ekran yakalama testi bu çalıştırmada atlandı. Windows release derlendi.

## 14 Aralık 2026 - FTR teslim planı ve egzersiz şablonları

İlk FTR sürümü için ortak kapsamı, günlük klinik işlerini, ekip ve takip akışlarını, üretim hazırlığını ve klinik kabulünü sıraya koydum. Her aşamaya ölçülebilir bir kabul koşulu ekledim.

Uzmanların klinik kütüphanesindeki egzersizleri uygulama günleri, set, tekrar ve süreyle şablon olarak kaydetmesini sağladım. Şablon adı ayrıca giriliyor. Hasta notları, atama tarihleri, serbest atama açıklamaları ve mevcut görev kimlikleri kaydedilmiyor. Şablon yeni atama taslağını dolduruyor. Klinik dışından erişim yok. Şablonu yazan uzman veya klinik sahibi silebiliyor. Daha önce atanmış program ve sürümleri korunuyor.

Doğrulama: 24 API ve 15 Flutter testi geçti. Klinik dışı şablon ve hareket erişimi, atamaya özel alanların reddi, tekrar gönderimde tek şablon kaydı ve şablon silindikten sonra atama geçmişi kontrol edildi. Mobil boyuttaki Flutter testinde taslağın şablondan doldurulması, üzerine yazma onayı ve yalnızca yeniden kullanılabilir alanların gönderilmesi denendi. Dart biçim ve analiz kontrolleri temiz. Ekran yakalama testi ayrı çalıştırma gerektirdiği için atlandı.

Windows release derlendi. Fiziksel telefon denemesi bu turda yapılmadı.

## 14 Aralık 2026 - Muayene düzeltmeleri

İlgili uzmanın tarihli muayeneyi gerekçe yazarak düzeltmesini ve önceki kaydı incelemesini sağladım. Önceki değer, tanı ve notlar ayrı geçmişte korunuyor. Düzeltmeyi yapan uzman ve işlem zamanı saklanıyor. Hastaya güncel paylaşılabilir kayıt gönderiliyor. Grafiklerde aynı muayene bir kez yer alıyor.

Doğrulama: 25 API ve 15 Flutter testi geçti. Sıfır değer, önceki özel notun saklanması, hastanın ve başka kliniğin düzeltme geçmişine erişememesi, tekrar gönderim ve eski sürümle kayıt koruması API testinde doğrulandı. Dart biçim ve analiz kontrolleri temiz. Windows release derlendi. Ayrı kurulum isteyen ekran yakalama testi atlandı.

## 14 Aralık 2026 - Hasta listesi

Türkçe karakterli adları, tanıları ve klinik adlarını birden fazla arama kelimesiyle bulmayı ekledim. Uzman muayenesi olmayan, güncel egzersiz programı bulunmayan veya okunmamış mesajı olan hastaları filtreleyebiliyor. Liste son muayene, hasta adı veya son katılım isteğine göre sıralanabiliyor. Güncel egzersiz sayısına süresi dolmuş, ileri tarihli, kapatılmış ve beslenme programları girmez.

Doğrulama: 26 API ve 18 Flutter testi geçti. İstanbul tarihindeki başlangıç ve bitiş günleri, program türü, Türkçe karakterler ve filtre ile sıralama davranışı kontrol edildi. Dart biçim ve analiz kontrolleri temiz. Windows release derlendi. Ayrı kurulum isteyen ekran yakalama testi atlandı.

## 14 Aralık 2026 - Takip kapatma ve yeniden açma

İlgili uzmana gerekçe yazarak takibi kapatma ve yeniden açma imkânı verdim. Kapalı kayıt ayrı filtrede açılıyor. Hastayla uzman geçmişi okuyabiliyor, yeni kayıt ekleyemiyor. Uzman durum değişikliklerini ve nedenlerini görebiliyor. Hasta klinik kodunu tekrar girerse açık bir takip oluşmuyor. Program tarihleri ve geçmiş kayıtlar korunuyor.

Doğrulama: 27 API ve 19 Flutter testi geçti. Kapatma ve yeniden açma yetkisi, eski isteklerin reddi, geçmiş dosyalara erişim ve kapalıyken yazma yasağı API'de doğrulandı. Flutter testinde hasta geçmişi okuyabildi ve yazma düğmeleri gösterilmedi. Dart biçim ve analiz kontrolleri temiz. Windows release derlendi. Fiziksel cihaz denemesi bu turda yapılmadı.

## 14 Aralık 2026 - Mevcut uzman hesabıyla kliniğe katılım

Uzman mevcut hesabında Profil alanından kendisine gönderilmiş klinik davetini kabul edebiliyor. Aynı hesap kişiye yetki verilen klinikleri birlikte görüyor. İkinci üyelik eski klinik yetkisini veya hastalarını değiştirmiyor. Yeni uzman için mevcut aktivasyon akışı da kullanılabiliyor. Hasta hesabı ekip davetiyle yetki kazanamıyor.

Doğrulama: 28 API ve 20 Flutter testi geçti. Yanlış hesapla davet kullanma, aynı isteği ikinci kez gönderme, diğer uzmanın hastasına erişim ve mevcut hastaların korunması denendi. Flutter testinde davet kabulünden sonra mevcut hesap ve klinik listesi doğrulandı. Dart biçim ve analiz kontrolleri temiz. Windows release derlendi. Ayrı kurulum isteyen ekran yakalama testi atlandı.

## 14 Aralık 2026 - Bekleyen uzman davetleri

Klinik sahibine henüz kullanılmamış davetleri gösterdim ve iptal etmeyi ekledim. Listede davet kodu yeniden gösterilmiyor. Kullanılmış ya da yenilenmiş bir davet eski ekrandan iptal edilemiyor. Hasta devrinde yetki ve onay koşullarını geliştirme planına yazdım.

Doğrulama: 29 API ve 21 Flutter testi geçti. Başka kliniğin listeleme ve iptal erişimi, yenilenmiş davetin eski ekrandan korunması, iptal edilen kodun kullanılamaması ve ekran listesinin yenilenmesi doğrulandı. Dart biçim ve analiz kontrolleri temiz. Windows release derlendi. Ayrı kurulum isteyen ekran yakalama testi atlandı.

## 14 Aralık 2026 - Hasta devri

Atanmış fizyoterapistin açık takibi aynı klinikteki başka bir uzmana devretmeyi istemesini sağladım. Hasta ve yeni uzman sırayla onaylıyor. Yeni uzman, iki onay tamamlanana kadar hasta dosyasını açamıyor. Devirde takip kimliği, program geçmişi ve mesajların göndereni korunuyor. Önceki uzmanın dosya erişimi sona eriyor. Muayene özel notları, düzeltme geçmişi ve eski kapatma gerekçeleri yeni uzmana açılmıyor. Flutter yetkisi biten takibe ait açık kayıt penceresini kapatıyor.

Doğrulama: 31 API ve 23 Flutter testi geçti. İki onay, klinik ayrımı, ret ve iptal, tekrarlı gönderim, takibin kapanması, hedefin ekipten ayrılması, mesaj yazarı ve özel not sınırı sınandı. Dart biçim ve analiz kontrolleri temiz. Windows release derlendi. Ayrı kurulum isteyen ekran yakalama testi atlandı. Fiziksel cihaz testi açık.

## 14 Aralık 2026 - Ekipten ayrılma

Uzmanın klinikten ayrılmasını ve klinik sahibinin bir ekip üyesinin üyeliğini kaldırmasını ekledim. Hasta takibi veya bekleyen isteği bulunan üyede işlemi engelledim. Ayrılış tamamlandığında klinik erişimi ve katılım kodu kapanıyor, üyeye yönelen bekleyen devirler iptal ediliyor. Diğer klinik üyelikleri korunuyor. Reddedilmiş başvuru sahibi yeni yetkili uzmanın koduyla aynı klinikte yeniden başvurabiliyor.

Doğrulama: 34 API ve 24 Flutter testi geçti. Gerekçeli ayrılış, açık ve kapalı kayıtlar ile bekleyen istekler için engel, önceki kodun iptali, klinik ayrımı, bekleyen devrin iptali ve reddedilmiş başvurunun yeniden açılması sınandı. Dart biçim ve analiz kontrolleri temiz. Windows release derlendi. Fiziksel cihaz testi açık.

## 14 Aralık 2026 - Kapalı takip devri

Kapalı takibin, hasta ve yeni uzman onayından sonra salt okunur kalarak devredilmesini ekledim. Takip durumu değişirse bekleyen onaylar geçersiz olur. Devir tamamlanınca eski uzmanın erişimi kapanır. Başka takip veya bekleyen istek kendisine bağlı değilse uzman klinikten ayrılabilir.

Doğrulama: 35 API ve 24 Flutter testi geçti. Önceki uzmanın erişimi, eski mesajın göndereni ve kapalı takipte yazma engeli denendi. Dart analizi temiz. Windows release derlendi. Ayrı kurulum isteyen ekran yakalama testi atlandı. Fiziksel cihaz testi açık.

## 15 Aralık 2026 - PostgreSQL şema geçişi

İlk 31 tablonun Alembic şemasını ve `python -m eftr.cli migrate` komutunu ekledim. PostgreSQL servisi açılışta şema sürümünü denetliyor. Eşzamanlı iki geçiş komutu aynı veritabanında sırayla ilerliyor. Yerel SQLite örnekleri kendi dosyalarında çalışıyor.

Yerel ve geçici PostgreSQL 17.11 ile birlikte 38 API testi geçti. Boş ve yanlış sürümlü PostgreSQL'de açılışın durması, model ve veritabanı şemalarının eşleşmesi, eşzamanlı geçiş ve tekrar geçişten sonra kurmaca hesabın korunması sınandı. Mevcut kayıtların korunduğu SQLite testi de geçti. GitHub Actions'a ayrı PostgreSQL 17 test servisi ekledim. Üretim kurulumu ve yedekten dönüş açık.

## 15 Aralık 2026 - PostgreSQL yedekleme ve geri yükleme

Yedekleme komutuna veritabanı ve kayıtlara bağlı dosyaları birlikte aldım. Geri yükleme sağlama toplamlarını kontrol ediyor ve yalnızca yeni servis klasörüyle boş PostgreSQL hedefinde çalışıyor. Oturumları ve giriş denemesi sayaçlarını yedek dışında bıraktım. Üretim yedeklerinin şifreli ortamı ve saklama düzeni ayrıca belirlenecek.

Doğrulama: Geçici PostgreSQL 17.11 ile 39 API testi geçti. Kurmaca takip mesajı ve PDF yeni veritabanına döndü. Hasta yeniden giriş yapınca PDF'yi açabildi. Eski oturum ve başka hasta erişimi reddedildi. Bozuk dosya, dolu hedef ve mevcut yedek klasörüne yazma engelleri sınandı.

GitHub'daki önceki API işi geçti. Windows çalıştırıcısında Flutter arşivi açılamadığı için Windows işi durdu. Flutter kurulum adımını Windows düzeltmesi bulunan v2.24.0 sürümüne sabitledim. Android cihaz listesi boştu. Fiziksel cihaz ve üretim provası açık.

## 15 Aralık 2026 - PostgreSQL Actions kurulumu

Yedekleme denemesinde gereken PostgreSQL 17 istemcisi Ubuntu çalıştırıcısının varsayılan paket kaynağında bulunmadı. Paket kurulumunu, imza anahtarının parmak izini denetleyen resmi PostgreSQL deposuna bağladım. Yerel PostgreSQL testinde kullanılan sürüm değişmedi.

## 15 Aralık 2026 - Hesap kurtarma

Giriş ekranına parola sıfırlamayı, Profil'e e-posta doğrulamayı ekledim. SMTP ayarlı serviste 20 dakikalık tek kullanımlık kod gönderiliyor. Veritabanında kodun özeti kalıyor. Parolayı değiştiren kullanıcı normal giriş ekranına dönüyor ve önceki oturumları kapanıyor. Kayıtlı olmayan e-posta için aynı istek yanıtı dönüyor. PostgreSQL'de ikinci şema geçişi eski hesapları koruyor. Yeni SQLite deneme klasörünün oluşturulmasını da test ettim.

Doğrulama: PostgreSQL ve SQLite dahil 44 API ve 25 Flutter testi geçti. Başka hesapla kod kullanma, yanlış amaçlı kod, tekrar kullanım, parola doğrulama, eski oturum ve önceki PostgreSQL sürümünden yükseltme sınandı. Dart biçim ve analiz kontrolleri temiz. Windows release derlendi. Ekran yakalama testi ayrı kurulum gerektirdiği için atlandı. Önceki GitHub Actions API ve Windows işleri geçti. Gerçek SMTP teslimi ve fiziksel mobil cihaz testi açık.

## 15 Aralık 2026 - Hasta klinik kartı ve Windows senaryoları

Hasta ana sayfasında klinik kartının başlığından takip özetini açmayı ekledim. Karttaki program ve mesaj düğmeleri kendi sekmelerine doğrudan gidiyor. Windows testinde takip içindeki Mesajlar sekmesini yan menüdeki aynı adlı öğeden ayırdım.

Doğrulama: Dart biçim ve analiz kontrolleri temiz. 25 Flutter testi geçti, ayrı ekran yakalama testi atlandı. Kurmaca verilerle gerçek Windows uygulamasında dört hesaplı klinik ayrımı, uzman ve hasta takip akışı, mesaj, egzersiz geri bildirimi ve MP4 oynatma denemeleri tamamlandı. Windows release yeniden derlendi. Fiziksel Android ve iOS testi açık.

## 15 Aralık 2026 - Açık oturumlar

Profil'e açık oturum listesini ekledim. Uygulama cihaz platformunu, açılış ve bitiş zamanını ve kullanılan oturumu gösteriyor. Kullanıcı diğer oturumları tek tek veya toplu kapatabiliyor. Önceki sürümde açılmış oturumlar cihaz bilgisi olmadan listeleniyor. Önceden yedek dışı kalan oturumlarla birlikte yeni cihaz kayıtlarını da yedek dışında bıraktım.

Doğrulama: Geçici PostgreSQL ve SQLite dahil 46 API ve 26 Flutter testi geçti. Başka hesabın oturumunu kapatma, iptal edilen oturumla erişim, kullanılan oturumun korunması, önceki oturum kayıtları ve veritabanı geçişi sınandı. Dart biçimi ve analizi temiz. İlk Windows derlemesi Flutter telemetri dosyasına yazamadı. Yazılabilir bir SDK kopyasıyla telemetriyi kapatıp Windows release derlemesini tamamladım. Kalıcı güvenli giriş, üretim SMTP teslimi ve fiziksel mobil cihaz testi açık.

## 15 Aralık 2026 - Cihazda oturum

HTTPS sunucusuna bağlanan Windows, Android ve iOS istemcilerine isteğe bağlı oturum saklamayı ekledim. İşletim sisteminin güvenli deposunda, sunucuya özgü bir anahtarla yalnızca oturum anahtarı saklanıyor. Uygulama açıldığında sunucuya doğrulatılıyor. Geçersiz anahtar siliniyor. Sunucudaki 12 saatlik süre korunuyor. Android’de uygulama yedeğini kapattım, iOS’ta Keychain yapılandırmasını ekledim.

Doğrulama: 28 Flutter testi geçti, ayrı ekran yakalama testi atlandı. Dart biçimi ve analizi temiz. Windows release derlendi. Gerçek Windows uygulamasındaki test, kurmaca anahtarı güvenli depoda yazdı, aynı sunucu için okudu, başka sunucudan erişemedi ve sildi. iOS yapılandırma dosyası denetlendi. Fiziksel Android ve iOS testi açık.

## 15 Aralık 2026 - FTR takip arşivi ve pilot senaryoları

Açık ve kapalı FTR takiplerinde hasta ile atanmış fizyoterapiste paylaşılabilir kayıtları ZIP olarak kaydetme seçeneği verdim. Ekler isteğe bağlı. Özel muayene notları, düzeltme geçmişi ve kapatma gerekçeleri arşive girmez. Başka uzman arşivi alamaz. Arşiv isteğinin kullanıcı ve takip kimliğini denetime ekledim.

Doğrulama: Geçici PostgreSQL ve SQLite dahil 49 API testi geçti. Aynı sürümde tek uzmanlı ve ekipli örnek klinikler için hasta kabulü, şablondan program atama, sıfır ağrı geri bildirimi, kapanış ve arşiv akışı sınandı. Ekipli senaryoda devrin iki onayı, öncesinde yeni uzmanın ve sonrasında eski uzmanın erişiminin engellenmesi de denendi. 29 Flutter testi geçti, ayrı ekran yakalama testi atlandı. Dart biçimi ve analizi temiz. Windows release ve Android debug APK derlendi. Önceki güvenli giriş sürümünün GitHub API ve Windows işleri geçti. Gerçek HTTPS/SMTP ortamı, üretim yedeği provası, fiziksel telefon deneyleri ve klinik kabulü açık.

## 15 Aralık 2026 - Üretim başlangıç kontrolleri

Üretim modunda PostgreSQL bağlantısı, ayrı veri klasörü, SMTP göndereni ve HTTPS adresi istedim. Uygulama yalnızca yapılandırılan HTTPS sunucu adına yanıt veriyor. Üretim modunda örnek kurulum ve API belgeleri kapalı.

Doğrulama: SQLite ve geçici PostgreSQL dahil 51 API testi geçti. Yanlış sunucu adı, düz HTTP ve güvenilmeyen vekil başlıkları reddedildi. Geçici sertifikaya güvenen istemciyle yerel HTTPS sağlık yanıtını açtım. Son Windows uygulamasında dört kurmaca hesap, hasta–uzman takibi ve özel MP4 oynatımı yeniden geçti. Canlı sunucu, gerçek SMTP teslimi, fiziksel Android/iOS ve klinik kabulü doğrulanmayı bekliyor.

## 15 Aralık 2026 - Canlı mesajlar

Uygulama açıkken yeni mesaj geldiğinde konuşmayı ve okunmamış sayısını kendiliğinden yeniledim. Bağlantı geri geldiğinde istemci son işaretten devam ediyor. Bekleyen istek mesaj içeriği taşımıyor. Her denetimde oturum ve takip erişimini yeniden doğruladım. Çıkışta bekleyen istemci isteği kapatılıyor.

Doğrulama: SQLite ve PostgreSQL ile 53 API testi geçti. İki ayrı oturumda yeni mesaj, tekrarlı gönderim, aynı klinikteki yetkisiz uzman, hasta devri ve oturum iptali sınandı. 30 Flutter testi geçti, ayrı ekran yakalama testi atlandı. Dart biçimi ve analizi temiz. Gerçek Windows uygulamasında ikinci oturumdan gönderilen mesaj manuel yenileme olmadan göründü. Özel MP4 denemesi geçti. Arka plan cihaz bildirimi ve gerçek mobil cihaz testi açık.

## 15 Aralık 2026 - FTR klinik paketi

Klinik paketini örnek başlatıcıdan ayırdım. Paket kök HTTPS adresine bağlanıyor, yerel örnek hesap dosyasını açmıyor ve beslenme menülerini göstermiyor. Üretim sunucusunu FTR klinikleriyle sınırladım. Önceden oluşturulmuş beslenme verilerini korudum. Üretimde eski beslenme daveti, hasta kodu ve takip kimliğiyle erişim kapanıyor.

Geçici PostgreSQL ve SQLite ile 54 API testi geçti. Üretim testi FTR katılım kodu, fizyoterapist onayı ve hastanın canlı mesaj işaretini birlikte doğruladı. Flutter'da 32 test geçti, ayrı ekran yakalama testi atlandı. Dart analizi temiz. Gerçek HTTPS ve SMTP ortamı, fiziksel Android/iOS doğrulaması ve uygulama kapalıyken cihaz bildirimi açık.

## 18 Aralık 2026 - Android klinik paketinin imzası

Android release derlemesini dağıtım anahtarını kullanacak şekilde düzenledim. İmza ayarları eksikken ve düz HTTP adresi verildiğinde release kontrolünün durduğunu sınadım. Debug APK imza ayarları olmadan derlendi.

İlk release denemesinde debug derlemesinden kalan test eklentisi kaydı Java derlemesini engelledi. README'deki normal Flutter derleme komutuyla kayıt yenilendi. Geçici bir anahtar ve test HTTPS adresiyle ürettiğim x86_64 APK'nın imzasını Android SDK ile doğruladım ve sertifikasını anahtar deposundaki sertifikayla karşılaştırdım. Paketi Android 36 Pixel 7 emülatörüne kurdum ve E-FTR'nin ön planda açıldığını doğruladım. Geçici anahtarı sildim. Gerçek dağıtım anahtarıyla imzalama, canlı servis ve fiziksel cihazda hasta–uzman mesaj teslimi açık.

## 18 Aralık 2026 - Ortak sunucu dağıtımı

PostgreSQL 17, E-FTR ve Caddy için ortak Docker Compose kurulumunu ekledim. PostgreSQL uygulama rolünü yönetici hesabından ayırdım. Yalnız HTTPS girişini dışarıya açan yapılandırmada uygulama ve veritabanı dosyaları kalıcı birimlerde tutuluyor. Klinik davet dosyasının erişim izinlerini Unix ortamında yalnız dosya sahibiyle sınırlandırdım.

Kurmaca PostgreSQL sunucusuna gerçek yerel HTTPS üzerinden hasta kaydı açılışı, kodla katılım, onay ve iki yönlü mesaj teslimi geçti. 54 API testinin tamamı tekrar geçti. Compose 5.8.1 ve Caddy 2.11.9 araçlarıyla yapılandırma doğrulandı. GitHub'a Docker imajı, Caddy üzerinden HTTPS kabulü ve yedekten dönüşü çalıştıracak iş ekledim. Bu bilgisayarda Docker motoru olmadığı için konteynerlerin ilk tam çalıştırmasını Actions'ta doğrulamak gerekiyor.

İlk Actions kurulumunda API'ye otomatik olarak verilen IP, Caddy'nin sabit adresiyle çakıştı. Sabit adresi otomatik IP dağıtım aralığının dışında bıraktım. API ve Windows işleri geçmişti, dağıtım işinin yeni sürümü tekrar çalışacak.

IP düzeltmesinin ardından `d94e798` sürümünde GitHub'ın dağıtım, API ve Windows işleri geçti. Kurmaca Docker ortamında Caddy HTTPS bağlantısı, PostgreSQL uygulama rolü, hasta katılımı, iki yönlü mesaj teslimi ve yedekten dönüş doğrulandı.

## 18 Aralık 2026 - Canlı katılım ve telefon bildirimi servisi

Katılım isteği ve uzman onayı da canlı değişiklik işaretini güncelliyor. Firebase Installation ID kaydını geçerli telefon oturumuna bağladım. Mesaj veritabanına kaydedilirken yalnız yetkili alıcının kayıtlı cihazı için bildirim kuyruğu oluşturuluyor. İşçi teslim öncesinde erişimi kontrol ediyor, geçici hataları yeniden deniyor ve çıkış, süre sonu veya geçersiz cihaz kayıtlarını temizliyor. Sağlık bilgileri ve mesaj metni bildirim sağlayıcısına taşınmıyor. Cihaz kayıtları ve kuyruğu yedek dışında bıraktım.

PostgreSQL şema sürümü 0004. Kurmaca sağlayıcıyla alıcı ayrımı, tekrar eden işlem, cihaz değişikliği, çıkış, kapalı takip, süre sonu, yeniden deneme ve yedek geri dönüşü sınandı. Sunucuya `/ready` denetimini ve PostgreSQL bağlantı yenilemesini ekledim. 63 API testi SQLite ve PostgreSQL ile geçti. Firebase proje erişimi HTTP 401 döndüğü için gerçek sağlayıcı teslimi doğrulanmayı bekliyor.

## 18 Aralık 2026 - İki cihazda canlı mesajlaşma ve bildirim istemcisi

Windows fizyoterapist uygulaması ve Android Pixel 7 emülatöründe hasta uygulamasını bağımsız süreçlerde çalıştırdım. Aynı geçici PostgreSQL ve doğrulanmış HTTPS adresindeki klinik için hasta hesabı oluşturuldu, kodla katılım istendi ve uzman onayladı. Uzmanın ilk mesajını hasta, hastanın mesajını uzman ve uzmanın yanıtını hasta elle yenilemeden gördü. İki native arayüz testi de geçti. Mesaj oluştururken yeni yazılan taslağın silinmesini, tekrar eden aynı metnin engellenmesini ve katılım penceresinin erken kapanış sorununu düzelttim. Ağ bağlantısı kesilirse güvenli istekleri tekrar deneyen istemciyi sınadım.

Android ve iOS için Firebase Installation ID kayıtlarını ve hasta profilinde bildirim izni seçimini ekledim. Oturum yenilendiğinde ya da kullanıcı değiştiğinde cihaz kaydını denetliyorum. Mesaj daha önce okunmuşsa bildirim işçisi teslimi atlıyor. iOS alt sürümü 15 olarak güncellendi. 63 API testi ve 36 Flutter testi geçti, bir ayrı ekran yakalama testi atlandı. Dart biçimi ve analizi temiz. ARM64 ve x86_64 Android release paketlerini geçici anahtar ve kurmaca Firebase yapılandırmasıyla oluşturdum. Android SDK ile iki paketin imzası ve bildirim manifest ayarları doğrulandı. Eksik ve eşleşmeyen Firebase ayarları derleme kontrolünde reddedildi. Geçici imza anahtarını kaldırdım.

Önceki `ba10e77` sürümünün GitHub API, Windows ve HTTPS dağıtım işleri başarıyla tamamlandı. Android derleme kontrolü de yeni iş akışına eklendi. Gerçek Firebase projesine erişim HTTP 401 hatası veriyor. Fiziksel Android/iOS cihazlarda kilit ekranı teslimi, gerçek dağıtım imzaları, canlı HTTPS/SMTP ve ilk klinik kabulü halen açık.

## 19 Aralık 2026 - Gerçek Firebase ve ücretsiz bilgisayar test sunucusu

Kullanıcının mevcut Firebase projesine tekrar erişim sağladım. Android ve iOS uygulama kayıtlarını ekledim. Faturalandırmanın kapalı olduğunu doğruladım. Bildirim işçisine özel FCM yetkili servis hesabının anahtarını Git dışında korunan yerel klasöre kaydettim. Gerçek Firebase projesiyle Android emülatöründe arka plan bildirimi ve uygulamaya dönünce mesajın okunması yalıtılmış HTTPS ortamında geçti.

Bilgisayardaki kurmaca test kliniğini ayrı PostgreSQL veritabanı ve uygulama rolü, API ve bildirim işçisiyle açtım. Cloudflare geçici adreslerinde DNS çözümleme sorunu yaşandı. Alternatif SSH tüneli geçici HTTPS erişimi sağladı. Kullanıcı kart bilgisi vermeden kendi bilgisayarını test sunucusu olarak kullanmayı seçti. Mevcut ücretsiz ngrok hesabına ait sabit geliştirme adresini kullandım. HTTPS hazır kontrolü başarılı. Kimlik bilgileri ve kayıtlar Git dışında saklanıyor. Gerçek e-posta ile hesap açma isteği engellendi, kurmaca hesap e-postaları yerel test kutusuna yazıldı. Düz HTTP isteği HTTPS'e yönlendirildi.

Sabit internet HTTPS adresinde yeni kurmaca klinik, hasta kaydı, kodla katılım, uzman onayı, iki yönlü canlı mesaj teslimi, e-posta doğrulama, parola sıfırlama ve önceki oturumun kapanması doğrulandı. Gerçek Firebase Android arka plan bildirimi bu internet adresinden ikinci kez geçti. Android sisteminde bildirimi gözlemledim ve uygulamaya dönünce mesaj bulundu. Windows release ile ARM64 ve x86_64 imzalı Android test paketlerini sabit adrese bağladım, iki APK'nın imzasını doğruladım. Windows test uygulaması için yeniden başlatma ve açma komutunu ekledim.

Yerel API regresyonunda 51 test geçti, PostgreSQL ortamı gerektiren 12 test atlandı. Flutter'da 36 test geçti ve ayrı ekran yakalama testi atlandı. Dart analizi, biçim denetimi ve PowerShell betiklerinin sözdizimi temiz. Fiziksel telefon şu aşamada bağlanmadı. iOS fiziksel test ve APNs, gerçek SMTP teslimi, ilk gerçek klinik güvenlik ve üretim kabulü açık. Ücretsiz bilgisayar servisinin sınırları nedeniyle kurmaca testle devam ediyorum.

## 19 Aralık 2026 - Klinik ekranları ve dosya bildirimleri

Masaüstünde yatay menü ve klinik çalışma alanı oluşturdum. Hasta takibi, egzersiz atama, muayene, mesajlar, dosyalar ve katılım isteklerinin her biri kendi verisini, aramasını veya işlem listesini gösteriyor. Yeni kliniklerde bölüme özgü boş durumlar var. Klinik panelinde onay bekleyen katılımlar, egzersiz ve muayene eksikleri ile son iletişimler görünüyor. Renk kontrastını, metin boyutunu, klavye odağını, küçük ekranlarda kaydırmayı ve aktif menü göstergesini iyileştirdim.

Hasta veya uzman dosya yüklediğinde aynı işlemde konuşma kaydı ve varsa alıcının bildirim kuyruğu oluşturuluyor. Dosyalar okunmamış ileti sayısını ve canlı güncellemeyi değiştiriyor. Mesajlarda dosya adı ve indirme işlemi, üst menüde bildirim merkezi ve uygulama içi uyarı var. Daha önce yüklenmiş dosyalar dosya ekranından erişilebilir; geçmiş yüklemeler için geriye dönük bildirim oluşturulmuyor.

52 API testi geçti, PostgreSQL bağlantısı gerektiren 13 test yerel koşuda atlandı. 37 Flutter testi geçti, ayrı görsel yakalama testi atlandı. Dart analizi temiz. Yerel test sunucusunu yeni API ile aynı adres ve veriler üzerinden açtım. Fiziksel telefon testi önceki kararla açık; Windows ve Android paketleri yenileniyor. Gerçek Firebase dosya bildirimi ve iki cihazlı dosya teslimi için kabul senaryoları eklendi.

Klinik ekranlarını kurmaca kayıtlarla 1440×900 boyutunda görsel olarak inceledim. Boş klinik ekranlarının bölüm bazında ayrıldığını, 1,6 ölçekli metinde 920 ve 360 piksel genişlikte taşma olmadığını sınadım. Windows release ve iki imzalı Android paketi güncellendi. İnternet üzerinden mevcut ücretsiz test HTTPS adresinde hastanın kodla katılması, uzman onayı, karşılıklı mesajlar, hasta PDF'sinin uzman konuşmasına düşmesi, okunmamış sayacının artması ve dosyanın indirilmesi başarılı. Android emülatöründe gerçek Firebase dosya bildirimi sistem bildirim alanında geldi ve uygulamaya dönüldüğünde dosya konuşmada bulundu. `c61f8cf` sürümünün GitHub API/PostgreSQL, dağıtım, Windows ve Android işleri geçti. Windows uzman uygulamasında katılım isteğini onayladım, kurmaca hasta API oturumundan gelen PDF ve mesajı konuşmada doğruladım, uzman uygulamasından yanıt gönderdim; Windows arayüz kabul testi geçti. İki yerel uygulamanın eşzamanlı koşusunda ilk Windows derlemesi Firebase SDK indirmesinde bekledi, önbellekle tekrarda Android Flutter debug test oturumu başlamadı. Yerel çift cihaz testi bu nedenle tamamlanmadı; Windows gerçek HTTPS istemcisi, Android gerçek Firebase arka plan teslimi ve hasta–uzman HTTPS kabulü bağımsız olarak geçti.

## 19 Aralık 2026 - Hasta merkezli masaüstü arayüzü

Klinik yazılımlarının günlük kullanımına odaklanarak referansları inceledim. Karri Saarinen, Yann-Edern Gillet ve Linear ekibinin [arayüz yenileme yazısını](https://linear.app/now/how-we-redesigned-the-linear-ui), [görsel hiyerarşi güncellemesini](https://linear.app/now/behind-the-latest-design-refresh), [Apple bölmeli görünüm rehberini](https://developer.apple.com/design/human-interface-guidelines/split-views), [Nielsen Norman Group karmaşık uygulama ilkelerini](https://www.nngroup.com/articles/complex-application-design/) ve Ashley Tudor'un [klinik kayıt iş akışı vaka çalışmasını](https://uxdesign.cc/how-user-research-helps-improve-the-electronic-health-record-90ca793c037e) kullandım. Bu araştırmayı E-FTR'nin mevcut işlevlerine uyarladım; gerçek klinik çalışanlarından yeni bir kullanılabilirlik oturumu alınmadı.

Klinik panelindeki büyük sayısal kartlar yerine önceliklendirilmiş çalışma listesi, anlamlı durum filtreleri, arama ve seçili hasta özeti ekledim. Güncel egzersiz, muayene, mesaj ve dosya bilgileri aynı hasta bağlamından açılabiliyor. Geniş uzman ekranında egzersiz, ölçüm, mesaj ve dosya listeleri seçili hastanın ayrıntılarıyla yan yana duruyor. Mesaj yazma alanı pencerenin altında sabit kalıyor; uzun konuşmalarda dosya ve ileti geçmişi bağımsız olarak kaydırılabiliyor. Katılım istekleri ve hasta listesi daha yalın satırlara taşındı. Boş ve dar ekran durumları, büyük metin ve mevcut erişim kontrolleri korundu.

1440×900 kurmaca verili ekran görüntülerinde çalışma listesi, program ayrıntısı ve mesaj geçmişini inceledim. 37 Flutter testi geçti, ayrı ekran yakalama testi varsayılan koşuda atlandı; Dart analizi temiz. Yeni bölmeli arayüzde hasta seçimi, egzersiz hazırlama ve muayene girişleri, PDF mesajının görüntülenmesi, bildirimin okunması ve okunmamış sayısının sıfırlanması ayrıca geçti. Windows release ve iki imzalı Android test paketi yenilendi. Windows paketini ayrı sürüm dizinine yayınlayıp başlatıcının güncel paketi seçmesini sağladım; açık uygulamanın oturumu kesilmedi. Mevcut ücretsiz HTTPS test sunucusunun hazır kontrolü geçti. Fiziksel cihazlarda ve gerçek klinik kullanıcılarıyla arayüz kabulü açık.

## 19 Aralık 2026 - Günlük mobil kullanım ve bağlantı güvenilirliği

Hasta ana ekranında onay bekleyen ve reddedilen katılım isteklerini görünür hale getirdim. Onaydan sonra takip ve program açılıyor, hasta uygulamasına anlık onay uyarısı geliyor. Hastanın egzersiz, gelişim, mesaj ve dosyalarına doğrudan erişimini ekledim. Uzman paneline hasta katılım kodu ve bekleyen istekler için kısa yol koydum. Telefon menüsünde hasta için egzersiz, uzman için hasta listesi öncelikli. Bildirim izni yeni mesaj ve dosyalar için ana ekrandan açılabiliyor, profil ayarından yeniden denenebiliyor.

Mesaj geçmişini uzun konuşmalarda bağımsız kaydırılır listeye dönüştürdüm. Klavye açıldığında yazma ve gönderme alanı sabit kalıyor. Aktif hasta sekmesi ile telefon gezinme seçimini eşleştirdim. Hızlı hasta değiştirirken veya geri dönerken yükleme göstergesinin takılması düzeldi. Oturum kapanınca önceki bekleyen yenileme yeni hesabı engellemiyor veya onun kayıtlarını değiştirmiyor. Bağlantı başarısız olduğunda son eşitleme zamanı görünür ve eldeki kayıtlar korunur. Sunucu yanlış bir bağlantı sayfası döndürürse dosya veya arşiv olarak kaydedilmesi önleniyor; dosya seçiminden sonra hesap değişmişse yeni hesaba yükleme yapılmıyor.

Canlı güncelleme işareti program ataması ve revizyonu, hasta geri bildirimi, muayene ve düzeltmeler ile yalnız ilgili hesabın okundu bilgisini de içeriyor. Ayrı PostgreSQL ve SQLite ortamlarında 66 API testi geçti. Yedekleme testi yerelde mevcut PostgreSQL araç paketinde pg_dump ve pg_restore olmadığı için çalıştırılamadı. 42 Flutter testi geçti, bir ekran yakalama testi atlandı; Dart analizi ve biçim kontrolü temiz. Aynı ücretsiz internet HTTPS adresinde kurmaca klinik açılışı, hasta katılımı, uzman onayı, iki yönlü mesaj, PDF teslimi, program ataması, sıfır ağrılı geri bildirim ve uzman özel notunun hastaya açılmaması doğrulandı. Pilot API güncellendi, kurmaca kayıtlar korundu. İmzalı ARM64 ve x86_64 Android paketleri üretildi. Windows güncel sürüm işaretçisinin ikinci yayınlamadaki dosya değiştirme hatasını düzelttim ve yeni Windows release paketini başarıyla yayınladım. Fiziksel telefon ve ilk gerçek klinik kabulü açık.

Son telefon görünümünü 390×844 boyutunda kurmaca hasta ve uzman kayıtlarıyla ayrıca inceledim. Konuşmada seçili sekmenin kısmen gizlenmesi sorununu giderdim; otomatik test seçili sekmenin ekranda kaldığını ve klavye açıldığında mesaj alanının görünür olduğunu doğruluyor. Android emülatöründe mevcut gerçek Firebase projesi ve HTTPS test sunucusuyla arka plan PDF bildirimi yeniden geçti. GitHub PostgreSQL API işi başarılı oldu. Dağıtım işi de HTTPS kabulü, yedekleme ve geri yükleme aşamalarından geçti; önceki iki mesaj sayısına bağlı son kontrol yeni dosya iletisini hesaba katmadığı için başarısızdı. Kontrolü üç ileti, bir dosya ile program, geri bildirim ve muayene kaydının geri yüklenmesini doğrulayacak şekilde güncelledim. CI test parolalarını günlüklerde maskeledim.
