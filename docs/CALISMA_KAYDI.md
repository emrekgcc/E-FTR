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
