# Teknik kararlar

## İstemci

28 Kasım 2026 planlamasında hedefler Android, iOS ve Windows masaüstü olarak netleşmiştir. Önceki belgelerdeki Flutter/Dart ve Provider seçimleri teknik seçenekler olarak kayıtlıdır. Yeni başlangıçta kullanıcı akışları ve veri modeli tamamlandıktan sonra bu seçimler hedef platformlar açısından değerlendirilecektir. Ortak iş kuralları istemci ekranlarından ayrılacaktır.

## Kimlik ve üyelik

Firebase Authentication planlanmıştır. Eski açıklamalardaki cihazda saklanan kullanıcı adı veya davet kodu tek başına kimlik doğrulama olarak kullanılmayacaktır. Davetle katılım, klinik üyeliği ve yetkili rol atama güvenilir sunucu işlemlerinde doğrulanacaktır. Hasta istemciden kendi rolünü uzman olarak değiştiremeyecektir.

## Veri ve dosya

Önceki plan Realtime Database ve Cloud Storage kullanımıdır. Yeni ürün kapsamındaki tarihli ölçümler, atama sürümleri ve üyelik onayı için veri modeli çıkarıldıktan sonra altyapı seçimi yeniden değerlendirilecektir. Klinik, uzman-hasta ilişkisi ve hasta kimlikleri veri erişiminde doğrulanacaktır. Dosyalar Base64 olarak ana veritabanına yazılmayacaktır. Yetkili dosya erişimi için kalıcı ve herkese açık sağlık dosyası bağlantıları kullanılmayacaktır. Kesin sunucu sözleşmesi entegrasyon aşamasında belgelenecektir.

## Mevcut belgeler

`docs` içindeki Word belgesi önceki arayüz planını içerir. 28 Kasım 2026 yeniden planlamasının güncel kararları `PROJE_KAPSAMI.md` ve `ARAYUZ_AKISLARI.md` içinde tutulur. Word belgesi bu turda değiştirilmedi. Önceki çalışma klasörlerindeki belgeler incelenirken eski kişi atıfları ve teknik kararlar ayrıca gözden geçirilecektir. Geliştirici olarak yalnızca Emre Küçükgöçer yazılacaktır.

## Doğrulanacak konular

Firebase proje yapılandırması, veri saklama süresi, izin akışları, dosya sınırları ve hedef cihaz sürümleri uygulama geliştirilirken kesinleştirilecektir. Gerçek kullanıcı verisiyle kullanım, geliştirme örneklerinden ayrı ele alınacaktır.

## 28 Kasım 2026 - Ortak servis kararı

Yeni uygulama Flutter ile Android, iOS ve Windows için geliştirilmektedir. UI, oturum/çalışma alanı durumu ve servis istemcisi ayrı tutulur. Provider yalnızca ekran durumunu taşır; klinik yetkisini istemci belirlemez.

Yeni tarihli ölçümler, çoklu bakım ilişkileri ve program sürümleri için FastAPI + SQLAlchemy tabanlı ortak API uygulanmıştır. SQLite yerel geliştirme veritabanıdır; üretim dağıtımı ve PostgreSQL göçleri tamamlanmış değildir. Önceki Firebase seçenekleri bu yeni başlangıçta uygulanmamıştır. Bu tercih, ilişkisel kısıtlar ve atomik sürüm/idempotans işlemlerinin aynı sunucuda yürütülmesi içindir.

Kimlik doğrulama ilk yerel sürümde Argon2 parolaları ve sunucuda özeti saklanan 12 saatlik rastgele oturumlarla yapılır. İstemci anahtarı bellekte tutar; yeniden açılınca giriş gerekir. Kalıcı giriş için platformun güvenli anahtar deposu ayrıca değerlendirilecektir. Uzman rolü operatörün tek kullanımlık davetinden gelir. Hasta kayıt isteği rol alanı kabul etmez.

Mesaj ve veri yenilemesi ilk istemcide 12 saniyelik kontrollü sorgulama ile yapılır. Bu yaklaşım anlık WebSocket akışı veya çevrimdışı eşitleme olarak tanıtılmayacaktır. Program/geri bildirim sürümü çakışırsa 409 ile yenileme istenir. Ayrıntılar `services/api/README.md` içindedir.

