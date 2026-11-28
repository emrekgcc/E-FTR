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

Uzman hesabı genel hasta kaydı üzerinden oluşturulamaz. Aktivasyon daveti ve e-posta eşleşmelidir. İlk sürümde bir kliniğin bir uzman sahibi vardır. Aynı hastanın farklı kliniklerle takipleri birbirine açılmaz.

## Doğrulama

```powershell
.venv/Scripts/python.exe -m pytest -q
```

Testler geçici veritabanlarıyla çalışır. Windows'ta kısıtlı ağ ortamı Python olay döngüsünün yerel soket çiftini engellerse test süreci bekleyebilir; normal yerel terminalde çalıştırılmalıdır.

## Servis davranışı

- Parolalar Argon2 ile özetlenir. Rastgele oturum anahtarlarının yalnızca SHA-256 özeti veritabanında bulunur. Oturum 12 saattir; çıkış sunucu kaydını siler.
- Hasta katılımı uzman onaylanmadan sağlık kaydına erişim vermez. Sunucu her ilişkide kullanıcı ve klinik yetkisini yeniden doğrular.
- Program, ölçüm, mesaj ve geri bildirim yazmalarında UUID biçiminde `Idempotency-Key` gerekir. Aynı işlem aynı yanıtı döndürür; içerik değişirse 409 döner. Program ve geri bildirim güncellemeleri beklenen sürümü doğrular.
- Program sürümleri saklanır. Tamamlanan görev kendi sürümüne bağlıdır. Yeni geri bildirim için güncel program gerekir. Tarihler Türkiye takvimine göre doğrulanır. Henüz çevrimdışı yazma kuyruğu yoktur.
- Muayeneler eklemelidir; aynı gün birden fazla kayıt mümkündür. Farklı yöntemlerle ölçülen değerler istemcide ayrı seriler olarak gösterilir. Sıfır ve ölçülmemiş değer ayrıdır.
- `private_note` hasta yanıtından sunucuda çıkarılır. `shared_note` ve tanı ilgili hastaya açıktır. Bu görünürlük ilk sürümün ihtiyatlı ürün kararıdır, uzmanla doğrulanmalıdır.
- Dosyalar yalnızca yetkili indirme uç noktasından okunur. Genel paylaşım URL'si yoktur. PDF, PNG, JPEG ve MP4 için başlık kontrolü ve 25 MB sınırı vardır; bu kontrol zararlı yazılım taraması değildir.
- Sağlık verisi ve mesaj içerikleri denetim günlüğüne yazılmaz. API yanıtlarına `no-store` eklenir.
- Profil fotoğrafı yalnızca hesap sahibi ve onaylı takip ilişkisi üzerinden okunur. JPEG/PNG en fazla 5 MB ve 20 megapikseldir; 640 piksele küçültülüp metadata olmadan yeniden kodlanır.
- Kütüphane görsel/video dosyası hasta dosyasından ayrıdır. Hasta yalnızca kendisine atanmış programın güncel veya tarihsel sürümünde bulunan içeriğe erişebilir. Medya isteği ve Range istekleri aynı yetki kontrolünden geçer.
- Kendi hareketini kütüphaneye kaydetme işlemi genel ad/açıklama ve medya bağlantısını alır. Hastaya özel set, tekrar ve notu şablona taşımaz. İşlem kimliği tekrar kaydı önler.
- Giriş denemesi sınırları veritabanında atomik artırılır. Aynı anda gelen denemeler sayacı sıfırlayamaz. Hesap için 15 dakikada 8, kaynak IP için 60 deneme sınırı vardır; gerçek klinik yüküne göre ayrıca değerlendirilmelidir.
- İstek gövdesi 26 MB ile sınırlandırılır; dosya içeriği ayrıca 25 MB sınırından geçer. Bu sınırlamalar toplam kullanıcı depolama kotası yerine geçmez.

## Üretimden önce

E-posta doğrulama, parola sıfırlama ve oturum yönetimi ekranları; HTTPS alan adı; yedekleme ve geri yükleme denemesi; veri saklama/silme politikası; mevzuat ve açık rıza incelemesi; dosya taraması; kapasite/rate-limit çalışması; şema göçleri; izleme ve bağımsız güvenlik incelemesi tamamlanmalıdır. SQLite yerel geliştirme içindir; çok kullanıcılı dağıtımda PostgreSQL ve göç planı ayrıca doğrulanacaktır. API şu anda erişilebilir kayıtları tek yanıtta getirir; büyük hasta geçmişi için sayfalama gereklidir.

Okuma konumu `POST /v1/relationships/{id}/seen` isteğindeki `message_id` ile ilerletilir. Kimlik aynı takipteki yüklenmiş bir mesajı göstermelidir. Yeni mesajlar otomatik olarak araya katılmaz; daha eski bir mesajla yapılan istek konumu geriye almaz.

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
