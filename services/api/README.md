# E-FTR ortak servis

Yerel geliştirme için FastAPI, SQLAlchemy ve SQLite kullanılır. Gerçek hasta verisiyle kullanıma açılmış bir servis değildir. Python 3.13 ile doğrulanmıştır.

## Kurulum

Bu klasörde:

```powershell
python -m venv .venv
.venv/Scripts/python.exe -m pip install -r requirements-lock.txt
.venv/Scripts/python.exe -m eftr.cli seed-demo
.venv/Scripts/python.exe -m uvicorn eftr.app:create_app --factory --host 127.0.0.1 --port 8765 --no-access-log
```

Örnek kurulum yalnızca boş veritabanında çalışır. Rastgele üretilen örnek hesap parolaları ve klinik katılım kodları deponun `.local/demo-accounts.json` dosyasına kaydedilir. Bu dosya Git tarafından dışlanır. Kayıtların tamamı kurmacadır. Sunucu açılınca [API sözleşmesi](http://127.0.0.1:8765/docs) incelenebilir.

Operatörün yeni klinik ve 72 saatlik uzman aktivasyonu oluşturması:

```powershell
.venv/Scripts/python.exe -m eftr.cli create-clinic --name "Klinik adı" --specialty physiotherapy --email uzman@example.com --output ../../.local/klinik-daveti.json
```

Uzman hesabı genel hasta kaydı üzerinden oluşturulamaz. Aktivasyon daveti ve e-posta eşleşmelidir. Her kliniğin bir sahibi vardır. FTR kliniğinin sahibi aşağıdaki akışla ek uzman hesabı davet edebilir. Aynı hastanın farklı kliniklerle takipleri birbirine açılmaz.

## FTR klinik ekibi

- Klinik sahibi `GET /v1/clinics/{id}/team` ile etkinleşmiş ekip hesaplarını listeler ve `POST /v1/clinics/{id}/team/invitations` ile e-postaya bağlı davet oluşturur. Yeniden oluşturmak önceki kodu geçersiz kılar. Davet aynı e-posta ile, 72 saat içinde ve bir kez kullanılabilir. Yeni hesap, giriş ekranındaki Uzman daveti akışını kullanır. Mevcut uzman hesabı kendi oturumuyla `POST /v1/clinics/team/accept` üzerinden daveti kabul eder. Bu istek işlem kimliği gerektirir. Hesabın diğer klinik üyelikleri ve takipleri korunur. Hasta hesabının rolü davetle değiştirilemez.
- Klinik sahibi `GET /v1/clinics/{id}/team/invitations` ile bekleyen davetleri kodlar olmadan görür. `POST /v1/clinics/{id}/team/invitations/revoke` e-posta, listedeki geçerlilik zamanı ve işlem kimliğini alır. Yeni bir davet oluşturulduysa veya davet kullanıldıysa eski ekrandaki iptal işlemi reddedilir.
- FTR kliniğinin sahibi ve ekip üyesi `POST /v1/clinics/{id}/join-code` ile kendi hasta katılım kodunu oluşturur. Kodun özeti saklanır. Yeni kod önceki kodu değiştirir, mevcut istek ve kayıtları korur.
- Bir hastanın aynı klinikte tek takip kaydı vardır. Katılım isteği girilen kodun uzmanına düşer. Klinik sahibi dahil diğer uzmanlar o takibin onayına, dosyasına, mesajına ve ölçümlerine erişemez. Kliniğe ait hareket kütüphanesi ve kütüphane medyası ekip tarafından kullanılabilir. Hasta dosyasına yüklenen ekler takip ilişkisine aittir.
- İlgili uzman `POST /v1/relationships/{id}/status` ile `closed` veya `approved` durumuna geçer. Gerekçe, beklenen durum sürümü ve işlem anahtarı gerekir. Kapalı takip geçmişi okunabilir, kayıt ekleme ve güncelleme engellenir. `GET /v1/relationships/{id}/status-history` durum geçmişini yalnızca ilgili uzmana verir.
- Atanmış fizyoterapist `GET /v1/relationships/{id}/transfer-targets` ile aynı klinikteki hedefleri görür ve `POST /v1/relationships/{id}/transfers` ile tek bir açık devir isteği oluşturur. `GET /v1/care-transfers` ilgili tarafa izin verilen işlemleri gösterir. Hasta önce onaylar veya reddeder; hedef uzman daha sonra devri üstlenir ya da reddeder. İstekteki mevcut uzman tamamlanmadan iptal edebilir. Karar yolu `POST /v1/care-transfers/{id}/decision` ve yazmalarda işlem kimliği gereklidir. Kapalı takip devirden sonra salt okunur kalır. Takibi kapatmak veya yeniden açmak bekleyen devri iptal eder.
- Devir onaylandığında takip kimliği, program sürümleri ve mesajların gönderenleri korunur. Önceki uzmanın takip erişimi sona erer. Muayene özel notu ve düzeltme geçmişi yalnızca kaydı açan, halen yetkili uzmana görünür. Kapalı takip gerekçeleri başka uzmana devredilmez.
- `POST /v1/clinics/{id}/team/remove` ekip üyesinin kendisi veya klinik sahibi tarafından çağrılır. `expert_id`, gerekçe ve işlem kimliği gerekir. Klinik sahibi bu yolla ayrılamaz. Üyeye bağlı bekleyen hasta isteği, açık veya kapalı takip bulunduğunda işlem reddedilir. Ayrılış diğer klinik üyeliklerini etkilemez. Kaldırılan üyeye yönelen bekleyen devir istekleri iptal edilir. Ekip üyeliği, davet ve ayrılış kayıtları ayrı tablolardadır.

## Doğrulama

```powershell
.venv/Scripts/python.exe -m pytest -q
```

Testler geçici veritabanlarıyla çalışır. Windows'ta kısıtlı ağ ortamı Python olay döngüsünün yerel soket çiftini engellerse test süreci bekleyebilir; normal yerel terminalde çalıştırılmalıdır.

## PostgreSQL şeması

PostgreSQL denemesinde E-FTR için ayrılmış bir veritabanı kullanılır. Bağlantı adresi dağıtım ortamında `EFTR_DATABASE_URL` olarak tanımlanır. Psycopg için adresin başı `postgresql+psycopg://` olabilir. Hesap bilgileri ortam üzerinden verilir.

API'yi açmadan önce şema geçişini, hedefi kontrol ederek şema yetkisine sahip bir hesapla çalıştırın:

```powershell
.venv/Scripts/python.exe -m eftr.cli migrate
```

İlk sürüm boş PostgreSQL veritabanında tabloları oluşturur. Kurulu bir şemada aynı komut tekrar çalıştırılabilir. Eşzamanlı yürütülen şema geçişleri PostgreSQL işlem kilidiyle sıraya girer. API şemayı kendi başına değiştirmez ve beklediği sürüm uyuşmazsa açılmaz. Sürüm yükseltmeden önce yedek alınmalıdır. İlk şemadan geri dönüş yedekle yapılır.

Yerel SQLite kayıtları kendi veritabanlarında kalır. PostgreSQL komutu SQLite kayıtlarını taşımaz. Şema testini gerçek PostgreSQL'de çalıştırmak için `EFTR_TEST_POSTGRES_URL` ayrı test veritabanına ayarlanır. Test yalnızca oluşturduğu geçici şemada kurmaca kayıtlar üretir. GitHub Actions bu senaryo için PostgreSQL 17 servisi açar.

## Yedekleme ve geri yükleme

İşletim ortamında `EFTR_DATABASE_URL` ve `EFTR_DATA_DIR` açıkça tanımlanır. PostgreSQL sunucusuyla uyumlu `pg_dump` ve `pg_restore` için gerekirse `EFTR_PG_BIN` ayarlanır. Bir yedek PostgreSQL şemasını, o anda kayıtlara bağlı ekleri ve SHA-256 sağlama toplamlarını içerir. Oturumlar, giriş denemesi sayaçları ve bekleyen hesap e-posta kodları yedeğe alınmaz. Eşzamanlı bir değişiklik kopyalanacak dosyayı kaldırırsa yedek tamamlanmaz ve yeniden denenebilir.

```powershell
.venv/Scripts/python.exe -m eftr.cli backup --output <yeni-yedek-klasörü>
```

Yedek klasörünü erişimi sınırlı ve şifreli bir diskte oluşturun. Komut yedek dosyalarını kendi başına şifrelemez. Klasör tamamlandığında `manifest.json` oluşur. Geri yükleme için bu sürümle alınmış, kaynağı bilinen bir yedek kullanın.

Geri yüklemeden önce `EFTR_DATABASE_URL` değerini ayrı, boş bir PostgreSQL veritabanına, `EFTR_DATA_DIR` değerini henüz oluşturulmamış bir servis klasörüne çevirin. Komutu ve dosya doğrulamasını tamamladıktan sonra bu hedefte API'yi açın. Kullanıcıların yeniden giriş yapması gerekir.

```powershell
.venv/Scripts/python.exe -m eftr.cli restore --input <yedek-klasörü>
```

Yedekten dönüş testi `EFTR_TEST_BACKUP_POSTGRES_URL` ile ayrı bir test sunucusu kullanır. Test hesabı, testin oluşturduğu iki kurmaca veritabanını kurup kaldırabilmelidir. Uygulamanın çalıştığı veritabanı bu amaçla kullanılmaz.

## Hesap e-postası

Hesap e-postası, örtük TLS kullanan bir SMTP sunucusuyla gönderilir. Sunucunun adresi ve göndereni `EFTR_SMTP_HOST` ve `EFTR_SMTP_FROM` ile ayarlanır. Varsayılan port 465'tir. Port ve varsa SMTP giriş bilgileri `EFTR_SMTP_PORT`, `EFTR_SMTP_USER` ve `EFTR_SMTP_PASSWORD` üzerinden verilir. SMTP ayarı bulunmayan yerel örnek servis e-posta göndermez.

- `GET /v1/auth/email-actions` e-posta işlemlerinin bu serviste açık olup olmadığını döndürür.
- Giriş ekranı `POST /v1/auth/password-reset/request` ile e-posta adresine kod ister. Sunucu kayıtlı ve kayıtsız adreslere aynı yanıtı verir. Kod ve yeni parola `POST /v1/auth/password-reset/confirm` ile gönderilir.
- Oturum sahibi `POST /v1/auth/email-verification/request` ile kendi adresine kod ister ve `POST /v1/auth/email-verification/confirm` ile doğrular. Profil yanıtında `email_verified` alanı bulunur.
- Kod 20 dakika geçerlidir ve bir kez kullanılır. Yeni kod aynı amaçtaki önceki kodu geçersiz kılar. Kodun yalnızca özeti veritabanında tutulur. Parola değişince tüm önceki oturumlar ve hesap e-posta kodları kapanır. Kullanıcı normal giriş ekranını kullanarak yeni oturum açar.

PostgreSQL'de uygulamayı bu sürüme yükseltmeden önce şemayı `migrate` ile güncelleyin. Önceki hesaplar korunur. Daha önce doğrulanmamış hesaplar Profil ekranında adresini doğrulayabilir. SMTP teslimi testlerde kurmaca göndericiyle çalıştırılır. Üretim gönderen adresinin teslimi henüz doğrulanmadı.

## Açık oturumlar

Profil ekranı `GET /v1/auth/sessions` ile hesabın geçerli oturumlarını gösterir. Son kullanma zamanı ve varsa platform ile açılış zamanı listelenir. Yanıta oturum anahtarı veya özeti eklenmez.

`DELETE /v1/auth/sessions/{id}` kullanıcının seçtiği diğer oturumu kapatır. `DELETE /v1/auth/sessions/others` bu işlemi hesabın diğer bütün oturumlarına uygular. Kullanıcının işlem yaptığı oturum açık kalır ve Çıkış yap seçeneğiyle kapatılabilir. Diğer hesapların oturumlarına erişim verilmez. Önceki sürümlerde açılmış geçerli oturumlar cihaz bilgisi olmadan listelenir.

## FTR takibini dışa aktarma

`POST /v1/relationships/{id}/export` açık veya kapalı FTR takibinin hastasına ve atanmış fizyoterapistine bir ZIP verir. Arşivdeki `takip.json` paylaşılabilir muayeneleri, kullanılan ölçütleri, egzersiz programlarını ve sürümlerini, geri bildirimleri, mesajları ve ek listesini taşır. `include_attachments: true` seçilirse dosyalar da eklenir. Özel notlar ve durum değişikliği gerekçeleri arşive girmez.

Arşiv sınırı 50 MB. Büyük ekler ayrı indirilebilir. İndirme sunucuda yetki kontrolünden geçer ve içerik denetim günlüğüne yazılmaz. Uygulama arşivi kullanıcının seçtiği konuma kaydeder.

## Uygulama açıkken mesaj güncellemeleri

`GET /v1/message-updates` geçerli oturumla çağrılır. İlk yanıt bir değişiklik işareti döndürür. İstemci sonraki istekte bu değeri `cursor` olarak gönderir. Yalnızca kullanıcının görebildiği ilişkilerin katılım durumu ile onaylı takiplerin mesaj değişiklikleri yaklaşık saniyede bir yeniden kontrol edilir. Değişiklik varsa istek hemen, yoksa yaklaşık 20 saniye sonra döner. Beklerken veritabanı bağlantısı açık tutulmaz.

Telefon bildirimi hizmeti `EFTR_PUSH_ENABLED=1` ile etkinleşir. `GET /v1/push-device` geçerli Android veya iOS oturumu için kullanılabilirlik ve kayıt durumunu döndürür. `PUT` ile `installation_id` bildirilir, `DELETE` geçerli cihaz kaydını kaldırır. Aynı Firebase kurulum kimliği bir oturuma bağlanır ve çıkış veya oturum iptaliyle kayıt silinir. Mesaj işlemiyle birlikte yalnız yetkili alıcı cihazları için teslim kaydı oluşturulur. `python -m eftr.push_worker` kuyruktaki kayıtları işler ve FCM'ye yalnız genel yeni mesaj uyarısı gönderir. Oturum dışı cihaz kayıtları ve teslim kuyruğu yedeğe taşınmaz.

İşaret mesaj içeriği taşımaz. İstemci değişiklikte takipleri ve açık konuşmayı mevcut yetkili uç noktalardan yeniler. Oturum iptal edilirse istek 401 döner. Bağlantı döndüğünde istemci son işaretinden devam eder. Arka plan cihaz bildirimi için ayrı bir bildirim altyapısı gerekir.

## Servis davranışı

- Parolalar Argon2 ile özetlenir. Rastgele oturum anahtarlarının yalnızca SHA-256 özeti veritabanında bulunur. Oturum 12 saattir; çıkış sunucu kaydını siler.
- Hasta katılımı uzman onaylanmadan sağlık kaydına erişim vermez. Sunucu her ilişkide kullanıcı ve klinik yetkisini yeniden doğrular.
- Program, ölçüm, mesaj ve geri bildirim yazmalarında UUID biçiminde `Idempotency-Key` gerekir. Aynı işlem aynı yanıtı döndürür; içerik değişirse 409 döner. Program ve geri bildirim güncellemeleri beklenen sürümü doğrular.
- Program sürümleri saklanır. Tamamlanan görev kendi sürümüne bağlıdır. Yeni geri bildirim için güncel program gerekir. Tarihler Türkiye takvimine göre doğrulanır. Henüz çevrimdışı yazma kuyruğu yoktur.
- Aynı gün birden fazla muayene kaydedilebilir. İlgili uzman `PUT /v1/assessments/{id}` ile gerekçe ve `expected_revision` göndererek mevcut muayeneyi düzeltebilir. Tekrar gönderim işlem kimliğiyle yönetilir. `GET /v1/assessments/{id}/corrections` yalnızca ilgili uzmana önceki kaydı, gerekçeyi, işlemi yapanı ve zamanı döndürür. Hasta güncel paylaşılabilir alanları görür. Farklı yöntemlerle ölçülen değerler istemcide ayrı seriler olarak gösterilir. Sıfır ve ölçülmemiş değer ayrıdır.
- `private_note` hasta yanıtından sunucuda çıkarılır. `shared_note` ve tanı ilgili hastaya açıktır. Bu görünürlük ilk sürümün ihtiyatlı ürün kararıdır, uzmanla doğrulanmalıdır.
- Dosyalar yalnızca yetkili indirme uç noktasından okunur. Genel paylaşım URL'si yoktur. PDF, PNG, JPEG ve MP4 için başlık kontrolü ve 25 MB sınırı vardır; bu kontrol zararlı yazılım taraması değildir.
- Sağlık verisi ve mesaj içerikleri denetim günlüğüne yazılmaz. API yanıtlarına `no-store` eklenir.
- Profil fotoğrafı yalnızca hesap sahibi ve onaylı takip ilişkisi üzerinden okunur. JPEG/PNG en fazla 5 MB ve 20 megapikseldir; 640 piksele küçültülüp metadata olmadan yeniden kodlanır.
- Kütüphane görsel/video dosyası hasta dosyasından ayrıdır. Hasta yalnızca kendisine atanmış programın güncel veya tarihsel sürümünde bulunan içeriğe erişebilir. Medya isteği ve Range istekleri aynı yetki kontrolünden geçer.
- Kendi hareketini kütüphaneye kaydetme işlemi genel ad/açıklama ve medya bağlantısını alır. Hastaya özel set, tekrar ve notu şablona taşımaz. İşlem kimliği tekrar kaydı önler.
- Giriş denemesi sınırları veritabanında atomik artırılır. Aynı anda gelen denemeler sayacı sıfırlayamaz. Hesap için 15 dakikada 8, kaynak IP için 60 deneme sınırı vardır; gerçek klinik yüküne göre ayrıca değerlendirilmelidir.
- İstek gövdesi 26 MB ile sınırlandırılır; dosya içeriği ayrıca 25 MB sınırından geçer. Bu sınırlamalar toplam kullanıcı depolama kotası yerine geçmez.

## Üretimden önce

Yerel geliştirme varsayılan olarak `EFTR_MODE=local` ile çalışır. Üretim kurulumu için `EFTR_MODE=production`, ayrı bir PostgreSQL bağlantısı, `EFTR_DATA_DIR`, hesap e-postası ayarları ve kök HTTPS adresi olarak `EFTR_PUBLIC_URL` gerekir. Üretim modu örnek veri kurulumunu ve etkileşimli API belgelerini kapatır. Servis yalnızca yapılandırılan sunucu adı ve HTTPS şemasıyla gelen istekleri işler.

Üretim servisi FTR kliniklerini listeler ve FTR katılım kodlarını kabul eder. İlk uzman davetini `create-clinic --specialty physiotherapy` komutuyla oluşturun. Üretimde beslenme rotaları, eski beslenme kliniklerine ait davetler ve doğrudan takip erişimi kapalıdır. Veritabanı geçişi önceki kayıtları korur.

TLS'yi aynı makinedeki bir ters vekil sunucuda sonlandırıyorsanız Uvicorn'u yerel adrese bağlayın. Vekil sunucunun `Host` ve `X-Forwarded-Proto` değerlerini ayarlamasını ve `X-Forwarded-For` değerini gördüğü istemci adresiyle yeniden yazmasını sağlayın. Uvicorn portunu dışarı açmayın. Örnekte güvenilen vekil yalnızca yerel IPv4 adresidir. [Uvicorn dağıtım belgeleri](https://uvicorn.dev/deployment/#proxies-and-forwarded-headers)

```sh
python -m eftr.cli migrate
python -m uvicorn eftr.app:create_app --factory --host 127.0.0.1 --port 8765 --proxy-headers --forwarded-allow-ips 127.0.0.1 --no-access-log
```

Üretimden önce SMTP teslimi, fiziksel cihazlarda güvenli kalıcı oturum testi, HTTPS alan adı, güvenli yedek saklama ve geri yükleme provası, veri saklama ve silme politikası, mevzuat ve açık rıza incelemesi, dosya taraması, kapasite çalışması, izleme ve bağımsız güvenlik incelemesi tamamlanmalıdır. PostgreSQL şema komutu üretim kurulumu sırasında seçilen ortamda ayrıca denenmelidir. API şu anda erişilebilir kayıtları tek yanıtta getirir. Büyük hasta geçmişi için sayfalama gereklidir.

Okuma konumu `POST /v1/relationships/{id}/seen` isteğindeki `message_id` ile ilerletilir. Kimlik aynı takipteki yüklenmiş bir mesajı göstermelidir. Yeni mesajlar otomatik olarak araya katılmaz; daha eski bir mesajla yapılan istek konumu geriye almaz.

## FTR egzersiz şablonları

- `GET /v1/clinics/{id}/exercise-templates` klinik üyelerine özet liste verir. `q` ve `offset` ile arama ve sayfalama desteklenir. Tek şablonun içeriği `/{template_id}` üzerinden okunur.
- `POST` için işlem kimliği gerekir. Şablonda ad, uygulama günleri, kütüphane hareket kimlikleri, set, tekrar ve süre vardır. Atama tarihleri, hasta ve görev kimlikleri, serbest atama açıklaması ve notlar şablon sözleşmesine dahil değildir. Sunucu hareketleri genel veya ilgili kliniğin kütüphanesinden doğrular.
- `DELETE /{template_id}` yalnızca şablonu oluşturan uzmana ve klinik sahibine açıktır. Şablon yeni programın taslağını doldurur. Bir program ancak mevcut atama uç noktasıyla hastaya kaydedilir. Şablon silindiğinde kaydedilmiş programlar ve onların sürümleri korunur.

## Besin kütüphanesi ve öğün planları

- `GET /v1/foods?clinic_id=...&q=...&category=...&offset=0&limit=100` genel 500 referans kaydı ve kliniğin kendi besinlerini arar. Yalnızca beslenme kliniğinin uzmanı erişir; sayfa sınırı en fazla 1000'dir.
- `POST /v1/clinics/{id}/foods` isim, tarif, toplam baz gram ve o grama ait besin değerlerini alır. 100 grama normalleştirir; makrolar zorunlu, enerji/lif isteğe bağlıdır. Enerji verilmezse yaklaşık 4/4/9 hesabı etiketlenir.
- `GET/POST /v1/clinics/{id}/meal-templates` kliniğe özel listelerdir. Oluştururken hasta notları, enerji bilgisi ve tamamlandı işaretleri taşınmaz.
- `POST /v1/relationships/{id}/energy-estimate` manuel veya Mifflin–St Jeor girdisini doğrular; klinik uygunluk uzman onayıyla değerlendirilir. Bu istek tek başına planı kaydetmez.
- `POST /v1/relationships/{id}/nutrition-plans` pazartesi başlangıçlı haftanın planını oluşturur. Aynı takipte aynı hafta yinelenemez.
- `PUT /v1/nutrition-plans/{id}` `expected_revision` ile yeni sürüm yazar. Planın hafta tarihi değişmez. Yazmalar `Idempotency-Key` ister.
- `GET /v1/nutrition-plans/{id}/history` atanmış planın değişmez sürümlerini onaylı hasta veya uzman için döndürür. Güncel planlar takip detayının `nutrition_plans` alanındadır.

Günler 0–6; öğün anahtarları `breakfast`, `morning_snack`, `lunch`, `afternoon_snack`, `dinner`, `evening_snack` şeklindedir. Her giriş `food_id`, `grams`, `meal`, `note` alır. Kaynak besin ve makro bilgisi sunucuda çözülür; başka kliniğin özel besini reddedilir. Boş gün tamamlandı sayılamaz. Yedi gün tamamlanmadan haftalık toplam/açık `null` kalır. Hastanın planı okuması ile planı değiştirmesi ayrı yetkilerdir.

Kaynak lisansı, USDA sürümü, Türkiye verisi ayrımı ve denklem sınırları `docs/KUTUPHANE_KAYNAKLARI.md` içindedir. Özel besin, şablon, plan ve sürümler yeni tablolarda saklanır; eski tabloların kolonları değiştirilmez.
