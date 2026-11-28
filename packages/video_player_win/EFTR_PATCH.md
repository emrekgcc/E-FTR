# E-FTR Windows HTTP düzeltmesi

Kaynak: video_player_win 3.3.2, https://github.com/jakky1/video_player_win
Lisans: Bu klasördeki LICENSE, BSD-3-Clause. Özgün telif bildirimi korunmuştur.

E-FTR değişikliği yalnızca windows/my_http_bytestream.cpp içindedir:

- WinHttpConnect, URL_COMPONENTS.nPort değerini kullanır.
- WINHTTP_FLAG_SECURE yalnızca URL şeması HTTPS olduğunda kullanılır.

Özgün kod, Authorization başlığı kullanılan video akışlarında her adresi HTTPS/443'e yönlendiriyordu. Yerel HTTP ve özel portlu HTTPS bu nedenle açılamıyordu. Sertifika doğrulaması gevşetilmez; oturum başlığı ve sunucu yetkisi korunur. Pub önbelleği değiştirilmemiştir. Uygun bir üst sürüm bu düzeltmeyi içerdiğinde yerel paket kaldırılabilir. Doğrulama integration_test/media_test.dart ile yapılır.
