# Sesli ad kayıt rehberi

Cobi Paint'in sesli adlarını kendi sesinizle ya da bir seslendirmenle kaydetmek için. 5. bölümdeki
tablolar `tool/voice/README.md` tablolarının kopyasıdır; `python3 tool/voice/build_guide.py` onları
README'den yeniden yazar, elle düzeltilmez (son kopya 11 Aralık 2026). Kaynak her zaman README'dir.

## 1. Ne kaydediyoruz, neden insan sesi

Uygulama okuma bilmeyen çocuğa dokunduğu şeyin adını söyler: ana ekranda kart adı ("Hayvanlar"),
boyama ekranında renk ve araç adı ("Kırmızı", "Silgi"), ebeveyn kapısında tek cümle. Kurul kararı:
cihazın konuşma motoru (TTS) kullanılmaz, ses insan sesiyle kaydedilir. Gerekçe: her cihazda aynı ses,
sıcak ton, lisansı temiz kayıt. Klip yoksa uygulama susar; kayıtlar olmadan da çalışır.

Tek istisna, bitmiş sayfanın İngilizce kelimesidir (sahip kararı, 10 Aralık 2026): kaydı yoksa cihazın
çevrimdışı İngilizce sesi okur. 9. bölüme bakın.

Bugünkü liste 59 anahtar: ana listede 49, Manzara modunda 10 (`scene` ve 9
kelime). `undo` şimdilik kaydedilmez (kodda çağrılmıyor); kalan 58 anahtar iki dilde okunur,
toplam 116 kayıt.

## 2. Ortam ve cihaz

- Sessiz, yumuşak eşyalı bir oda: perde, halı, koltuk, yatak. Yankılı mutfak ve banyo olmaz. Buzdolabı,
  klima ve bilgisayar fanı duyuluyorsa kapat; pencereyi kapat.
- Telefonla: iPhone Sesli Notlar, Ayarlar > Sesli Notlar > Ses Kalitesi > Kayıpsız. Bilgisayarla: USB
  mikrofon, 44,1 ya da 48 kHz, WAV. Kulaklık mikrofonu ve dizüstü mikrofonu olmaz.
- Mikrofona 15–20 cm; her klipte aynı mesafe ve aynı açı. P, B, T ile başlayan kelimelerde ("Pembe",
  "Boya", "Pastel") ağzı mikrofonun hafif yanına çevir; pop filtresi varsa kullan.
- Kayıt seviyesi: en yüksek sesli klipte gösterge kırmızıya çıkmasın; tepe −12 ile −6 dBFS arası iyi.
  Betik seviyeyi −16 LUFS'a eşitler ama kırpılmış (çatlayan) sesi düzeltemez.
- Önce 5 saniye oda sessizliği kaydedip kulaklıkla dinle: uğultu duyuluyorsa kaynağını bul, sonra başla.

## 3. Okuma tarzı

- Sakin, sıcak, biraz yavaş. Çocuğa seslenir: "Kırmızı!" Gülümseyerek oku; gülümseme sese geçer.
- Kısa ünlem; bağırma yok, soru tonu yok.
- Her klipte aynı enerji. Listenin ortasında ve sonunda `color_0`'ı yeniden okuyup ilk kayıtla
  karşılaştır; fark varsa o enerjiye dön.
- Her klibi arka arkaya 2–3 kez oku, en iyisini bırak. Takıldıysan dur, nefes al, baştan oku: kenar
  sessizliğini betik kırpar, kayıtta sessiz pay bırakmak sorun değil.
- Tek kelimeler tek nefeste. `gate` cümlesi doğal tempoda; kelimeler arasında kısa duraklama olabilir,
  betik klibin içindeki duraklamayı kesmez.
- Tüm listeyi tek oturumda bitirmeye çalış; ara verdiysen aynı yerde, aynı mesafede devam et.
- Çocuk sesi kaydedilmez; ses bir yetişkine aittir.

## 4. Adlandırma ve dosya düzeni

- Her klip ayrı dosya: `tool/voice/raw/tr/<anahtar>.m4a`, İngilizce için `tool/voice/raw/en/`.
  Anahtar aşağıdaki tablodaki addır, küçük harf, birebir: `category_animals`, `color_10`, `word_sun`.
  Uzantı m4a, wav, aiff, mp3, caf ya da flac olabilir; bir anahtar için tek dosya.
- Sesli Notlar'da her kaydı anahtar adıyla yeniden adlandır; AirDrop ya da Dosyalar ile Mac'e aktar.
- Tek uzun kayıt aldıysan: Audacity'de aç, Analyze > Label Sounds ile parçaları işaretle, etiketleri
  anahtar adıyla değiştir, File > Export > Export Multiple ile WAV olarak `raw/tr/` içine yaz. Kesimi
  geniş bırak; kenar sessizliğini betik kırpar.
