# Veri ilişkileri ve erişim taslağı

28 Kasım 2026. Geliştirici Emre Küçükgöçer. Bu belge yeni ürün kapsamı için analiz önerisidir. Veritabanı ürünü ve uygulama mimarisi henüz kesinleştirilmedi.

## Temel kayıtlar

| Kayıt | Amaç ve ilişkiler |
| --- | --- |
| Kullanıcı hesabı | Güvenilir kimlik sağlayıcısındaki kullanıcı kimliği, ad ve profil görseli. Klinik yetkisi ayrıca üyelikten alınır. |
| Klinik | Ticari kurulum, klinik adı, logo ve iletişim bilgileri. |
| Uzman üyeliği | Kullanıcıyı yetkili olduğu kliniğe bağlar. Davet, etkinleştirme ve sonlandırılma durumları tutulur. |
| Hasta takip ilişkisi | Klinik, uzman ve hasta kimliklerini bağlar. Aynı hasta için farklı uzman ilişkileri ayrı kayıtlardır. |
| Katılım isteği | Hasta ve davet kodu üzerinden oluşturulur. Bekliyor, onaylandı, reddedildi ve geri çekildi durumları önerilir. Onaylanan istek etkin takip ilişkisine bağlanır. |
| Egzersiz içeriği | Kaynak, açıklama, görsel/video ve içerik sahibi. Hazır içerik ve uzmanın kendi içeriği aynı atama sürecinde kullanılabilir. |
| Program ataması | Takip ilişkisine aittir. Hasta özelindeki set, tekrar, süre, günler ve açıklamaları içerir. Atama sürümlerinin saklanması önerilir. |
| Uygulama bildirimi | Atama sürümü, planlanan uygulama, egzersiz ve hasta kimliğine bağlanır. Uygulama durumu, isteğe bağlı açıklama ve ağrı bilgisi taşır. |
| Muayene/değerlendirme | Takip ilişkisine aittir. Gerçekleşme zamanı, kaydeden uzman, not ve ölçümleri bir araya getirir. |
| Ölçüm tanımı | Ölçüm adı, değer türü, birim, bölge/yön, ölçek ve yöntem tanımını taşır. Tanımın sürümü eski kayıtların anlamını korur. |
| Ölçüm kaydı | Değerlendirme, tanım sürümü, değer veya ölçülmedi bilgisi, ölçüm yöntemi/cihazı, bilginin kaynağı ve kaydeden kişiyi içerir. |
| Görüşme, mesaj ve dosya | Takip ilişkisine bağlıdır. Dosya erişimi de aynı yetki kontrolünden geçer. |

Hastanın iki uzmanla takip ilişkisinin bulunması, uzmanların birbirlerinin kayıtlarına erişmesi anlamına gelmez. Klinik üyeliği tek başına bütün hastaların sağlık bilgilerine erişim sağlamaz. Yetki ilgili takip ilişkisiyle doğrulanır.

## Üyelik akışı

1. Teknik yönetici klinik kurulumunu ve uzman davetini oluşturur.
2. Davet edilen uzman kimliğini doğrulayıp hesabını etkinleştirir.
3. Hasta geçerli davet koduyla katılım isteği gönderir. Kod kimlik doğrulama yerine geçmez.
4. Uzman bekleyen isteği inceler ve onaylar veya reddeder.
5. Onay, tekrar gönderilse de aynı isteğe ikinci bir etkin ilişki oluşturmaz.
6. Onaydan önce istek için gerekli asgari profil bilgisi gösterilir. Hangi profil alanlarının paylaşılacağı ayrıca netleştirilecektir.

## Erişim matrisi

