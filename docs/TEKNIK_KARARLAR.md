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
