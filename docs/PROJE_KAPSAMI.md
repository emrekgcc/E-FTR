# E-FTR proje kapsamı

## Amaç

Hasta ile sağlık profesyoneli arasındaki mesajları, dosyaları ve takip bilgilerini aynı uygulamada tutmak. Hasta farklı uzmanlarla çalışırken her kliniğin verisinin ayrı kalmasını sağlamak. Sağlık profesyoneli; hekim, fizyoterapist, diyetisyen veya psikolog olabilir. İlk akışlar egzersiz ve ağrı takibi üzerinden geliştirilecektir.

## Kullanıcılar

- Hasta: Katıldığı klinikleri görür, kendi görüşmelerine mesaj ve dosya gönderir, atanan görevi tamamlar ve ağrı kaydı girer.
- Sağlık profesyoneli: Yetkili olduğu kliniğin hastalarını ve gruplarını yönetir, görev atar, mesaj gönderir ve gelişim kayıtlarını izler.
- Teknik yönetici: Teknik yapılandırma ve yetki işlemlerini yürütür. Bu rol kendiliğinden bütün sağlık kayıtlarına okuma izni vermez.

## Temel akışlar

1. Kullanıcı kimliğini doğrular ve kendi paneline ulaşır.
2. Hasta geçerli davet koduyla katılım isteği gönderir. Uzman onayladığında takip ilişkisi etkinleşir. Her klinik üyeliği ayrı kaydedilir.
3. Hasta ve yetkili uzman kendi görüşmelerinde mesaj veya dosya paylaşır.
4. Uzman hastaya veya tedavi grubuna açıklamalı görev atar.
5. Hasta uygulama durumunu bildirir. Uzmanın tanımladığı takip kapsamında 0-10 arasında ağrı şiddeti kaydı ve açıklama ekleyebilir. Boş bırakılan ağrı değeri sıfır sayılmaz.
6. Uzman tarihli kayıtları izler. Okunmamış mesajları ve yeni etkinlikleri hasta listesinde görür.
7. Eski kayıtların aktarımı, şema incelendikten sonra yedek ve tekrar çalıştırma güvenliğiyle ele alınır.

## Geliştirme sırası

1. İş kuralları, kullanıcı akışları, ekran taslakları ve kabul koşulları.
2. Onaylanan akışlara göre uygulama iskeleti, tema, gezinme ve örnek verilerle hasta/uzman ekranları.
3. Oturum, klinik üyeliği ve sunucu erişim kuralları.
4. Mesajlaşma, görev atama, tamamlama ve ağrı kaydı.
5. Dosya paylaşımı, gruplar ve gelişim grafiği.
6. Eski veri aktarımı, bağlantı hataları, güvenlik ve cihaz testleri.

Bir özellik hem arayüz akışı hem veri erişimi doğrulandığında tamamlandı olarak işaretlenecektir. Örnek veriyle hazırlanan arayüz, canlı Firebase entegrasyonu olarak gösterilmeyecektir.

## Kapsam dışında

Uygulama tanı koymaz, tedavi planı üretmez ve sağlık profesyonelinin kararını değiştirmez. Yapay zekâ destekli tıbbi öneri bu başlangıç kapsamına dahil değildir.

## 28 Kasım 2026 tarihinde netleşen ürün kararları

- Hedef platformlar Android, iOS ve Windows masaüstüdür. Aynı hesap, ortak yetkili kayıtlara farklı cihazlardan erişebilir.
- Kullanım özel klinik ve bağımsız uzman takibi içindir. İlk rol yapısı uzman ve hastadır. Hastane içi doktor-fizyoterapist görev paylaşımı başlangıç akışı değildir.
- Klinik ilk kurulumunu teknik yönetici yapar. Uzman davetle hesabını etkinleştirir ve kendi şifresini belirler. Hasta kendi hesabını oluşturur.
- Ortak ürün adı E-FTR'dir. Klinik adı, logo ve iletişim bilgileri yapılandırılabilir. Hasta ilgili uzmanı seçtiğinde o takibin bilgilerini görür.
- Hasta aynı hesapla farklı uzmanların kodlarını kullanabilir. Her ilişkide ayrıca uzman onayı gerekir. Bir ilişkiye ait mesaj, dosya, program ve uzman değerlendirmesi başka ilişkiye açılmaz.
- Hasta profilinde hazır avatar veya isteğe bağlı fotoğraf, boy ve kilo alanları bulunur. Teşhis/değerlendirme ilgili uzmanla takip kaydına aittir.
- Muayene ölçümleri tarihli kaydedilir. Ölçüm adı, değer, birim, bölge/yön, yöntem veya cihaz, kaydeden ve açıklama desteklenir. Aynı tanıma ve karşılaştırılabilir yönteme sahip ölçümler grafikle izlenir.
- Fizyoterapi ve diyetisyen takibi için alanına uygun ölçüm tanımları hazırlanır. Kesin klinik ölçüm listeleri alan uzmanıyla doğrulanacaktır.
- Egzersizler hazır kütüphaneden seçilebilir veya uzman kendi açıklama ve medyasını ekleyebilir. Set, tekrar, süre, gün ve hasta özelindeki açıklamalar atama sırasında düzenlenir.
- Beslenme planları da ürün kapsamındadır. Ayrıntılı plan düzenleme akışı sonraki analizde ele alınacaktır.
- Yeni kilo ve muayene kaydı geçmişin üzerine yazılmaz. Ölçüm olmayan zamanlar sıfır sayılmaz. Hastanın bildirdiği ağrı şiddeti, kaynağı ve bölgesiyle birlikte tutulur.

## Taslak aşamasındaki öneriler

- Uzmanın yeniden kullanabileceği program şablonları.
- Şablon güncellemelerinin önceki hasta atamalarını kendiliğinden değiştirmemesi ve atama sürümlerinin korunması.
- Hasta uygulama durumlarının tamamlandı, kısmen uygulandı ve uygulanamadı olarak kaydedilmesi.
- Hasta açıklamasının ve ağrı kaydının hangi program uygulamasına ait olduğunun tutulması.
- Detaylı akış ve kabul koşulları `ARAYUZ_AKISLARI.md` belgesindedir. Bu maddeler ekran taslağıyla birlikte gözden geçirilecektir.
