# E-FTR ortak sunucusunu kurma

Tüm klinikler aynı E-FTR HTTPS adresine bağlanır. Her klinik ayrı hasta kayıtlarıyla çalışır. Bu yapı bir Linux sunucusunda Docker Compose ile PostgreSQL 17, E-FTR API ve Caddy'yi çalıştırır.

## İlk kurulum

1. Sunucuya Docker Engine ve Compose'u kurun. E-FTR için bir DNS adı belirleyip sunucunun adresine yöneltin. Dışarıdan TCP 80 ve 443 erişimi gerekir. PostgreSQL ve API portları yalnızca Docker ağında kullanılır.
2. Bu klasörde `.env.example` dosyasını `.env` olarak kopyalayın (Linux'ta `chmod 600 .env`). İki ayrı PostgreSQL parolası üretin (`openssl rand -hex 32`) ve alan adı ile gerçek SMTP bilgilerini girin. SMTP SSL bağlantı portunu sağlayıcınızla doğrulayın.
3. `deploy` klasöründe aşağıdaki komutları çalıştırın.

```sh
docker compose config --quiet
docker compose build api
docker compose up -d --wait db
docker compose run --rm --no-deps api python -m eftr.cli migrate
docker compose up -d api proxy
```

Caddy DNS doğru yönlendirilmişse HTTPS sertifikasını otomatik alır. API ve PostgreSQL ayrı kapalı portlarda çalışır. Uvicorn yalnızca Caddy'nin Docker ağındaki adresinden gelen yönlendirme bilgilerini kabul eder. Caddy'nin sabit IP'si otomatik adres dağıtım aralığı dışında kalır. Varsayılan ağ adresi sunucudaki diğer Docker ağlarıyla çakışırsa `EFTR_PROXY_SUBNET`, `EFTR_PROXY_DYNAMIC_RANGE` ve `EFTR_PROXY_IP` değerlerini birlikte değiştirin. PostgreSQL ve servis dosyaları kalıcı Docker birimlerindedir. [Caddy HTTPS belgeleri](https://caddyserver.com/docs/automatic-https)

Dışarıdan `curl --fail https://ftr.example.com/health` ile servis yanıtını, `curl --fail https://ftr.example.com/ready` ile veritabanı ve dosya klasörünün hazır olduğunu kontrol edin. Komutlardaki örnek alan adını gerçek adresinizle değiştirin. Aynı adresi Windows, Android ve iOS klinik dağıtımlarında `API_BASE_URL` olarak kullanın. Sunucu izleme sisteminde `/ready` için HTTPS kontrolü tanımlayın.

## İlk klinik

Yeni kliniğin sahibinin e-posta adresini kullanarak ayrı bir uzman daveti oluşturun.

```sh
docker compose exec -T api python -m eftr.cli create-clinic --specialty physiotherapy --name "Klinik adı" --email uzman@example.com --output /var/lib/eftr/klinik-daveti.json
mkdir -p .local
chmod 700 .local
docker compose cp api:/var/lib/eftr/klinik-daveti.json .local/klinik-daveti.json
chmod 600 .local/klinik-daveti.json
```

Dosyadaki tek kullanımlık uzman davetini ilgili klinik sahibine özel kanaldan ulaştırın. Her yeni klinik için ayrı çıktı yolu seçin. Fizyoterapistleri ve hasta katılım kodlarını klinik sahibi uygulama üzerinden yönetebilir.

## Yeni sürüm

Servisi güncellemeden önce yedek alın ve önceki sürüme dönüş planını doğrulayın. Bu komutta yedek klasörüne benzersiz bir ad verin.

```sh
docker compose exec -T api python -m eftr.cli backup --output /var/lib/eftr-backups/surum-oncesi
docker compose cp api:/var/lib/eftr-backups/surum-oncesi .local/surum-oncesi
```

Yedeği şifreli ve sunucudan ayrı bir konuma kopyalayın. Yeni sürümün kodunu aldıktan sonra API'yi durdurun, imajı oluşturun, şema yükseltmesini çalıştırın ve servisi açın.

```sh
docker compose stop api
docker compose build api
docker compose run --rm --no-deps api python -m eftr.cli migrate
docker compose up -d api proxy
```

Yedekten dönüş ayrı bir boş veritabanına ve yeni bir veri klasörüne yapılır. [Yedek ve geri yükleme sözleşmesi](../services/api/README.md)

## Kabul testi

Klinik kullanıma açılmadan önce kurmaca verilerle ayrı bir test ortamı hazırlayın. Gerçek hasta verisi kullanılmaz. `eftr-kabul-` ile başlayan bir `example.com` uzman e-postasıyla yeni klinik daveti üretilirse `tools/test_clinic_service.py` HTTPS üzerinden hasta kaydı, kodla katılım, uzman onayı ve iki yönlü mesaj teslimini kontrol eder. Her çalıştırmada yeni bir uzman daveti gerekir. Testin yazdığı kurmaca kullanıcılar ve kayıtlar test veritabanında kalır.

GitHub Actions ayrıca aynı dağıtım dosyalarını kullanarak yerel TLS sertifikalı kurmaca sunucu, klinik kabulü ve yedekten dönüşü çalıştırır. Canlı DNS ve TLS sertifikası, e-posta teslimi, fiziksel cihaz kabulü, gerçek dağıtım imzaları, izleme ve veri yedeklerinin dış ortamda saklanması sunucu hazır olduğunda ayrıca doğrulanır.

## İsteğe bağlı telefon bildirimi servisi

Firebase Cloud Messaging projesi ve yetkili hizmet hesabı hazır olduğunda `.env` dosyasına `EFTR_FCM_PROJECT` ile `EFTR_FCM_CREDENTIALS_FILE` ekleyin. İkinci değer Git dışındaki hizmet hesabı JSON dosyasının mutlak yoludur. Linux'ta dosyayı yalnız bildirim servisi kullanıcısının (UID 10001) okuyabileceği izinlerle saklayın. Bu dosya yalnız bildirim konteynerine bağlanır.

```sh
docker compose -f compose.yaml -f compose.push.yaml config --quiet
docker compose -f compose.yaml -f compose.push.yaml build api push
docker compose -f compose.yaml -f compose.push.yaml stop api push
docker compose -f compose.yaml -f compose.push.yaml run --rm --no-deps api python -m eftr.cli migrate
docker compose -f compose.yaml -f compose.push.yaml up -d api proxy push
```

Giden telefon bildiriminin metni yalnızca E-FTR'de yeni mesaj olduğunu bildirir. İsim ve sağlık bilgileri gönderilmez. Kuyruk mesaj işlemiyle aynı veritabanı işleminde oluşur. Teslim sırasında oturum ve takip yetkisi yeniden denetlenir. Başarısız teslimler gecikmeli olarak tekrar denenir. Bildirim cihazları geçerli 12 saatlik oturuma bağlıdır. Oturum süresi dolduğunda kayıtları temizlenir ve yeni girişte kullanıcının seçimi doğrultusunda yeniden kayıt olunur. [FCM HTTP v1 gönderim belgeleri](https://firebase.google.com/docs/cloud-messaging/send/v1-api)

### Telefon uygulaması

- Firebase projesinde Android ve iOS için `com.emrekucukgocer.eftr` uygulamalarını tanımlayın. Android uygulamasına ait `google-services.json` dosyasını `apps/eftr/android/app/` klasörüne alın.
- iOS için Xcode'daki Runner hedefine `GoogleService-Info.plist` ekleyin ve Apple Developer hesabına ait APNs anahtarını Firebase projesinde tanımlayın. İmzalama profilinin Push Notifications yetkisini içerdiğini doğrulayın. En düşük iOS sürümü 15'tir.
- İlgili platforma özel ve Git dışında saklanan bir derleme ayar dosyası hazırlayın. Hizmet hesabının özel anahtarını uygulama dosyasına koymayın. `EFTR_FCM_*` alanlarına o platforma ait Firebase istemci yapılandırmasını girin.

```json
{
  "FTR_CLINIC_RELEASE": "true",
  "API_BASE_URL": "https://ftr.example.com",
  "EFTR_FCM_PROJECT": "firebase-proje-kimligi",
  "EFTR_FCM_APP_ID": "firebase-uygulama-kimligi",
  "EFTR_FCM_API_KEY": "firebase-istemci-api-anahtari",
  "EFTR_FCM_SENDER_ID": "firebase-gonderen-kimligi"
}
```

```sh
# apps/eftr klasöründe, gerçek ayar dosyasının yoluyla
flutter build apk --release --dart-define-from-file=/path/to/android-clinic.json
# macOS ve Xcode üzerinde
flutter build ipa --release --dart-define-from-file=/path/to/ios-clinic.json
```

Kullanıcı uygulamada oturum açtıktan sonra **Profilim › Telefon bildirimleri** seçeneğinden izin verip kayıt olur. İstemci Firebase Installation ID kullanır. Ekran açıkken mevcut canlı mesaj yenilemesi devam eder. Bildirime dokunulduğunda uygulama açılır ve mevcut oturumun takipleri yeniden yüklenir. [Firebase telefon bildirimleri](https://firebase.google.com/docs/cloud-messaging/flutter/get-started)

### Gerçek Firebase kabulü

Windows PowerShell 7 üzerinde Android SDK, Google Play destekli Pixel emülatörü, PostgreSQL ve Flutter araçlarıyla şu komut çalıştırılabilir.

```powershell
.\tools\Test-ClinicDevices.ps1 -PhonePush
.\tools\Test-ClinicDevices.ps1 -ExistingPilot
.\tools\Test-ClinicDevices.ps1 -ExistingPilot -PhonePush
```

Yerel `.local/firebase/google-services.json` dosyası ve yalnız FCM gönderme yetkisi bulunan `.local/firebase/secrets/notification-service-account.json` dosyası gerekir. Varsayılan test yalıtılmış bir PostgreSQL ve HTTPS sunucusu açar. `-ExistingPilot` ile cihazlar çalışan bilgisayar test sunucusunun internet HTTPS adresine normal sertifika doğrulamasıyla bağlanır ve ayrı kurmaca klinik üretir. `-PhonePush` ile kurmaca hasta cihazı bildirim iznini verir, arka plana geçer ve uzman mesajı gönderilir. Android'in sistem bildirim listesi kontrol edilir. Ardından uygulama ön plana alınır ve mesaj doğrulanır. Gerçek hasta bilgileri kullanılmaz.

## Kendi bilgisayarında ücretsiz klinik testi

Windows bilgisayarda ayrı PostgreSQL, API ve FCM işçisi ile internet HTTPS adresi açıyorum. Ücretsiz ngrok hesabının geliştirme alan adı yeniden başlatmalarda korunur. Resmi, imzası doğrulanmış ngrok Windows aracını `.local/tools/ngrok/ngrok.exe` konumunda hazırlayın. İlk kurulumda ngrok panelindeki ücretsiz alan adını ve Authtoken değerini kullanın. Anahtar PowerShell'in gizli girdi alanından alınarak Git dışındaki yerel ayara kaydedilir.

```powershell
.\tools\Configure-LocalClinicTunnel.ps1 -Domain 'ornek.ngrok-free.dev' -StartServer
.\tools\Start-LocalClinicTest.ps1
.\tools\Build-LocalClinicTest.ps1 -Platform Windows
.\tools\Build-LocalClinicTest.ps1 -Platform Android
.\tools\Start-LocalClinicTest.ps1 -Stop
```

Derlemeler `.local/pc-clinic-test/packages/<alan-adı>/` altında saklanır. Android test imzası ilk derlemede aynı özel test klasöründe oluşturulur ve sonraki test sürümlerinde kullanılır. Windows paketini açmak ve gerektiğinde sunucuyu yeniden başlatmak için repo kökündeki `EFTR-Klinik-Test.cmd` dosyasına çift tıklayın. Bilgisayar açık ve internete bağlı kaldığı sürece servis çalışabilir. Ücretsiz ngrok planında aylık 20.000 HTTP isteği ve 1 GB trafik sınırı vardır. Kurmaca kabul ve geliştirme testlerine uygundur. [ngrok ücretsiz plan sınırları](https://ngrok.com/docs/pricing-limits/free-plan-limits)

Geçici adres için `-TunnelProvider Cloudflare` ya da `-TunnelProvider LocalhostRun` seçenekleri var. Bu sağlayıcılarda adres değişirse istemcileri yeni HTTPS adresiyle yeniden derlemek gerekir. [Cloudflare test tüneli](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/) · [localhost.run ücretsiz geliştirme tüneli](https://localhost.run/docs/free-tier)

Test sunucusu yalnız `example.com` hesaplarını kabul eder. Kurmaca hesap e-postaları yerel test kutusuna yazılır. Dosyalar ve veritabanı Git dışında `.local/pc-clinic-test/` altında kalır. Gerçek sağlık verilerinin ve gerçek kliniklerin kullanımı için üretim hizmetinin erişilebilirliği, güvenlik incelemesi, gerçek e-posta teslimi ve bağımsız şifreli yedekleme gerekir.