Geçici ürün kararı: muayenede ayrı hasta notu ve özel uzman notu bulunur. Özel not API'nin hasta yanıtına eklenmez. İlk sürümde klinik başına tek uzman sahibi bulunur; ekip yetkilendirmesi sonraki tasarımdır. Her iki karar kullanıcı/alan uzmanıyla tekrar gözden geçirilebilir.

## Medya ve Windows oynatımı

Hasta takibine yüklenen raporlar ile klinik hareket kütüphanesinin dosyaları ayrı kayıtlardır. Bir hastanın dosyası doğrudan başka hastanın programına bağlanmaz. Kütüphane videosu hastaya ancak program ataması üzerinden açılır. Geçmiş program sürümlerinin içerik erişimi korunur.

Android/iOS için Flutter `video_player`, Windows için Media Foundation kullanan `video_player_win` seçilmiştir. Windows paketinin 3.3.2 sürümü, özel HTTP başlıklı akışta URL portunu yok sayıp her bağlantıyı HTTPS/443'e yönlendirmektedir. `packages/video_player_win` içinde kaynak ve BSD lisansı korunarak port ve şema için iki satırlık düzeltme yapılmıştır. Sertifika kontrolü gevşetilmemiştir. Düzeltilmiş yerel paket MP4'ün gerçek Windows oynatım testiyle kontrol edilmiştir. Kaynak, değişiklik ve kaldırma koşulu paketin `EFTR_PATCH.md` dosyasındadır.

İstemci video için herkese açık URL üretmez ve kendi geçici video dosyasını diske yazmaz. Oynatıcı, yetkili API uç noktasına oturum başlığıyla bağlanır. Uygulama kapanınca/ekran değişince oynatıcı bırakılır. Kullanıcının açıkça dosya indirmesi ise seçtiği yerel konuma kaydeder.

## 28 Kasım 2026 - Kütüphaneler ve beslenme planları

Referans besin ve hareket katalogları sürümlü JSON olarak API kaynaklarıyla dağıtılır; uygulama kullanılırken USDA veya başka bir besin servisine hasta bilgisi gönderilmez. Besinlerin ham kaynağı ve yeniden üretim işlemi `KUTUPHANE_KAYNAKLARI.md` içindedir. Kullanıcı YouTube bağlantısına basarsa dış tarayıcıya geçer; videolar API'ye indirilmez. URL açma için `url_launcher` 6.3.2 kilitli bağımlılığı eklenmiştir.

Mevcut veritabanı tablolarına kolon eklemek yerine `ExerciseResource`, `ClinicFood`, `NutritionPlan`, `NutritionRevision` ve `MealTemplate` tabloları eklenmiştir. Eski program, medya, muayene ve geri bildirim kayıtları korunur. Genel üretim göç sistemi ihtiyacı devam eder.

Beslenme planında takip ilişkisi ve pazartesi tarihi birlikte benzersizdir. Değişiklikler beklenen sürüm ve atomik idempotans anahtarıyla yazılır. Her sürüm, besinin kaynak açıklamasını ve besin değerlerini anlık görüntü olarak saklar. Böylece yeni referans katalog eski planın makrolarını değiştirmez. Hesap sunucuda da yapılır; istemci toplamları yetkili kabul edilmez. Eksik değer `null` olarak korunur.

Klinik ürün/tarifleri ve hazır listeleri yalnızca o kliniğin uzmanı okuyup oluşturabilir. Hastalar yalnızca onaylı takiplerine atanmış planı ve sürüm geçmişini okur. Şablona hasta notu, enerji ihtiyacı veya tamamlandı işareti aktarılmaz. Başka kliniğin özel besin/hareket kimliğiyle atama sunucuda reddedilir. Egzersizin çizim ve kaynak kimliği de istemciden güvenilir sayılmaz; sunucu seçilen kayıtla eşleştirir.

Enerji tahmini ayrı girdidir; manuel uzman değeri veya uygun yetişkinde gerekli bilgileri tamamlanmış denklem hesabı alınır. Cinsiyet, yaş ve aktivite bilgisi çıkarımla doldurulmaz. Yedi gün tamamlanmadan haftalık enerji açığı üretilmez. Hesaplama otomatik tedavi/kalori önerisi veya kilo kaybı tahmini olarak sunulmaz.

`clinical-workbench-v2` örnek ortamında yedi günlük plan, klinik tarif ve hazır liste bulunur. Eski v1 ve günlük geliştirme veritabanı değiştirilmez. Pencere kapanışındaki metin alanı yaşam döngüsü için ayrı StatefulWidget ve regresyon testi kullanılmıştır.