| İşlem | Hasta | İlgili uzman | Teknik yönetici |
| --- | --- | --- | --- |
| Kendi temel profilini düzenleme | Evet | Kendi profili | Destek kapsamı ayrıca tanımlanır |
| Katılım isteği gönderme/geri çekme | Kendi isteği | Hayır | Hayır |
| Hasta katılımını onaylama | Hayır | Yetkili olduğu davet için | İşletimsel müdahale ayrıca tanımlanır |
| Program oluşturma ve atama | Hayır | Etkin takip ilişkisi için | Hayır |
| Atanmış programı okuma | Kendi etkin ilişkisi | Kendi etkin ilişkisi | Hayır |
| Hasta uygulama bildirimi girme | Kendi uygulaması | Kaynağı hasta gibi göstererek giremez | Hayır |
| Muayene ölçümü kaydetme | Bu akışta hayır | Kendi etkin ilişkisi | Hayır |
| Ölçüm geçmişini ve grafiği okuma | Kendi ilişkisine ait paylaşılabilir kayıtlar | Kendi ilişkisi | Hayır |
| Mesaj/dosya erişimi | İlgili görüşmenin katılımcısı | İlgili görüşmenin katılımcısı | Hayır |
| Klinik adı/logo yapılandırma | Hayır | Kapsamı ayrıca belirlenecek | Evet |

Tablo ürünün hedef davranışını gösterir. İlk serviste klinik sahibi uzman ve ilgili hasta için ilişki bazlı kontroller uygulanmıştır. Operatör için genel sağlık okuma uç noktası yoktur; altyapı yöneticisinin disk/veritabanı erişimi ayrı bir üretim güvenliği konusudur. Klinik ekibi için çoklu uzman yetkileri henüz uygulanmamıştır.

## Ölçüm ve geçmiş kuralları

- Sayısal sıfır ile ölçüm yapılmaması ayrı değerlerdir. Boş ölçüm sıfır olarak saklanmaz.
- Karşılaştırma tanım sürümü, birim, bölge/yön, yöntem ve kaynak bağlamına göre yapılır. Uygun olmayan kayıtlar tek seri halinde birleştirilmez.
- Aynı gün birden fazla muayene gerçek kullanımda mümkündür. Her değerlendirme benzersiz kimlik taşır. Tarih tek başına tekillik anahtarı değildir.
- Ekran taslağında basitlik için aynı gün ve yöntemle ikinci kayıt engellenmiştir. Ürün uygulamasında tekrar gönderim, istemci işlem kimliğiyle ayırt edilecektir.
- Kaydedilmiş değerin düzeltmesi geçmişi silmez. Önceki değer, düzeltme nedeni, kullanıcı ve zaman izlenir. Düzeltme akışı sonraki taslakta ele alınacaktır.
- Kaydın gerçekleşme zamanı ile sunucuya ulaşma zamanı ayrıdır. Klinik saat dilimi ve cihaz saat farklılıkları teknik sözleşmede ele alınır.
- Grafik ilk ve son karşılaştırılabilir ölçüm arasındaki sayısal değişimi gösterir. Klinik başarı veya kötüleşme sonucu kendiliğinden üretilmez.
- Ağrı kaynağı hasta beyanıdır. Kaydı uzmanın yazması halinde kaydeden kişi ile bilginin kaynağı ayrı gösterilir.

## Netleşmesi gereken noktalar

- Hasta tarafından girilen kilo/boyun uzmanla paylaşılması ve uzman ölçümlerinden ayrımı.
- Hastaya açık takip notu ile yalnızca uzmanın göreceği notların sınırı. Mevcut taslaktaki örnek notlar paylaşılabilir kabul edilmiştir.
- Takip ilişkisi sonlandırıldıktan sonra geçmişe erişim, saklama ve dışa aktarma kuralları.
- Aynı klinikte ikinci uzman bulunduğunda erişim devri veya hasta paylaşımı. Başlangıçta otomatik erişim verilmez.
- Program değişikliklerinin gelecekteki uygulama günlerine etkisi ve geçmiş sürümlerin görünümü.
- Gerçek klinik ölçüm şablonları ve içerik kütüphanesinin kaynağı. Taslak sayısal sınırlar klinik referans aralığı değildir.

İlk yerel sürümde boy genel profilde ve onaylı uzmanlara açık; muayene ölçümleri ilgili klinik ilişkisinde tutulur. Hasta tarafından tarihli kilo girişi henüz uygulanmamıştır. Hastaya açık not/tanı ve ayrı özel uzman notu uygulanmış; özel not hasta yanıtından sunucuda çıkarılmıştır. Bu geçici ürün tercihleri kullanıcı/alan uzmanıyla doğrulanmalıdır.

