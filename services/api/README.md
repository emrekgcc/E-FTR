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

## Üretimden önce

E-posta doğrulama, parola sıfırlama ve oturum yönetimi ekranları; HTTPS alan adı; yedekleme ve geri yükleme denemesi; veri saklama/silme politikası; mevzuat ve açık rıza incelemesi; dosya taraması; kapasite/rate-limit çalışması; şema göçleri; izleme ve bağımsız güvenlik incelemesi tamamlanmalıdır. SQLite yerel geliştirme içindir; çok kullanıcılı dağıtımda PostgreSQL ve göç planı ayrıca doğrulanacaktır. API şu anda erişilebilir kayıtları tek yanıtta getirir; büyük hasta geçmişi için sayfalama gereklidir.
