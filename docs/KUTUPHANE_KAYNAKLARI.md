# Besin ve hareket kaynakları

Geliştirici: Emre Küçükgöçer. Bu belge 28 Kasım 2026 tarihli yerel sürümün veri kökenini ve hesap kurallarını açıklar.

## Besin seçkisi

500 farklı kayıt, [USDA FoodData Central](https://fdc.nal.usda.gov/) SR Legacy April 2018 CSV arşivinden alınmıştır. FoodData Central kaynak sürümü 2019-04-01'dir; verinin indirilme tarihi güncel analiz tarihi olarak gösterilmez. FDC'nin [veri kullanım açıklaması](https://fdc.nal.usda.gov/api-guide/) CC0 kullanımını belirtir.

- [Resmî indirme sayfası](https://fdc.nal.usda.gov/download-datasets/)
- [Kullanılan arşiv](https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_csv_2018-04.zip)
- Arşivin SHA-256 özeti: `b80817294b8850530aaedf2e515c02593b1824f763a0ff356e5c2081643e6fd0`
- Depodaki dosya: `services/api/eftr/data/foods_tr_500.json`

Haşlanmış yumurta, tavuk göğsü, ton balığı, yoğurt, süt, bulgur, mercimek, nohut, fasulye, sebze, meyve ve kuruyemiş gibi temel gıdalar öncelikli seçilmiştir. Aynı gıdanın çiğ/pişmiş, süzülmüş veya tuz/şeker eklenmiş çeşitleri ayrı referans kayıtları olabilir. Türkçe başlık aramayı kolaylaştırır; asıl İngilizce tanım, FDC kimliği ve kaynak bağlantısı saklanır. ABD referanslarının Türkiye'deki bir marka veya yöresel yemekle aynı analiz olduğu ileri sürülmez.

[TürKomp veri kullanım koşulları](https://turkomp.tarimorman.gov.tr/useofdata) ticari uygulama kullanımı için ayrıca sözleşme gerektirir. Bu sürüm TürKomp verisi kopyalamaz; ücretli kullanım veya lisans alımı yapılmamıştır. Ticari/klinik yayından önce yerel besin kapsamı ve lisanslı Türkiye verisi seçimi ayrıca değerlendirilebilir.

## Birimler ve hesap

Referans değerler 100 g yenebilir kısım içindir. Enerji kcal; protein, toplam karbonhidrat, yağ ve lif gramdır. USDA toplam karbonhidratı lifi içerir; ayrıca lif eklenerek karbonhidrat toplamı büyütülmez. Kaynakta bilinmeyen değer `null` kalır. Bir öğündeki liflerden biri bilinmiyorsa lif toplamı da bilinmiyor gösterilir.

Öğüne girilen gram miktarıyla her besin değeri `kaynak değer × gram / 100` olarak ölçeklenir. Adet/dilim/kaşık gibi seçenekler yalnızca kaynakta gram karşılığı olan porsiyonlardan gelir. `US cup` Türkiye'deki su bardağı ölçüsü olarak adlandırılmaz. Gram miktarı her zaman görülebilir ve düzenlenebilir.

Örneğin USDA 173424 haşlanmış yumurtanın 100 gramı 155 kcal, 12,58 g protein, 1,12 g karbonhidrat, 10,61 g yağ ve 0 g liftir. Kaynakta büyük boy adet 50 g olduğundan bu porsiyon 77,5 kcal ve 6,29 g proteindir. Bu örnek kişiye beslenme önerisi değildir.

Uzman ürünü/tarifi, genel referans kataloğundan ayrı ve kliniğe özeldir. İsim, hazırlanış, toplam baz ağırlık ve o ağırlığa ait makrolar girilir; sunucu 100 grama çevirir. Enerji girilmezse 4 × protein + 4 × karbonhidrat + 9 × yağ yaklaşımı kullanılır ve yaklaşık hesap olarak etiketlenir. Lif/enerji için bilinmeyen alanlar ile gerçek 0 ayrılır. Uzman girdisi resmî laboratuvar verisi olarak sunulmaz.

## Haftalık enerji dengesi

Uzman günlük kilo koruma enerjisini kendisi belirleyebilir. İsteğe bağlı denklem [Mifflin–St Jeor çalışmasına](https://pubmed.ncbi.nlm.nih.gov/2305711/) dayanır. Uygulamadaki yuvarlanmış dinlenme enerjisi:

`10 × kilo + 6,25 × boy − 5 × yaş + katsayı`

Katsayı erkek denkleminde +5, kadın denkleminde −161'dir. Günlük kilo koruma tahmini, dinlenme enerjisinin uzmanın seçtiği aktivite çarpanıyla çarpımıdır. Yaş, denklem katsayısı ve aktivite isimden veya boy/kilodan tahmin edilmez. Kaynak çalışmanın yaş aralığı olan 19–78 kullanılır; uygun yetişkin, gebelik/emzirme bulunmaması ve klinik uygunluk uzman tarafından onaylanır. [NIDDK hesaplayıcısı](https://www.niddk.nih.gov/bwp) da enerji tahmininde yaş, cinsiyet ve aktivite bilgisi ister ve yetişkin kullanım sınırlarını açıklar. Uygulama NIDDK'nin dinamik modelini uygulamaz.

Yedi günlük her gün besin içermeli ve uzman tarafından tamamlanmış olarak işaretlenmelidir. O zaman `7 × günlük kilo koruma enerjisi − haftalık plan enerjisi` gösterilir. Negatif sonuç fazladır. Eksik gün sıfır enerji sayılmaz. Besin/miktar değişince ilgili günün tamamlandı işareti kaldırılır. Kilo kaybı kilogramına dönüştürme veya otomatik kalori hedefi yoktur. Planlanan alım ile hastanın gerçek tüketimi aynı şey değildir.

## Yeniden üretim

Arşivi depoya eklemeden `.local/sources/usda` altında indirin ve açın. Depo kökünden:

```powershell
services/api/.venv/Scripts/python.exe tools/import_food_catalog.py .local/sources/usda/sr-legacy-2018/FoodData_Central_sr_legacy_food_csv_2018-04 .local/sources/usda/sr-legacy-2018.zip
```

`tools/food_priority.tsv` sık kullanılan kaynak satırlarını, `tools/food_names.tsv` Türkçe arama köklerini içerir. İçe aktarıcı 500 farklı FDC kimliği, kaynak açıklaması, sayısal besin değerleri ve arşiv özetini JSON'a yazar. Kaynak arşivi ve çıkarılan CSV'ler `.local` ile Git dışında kalır.

## FTR hareketleri

İlk seçki boyun, omuz ve kalça/denge alanlarında 14 harekettir. İki pozisyonlu 2D çizimler uygulama kodunda özgün olarak çizilmiştir; üçüncü taraf tıbbi çizim kopyalanmamıştır. Bunlar şematik gösterimdir; tam anatomik model, klinik onaylı hareket atlası veya hastaya otomatik öneri değildir. Hareket tekniği ve hastaya uygunluk uzman tarafından değerlendirilir.

YouTube bağlantıları şu resmî NHS kaynaklarının bağlantılarından alınmıştır:

- [NHS Greater Glasgow and Clyde — Boyun](https://www.nhsggc.scot/hospitals-services/services-a-to-z/musculoskeletal-msk-physiotherapy/self-help-and-information-neck/)
- [NHS Greater Glasgow and Clyde — Omuz](https://www.nhsggc.scot/hospitals-services/services-a-to-z/musculoskeletal-msk-physiotherapy/msk-self-help-and-information-shoulder/)
- [NHS Greater Glasgow and Clyde — Kalça](https://www.nhsggc.scot/hospitals-services/services-a-to-z/musculoskeletal-msk-physiotherapy/self-help-and-information-hip/)
- [South West Burn Care Network — Boyun egzersizleri PDF](https://www.southwest-burncare-network.nhs.uk/_common/getdocument/295080)

Her hazır kaydın kimliği, kaynak sayfası ve video adresi `services/api/eftr/data/exercises.json` içindedir. Video indirilmiyor veya yeniden yayımlanmıyor; kullanıcı bağlantıya basınca dış tarayıcı açılır. Kaynak sayfalarındaki bağlantılar incelenmiştir; her videonun baştan sona oynatıldığı iddia edilmez. Silinen/bölgesel kısıtlanan video için uzman kendi geçerli YouTube bağlantısını girebilir. Sunucu yalnızca doğrulanmış YouTube adres biçimlerini kabul eder; genel URL veya benzer alan adları reddedilir.

Seçilen hareketin kaynak bilgileri programın sürümüne alınır. Sonraki düzenleme önceki sürümü değiştirmez. Mevcut klinik hareketleri ve yüklenen özel görsel/MP4 içeriği korunmuştur.
