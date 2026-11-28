# E-FTR Flutter istemcisi

Android, iOS ve Windows için ortak uygulama. Kurulum, test ve sınırlamalar depo kökündeki README içindedir.

- `lib/domain`: kayıtlar ve grafik serisi dönüşümleri.
- `lib/data`: HTTP, oturum başlıkları, yükleme ve yetkili medya erişimi.
- `lib/state`: hesap/klinik seçimi, yenileme ve yazma durumu.
- `lib/ui`: giriş, çalışma alanı, formlar, grafikler ve medya gösterimi.
- `test`: yerleşim ve veri davranışı kontrolleri.
- `integration_test`: Windows üzerinde örnek API ile gerçek uçtan uca kontroller.

Sunucu erişim yetkisini belirler. Davet kodu oturum anahtarı değildir. Hesap veya takip değiştiğinde eski isteğin sonucu yeni alana taşınmaz. Çıkışta ekran durumu ve resim önbelleği temizlenir. Oturum anahtarı kalıcı dosyaya yazılmaz.
