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

Dışarıdan `curl --fail https://ftr.example.com/health` ile servis yanıtını kontrol edin. Komuttaki örnek alan adını gerçek adresinizle değiştirin. Aynı adresi Windows, Android ve iOS klinik dağıtımlarında `API_BASE_URL` olarak kullanın.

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