- `tool/voice/raw/` depoya girmez (`.gitignore`); ham kayıtları ayrıca yedekle.

## 5. Kayıt sırası

Tablo README'nin iki tablosudur; numara kayıt sırasıdır. "Türkçe" sütunu `raw/tr/`, "English" sütunu
`raw/en/` kaydının metnidir; metin tablodaki gibi okunur, kelime eklenmez.

- `gate` cümlesinde rakam yoktur ve rakam okunmaz: kapı ekranı çarpım sorar, ses asla sayı söylemez.
- (*) işaretli anahtar (`undo`) tabloda kalır ama şimdilik kaydedilmez: kodda çağrılmıyor.
- `color_9`–`color_17` yalnız Büyük modda duyulur; yine de kaydedilir.
- Manzara kelimelerinde (`word_*`) Türkçe uygulama önce Türkçe kelimeyi, yarım saniye sonra İngilizce
  kelimeyi çalar; ikisi ayrı dosyadır. Türkçe klipte yalnız Türkçe kelime okunur ("Çiçek!").

### 5a. Ana liste

<!-- BEGIN README TABLE main -->
| # | Anahtar | Türkçe | English |
|---|---|---|---|
| 1 | `gate` | Burayı bir büyüğün açması gerekiyor. | Ask a grown-up to open this. |
| 2 | `draw` | Çiz! | Draw! |
| 3 | `artworks` | Resimlerim | My pictures |
| 4 | `words` | Kelimelerim | My words |
| 5 | `category_animals` | Hayvanlar | Animals |
| 6 | `category_plants` | Bitkiler | Plants |
| 7 | `category_food` | Yiyecekler | Food |
| 8 | `category_vehicles` | Araçlar | Vehicles |
| 9 | `category_nature` | Doğa | Nature |
| 10 | `category_things` | Eşyalar | Things |
| 11 | `category_space` | Uzay | Space |
| 12 | `category_music` | Müzik | Music |
| 13 | `category_clothes` | Giysiler | Clothes |
| 14 | `category_celebrations` | Kutlamalar | Celebrations |
| 15 | `category_house` | Ev | At Home |
| 16 | `category_numbers` | Sayılar ve şekiller | Numbers & Shapes |
| 17 | `category_body` | Vücut | Body |
| 18 | `category_places` | Yerler | Places |
| 19 | `color_0` | Kırmızı | Red |
| 20 | `color_1` | Turuncu | Orange |
| 21 | `color_2` | Sarı | Yellow |
| 22 | `color_3` | Yeşil | Green |
| 23 | `color_4` | Mavi | Blue |
| 24 | `color_5` | Mor | Purple |
| 25 | `color_6` | Pembe | Pink |
| 26 | `color_7` | Kahverengi | Brown |
| 27 | `color_8` | Siyah | Black |
| 28 | `color_9` | Açık mavi | Light blue |
| 29 | `color_10` | Açık yeşil | Light green |
| 30 | `color_11` | Şeftali | Peach |
| 31 | `color_12` | Açık sarı | Light yellow |
| 32 | `color_13` | Lacivert | Navy |
| 33 | `color_14` | Koyu yeşil | Dark green |
| 34 | `color_15` | Gri | Grey |
| 35 | `color_16` | Karamel | Caramel |
| 36 | `color_17` | Kakao | Cocoa |
| 37 | `eraser` | Silgi | Eraser |
| 38 | `fill` | Boya | Paint |
| 39 | `fill_dots` | Benekli | Dots |
| 40 | `fill_stripes` | Çizgili | Stripes |
| 41 | `brush` | Fırça | Brush |
| 42 | `mirror` | Ayna | Mirror |
| 43 | `sticker` | Çıkartma | Sticker |
| 44 | `rainbow` | Gökkuşağı | Rainbow |
| 45 | `crayon` | Pastel | Crayon |
| 46 | `spray` | Sprey | Spray |
| 47 | `glitter` | Sim | Glitter |
| 48 | `neon` | Neon | Neon |
| 49 | `undo` (*) | Geri al | Undo |
<!-- END README TABLE main -->

### 5b. Manzara kelimeleri