Programın eski sürümleri ve tamamlanma kaydının sürüm bağı saklanır. Muayene düzeltildiğinde önceki ölçümler ve notlar, düzeltmenin gerekçesi, yazan uzman ve işlem zamanı saklanır. Hastanın yanıtında yalnızca muayenenin güncel paylaşılabilir alanları bulunur. Veri saklama ve silme ile klinik içi uzman devri açık işlerdir.

## 14 Aralık 2026 - FTR klinik ekibi

Klinik sahibinin yeni uzman hesabı davet etmesi ve ekip listesini görmesi uygulanmıştır. Klinik sahibi de ekip üyesi de kendi hasta katılım kodunu oluşturabilir. Aynı hastanın aynı klinikte tek takip kaydı vardır. İstek, katılım kodunun ait olduğu uzmana gider. Mevcut bir kayıt, başka bir uzmanın koduyla otomatik olarak devredilmez.

Klinik ekip üyeliği, diğer uzmanların hasta kayıtlarına veya onay bekleyen isteklerine erişim vermez. Klinik hareket kütüphanesi ile kütüphane medyası ekipçe kullanılabilir. Hasta belgeleri, özel notlar, ölçümler ve mesajlar ilgili takibe bağlıdır. Mevcut uzman hesabı kendi e-postasına gelen daveti kabul ederek ikinci FTR kliniğine katılabilir. Üyelik başka bir klinikteki hasta ilişkisini veya rolü değiştirmez.

### Hasta devri

Atanmış fizyoterapist, açık veya kapalı takibin sorumluluğunu aynı klinikteki etkin uzmana devretmeyi isteyebilir. Hasta onayı gelmeden hedef uzman isteği görmez. Ardından hedef uzman dosyayı görmeden devri üstlenebilir. İki onayla aynı takip kaydı yeni uzmana geçer. Önceki uzman dosyayı artık açamaz. Yeni uzman paylaşılan muayeneleri, programları, mesajları ve dosyaları görebilir. Önceki uzmanın özel notları, düzeltme gerekçeleri ve önceki kapatma gerekçeleri paylaşılmaz. Önceki uzmanın muayenesi yeni uzman tarafından değiştirilemez. Eski mesajı gönderen hesap adı korunur. Kapalı takip devirden sonra da salt okunur kalır. Takibi kapatmak veya yeniden açmak bekleyen devri iptal eder.

### Uzman ayrılığı

Ekip üyesi gerekçe belirterek ayrılabilir. Klinik sahibi de başka bir ekip üyesinin üyeliğini kaldırabilir. Bekleyen hasta isteği, açık veya kapalı takip üyeye bağlıysa işlem reddedilir. Sadece reddedilmiş bir başvuru kalmışsa üye ayrılabilir; hasta klinikteki başka bir uzmanın koduyla aynı başvuru kaydını yeniden beklemeye alabilir. Ayrılışta bu kliniğin hasta katılım kodu ve üyelik erişimi kapanır, üyeye yönelen bekleyen devirler iptal edilir. Ayrılış gerekçesi ve işlemi yapan hesap kaydedilir. Diğer klinik üyelikleri korunur.

### Kapatılan takip

Kapatmayı ve yeniden açmayı yalnızca atanmış uzman gerekçesiyle yapabilir. Kapalı takibin hasta ve uzmanı, kendi yetkilerine göre mevcut programları, muayeneleri, mesajları ve atamaya bağlı medya ile dosyaları okuyabilir. Yeni kayıt ve güncellemeler sunucuda reddedilir. Genel profilin güncel boyu ve profil fotoğrafı kapalı takipten paylaşılmaz. Gerekçeler ve durum geçmişi ilgili uzmana açıktır. Katılım kodunu tekrar girmek kapalı takibi açmaz. Kapatma veri silme işlemi değildir.

### FTR takip arşivi

Hasta ve atanmış fizyoterapist, açık veya kapalı bir FTR takibinin iki tarafa da açık kayıtlarını arşivleyebilir. Aynı klinikteki diğer uzmanlara arşiv yetkisi verilmez. Özel muayene notları, düzeltme geçmişi ve durum gerekçeleri arşiv kapsamı dışında kalır. Ekler yalnızca seçilirse arşive konur. İşlem için kullanıcı ve takip kimliği denetime yazılır. Arşiv içeriği denetim kaydına girmez. Saklama ve silme kurallarının işletim karşılığı ayrıca belirlenir.