<!-- BEGIN README TABLE scene -->
| # | Anahtar | Türkçe | English |
|---|---|---|---|
| 50 | `scene` | Manzara! | Scene! |
| 51 | `word_sun` | Güneş | sun |
| 52 | `word_house` | Ev | house |
| 53 | `word_tree` | Ağaç | tree |
| 54 | `word_flower` | Çiçek | flower |
| 55 | `word_cloud` | Bulut | cloud |
| 56 | `word_bird` | Kuş | bird |
| 57 | `word_sky` | Gökyüzü | sky |
| 58 | `word_grass` | Çimen | grass |
| 59 | `word_river` | Nehir | river |
<!-- END README TABLE scene -->

## 6. İngilizce klipler

- Kural: iki dili de aynı seslendirmen okur. Bu kişi İngilizceyi anadili düzeyinde ya da ona yakın
  konuşmalı; ABD İngilizcesi.
- Türkçe seslendirmen bu düzeyde değilse README'nin tek istisnası uygulanır: Manzara kelimelerini
  (`word_*`) anadili İngilizce ya da o düzeyde biri okur.
- Tek kelime, artikelsiz: "Sun!", "Red!"; "the sun" ya da "a red" değil. Çocuğa seslenir, aynı sıcak ton.
- Manzara kelimelerinin telaffuzunu bir İngilizce öğretmeni ya da anadili İngilizce biri dinleyip onaylar;
  onay olmadan klip pakete girmez.

## 7. Yazılı hak devri

Seslendirmen sizden başka biriyse kayıttan önce tek paragraflık yazılı devir alın; e-posta yeter, imzalı
PDF daha iyidir. Örnek paragraf:

> Ben [ad soyad], [tarih] tarihinde Cobi Paint uygulaması için yaptığım Türkçe ve İngilizce ses
> kayıtlarının tüm kullanım haklarını, süre ve ülke sınırı olmaksızın, uygulamanın bugünkü ve gelecek
> sürümlerinde, mağaza tanıtımlarında ve bunlardan türetilen işlerde kullanılmak üzere [sahibin adı]
> adına [bedelsiz / ... TL karşılığında] devrettiğimi; kayıtların kırpılmasına, seviyesinin
> eşitlenmesine ve biçim dönüştürülmesine itirazım olmadığını; bunun için ayrıca ücret ya da isim
> belirtilmesi istemeyeceğimi kabul ederim.

Bu metin hukuki görüş değildir. Ücretli seslendirmen ya da şirketleşme durumunda bir avukata gösterin.
Kendi sesinizle kaydediyorsanız devir gerekmez; kayıt tarihini bu dosyaya not düşmek yeter.

## 8. İşleme

Komutlar depo kökünden çalışır. ffmpeg yoksa `brew install ffmpeg`.

1. Ham dosyalar yerinde: `tool/voice/raw/tr/*.m4a` ve `tool/voice/raw/en/*.m4a`.
2. `python3 tool/voice/process_clips.py`: kenar sessizliğini kırpar, −16 LUFS'a eşitler, başa ve sona
   50 ms sessizlik koyar, `assets/voice/<dil>/<anahtar>.mp3` yazar. `WARNING` satırlarını oku: 0,5–1,5 sn
   dışı süre (`gate` ve `scene` için 3 sn) hata değildir ama yeniden kayıt gerektirebilir. Tek klip için
   `--only fill,draw --lang tr`.
3. `python3 tool/voice/process_clips.py --check`: eksik ve fazla klip, biçim, süre. Eksik varsa çıkış
   kodu 1.
4. `python3 tool/voice/process_clips.py --pubspec`: `pubspec.yaml` dosyasına `- assets/voice/tr/` ve
   `- assets/voice/en/` satırlarını ekler, yalnız dolu klasörler için; ikinci çalıştırma bir şey değiştirmez.
5. `flutter test test/voice_clips_test.dart` yeşil olmalı: kod, README ve klipler aynı listeyi anlatıyor.
6. `flutter run` ile cihazda dene. Ebeveyn alanındaki "Sesli adlar" anahtarı yalnız klipler paketteyken
   görünür; açıkken ana ekranda bir karta, boyama ekranında bir renge ve silgiye dokun, kapıyı aç.
   VoiceOver açıkken uygulama susmalı. Ses seviyesini bir efekt sesiyle (dokunma tıkı) karşılaştır.

## 9. İkinci aşama: kelime şeridinin İngilizce kelimeleri

Yalnız İngilizce, 544 ayrı kelime, anahtar `word_<kelime>` (ör. `word_ice_cream`), metin
`tool/pages/catalog.json` içindeki `nameEn`. Kayıt gelene kadar cihazın çevrimdışı İngilizce sesi okur,
bu yüzden acil değildir. Önce cihaz sesinin yanlış okuyabileceği kelimeler kaydedilir (Desert,
Piñata, T-Rex, Yo-yo). O aşamada bu rehbere ayrı bir tablo eklenir ve aynı betik işler.
