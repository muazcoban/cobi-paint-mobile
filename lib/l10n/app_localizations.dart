import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('tr'),
  ];

  /// Home screen title
  ///
  /// In tr, this message translates to:
  /// **'Ana Sayfa'**
  String get home;

  /// Categories title
  ///
  /// In tr, this message translates to:
  /// **'Kategoriler'**
  String get categories;

  /// My artworks title
  ///
  /// In tr, this message translates to:
  /// **'Eserlerim'**
  String get myArtworks;

  /// Settings title
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar'**
  String get settings;

  /// Animals category
  ///
  /// In tr, this message translates to:
  /// **'Hayvanlar'**
  String get animals;

  /// Plants category
  ///
  /// In tr, this message translates to:
  /// **'Bitkiler'**
  String get plants;

  /// Vehicles category
  ///
  /// In tr, this message translates to:
  /// **'Araçlar'**
  String get vehicles;

  /// Characters category
  ///
  /// In tr, this message translates to:
  /// **'Karakterler'**
  String get characters;

  /// Nature category
  ///
  /// In tr, this message translates to:
  /// **'Doğa'**
  String get nature;

  /// No description provided for @things.
  ///
  /// In tr, this message translates to:
  /// **'Eşyalar'**
  String get things;

  /// Space category: planets, moons, stars, a flying saucer
  ///
  /// In tr, this message translates to:
  /// **'Uzay'**
  String get space;

  /// Music category: instruments, notes, a microphone
  ///
  /// In tr, this message translates to:
  /// **'Müzik'**
  String get music;

  /// Clothes category: things a child wears, hats, shoes and bags included
  ///
  /// In tr, this message translates to:
  /// **'Giysiler'**
  String get clothes;

  /// Home screen card: winter, new year and other celebration pages
  ///
  /// In tr, this message translates to:
  /// **'Kutlamalar'**
  String get celebrations;

  /// Home screen card: things at home (bed, door, spoon, toothbrush, a hammer). The card's English name is At Home; not the Home button, which is the key home
  ///
  /// In tr, this message translates to:
  /// **'Ev'**
  String get house;

  /// Home screen card: the numbers zero to ten and shapes (circle, square, triangle)
  ///
  /// In tr, this message translates to:
  /// **'Sayılar ve şekiller'**
  String get numbers;

  /// Home screen card: parts of the body (ear, nose, mouth, tooth, foot)
  ///
  /// In tr, this message translates to:
  /// **'Vücut'**
  String get body;

  /// Home screen card: buildings and places in a town (hut, bridge, hospital, shop)
  ///
  /// In tr, this message translates to:
  /// **'Yerler'**
  String get places;

  /// No description provided for @pageLevel.
  ///
  /// In tr, this message translates to:
  /// **'Sayfa zorluğu'**
  String get pageLevel;

  /// No description provided for @pageLevelDesc.
  ///
  /// In tr, this message translates to:
  /// **'Çocuk birkaç sayfa boyadıkça daha zor sayfalar öne gelir. Seviyeler hiçbir sayfayı kilitlemez.'**
  String get pageLevelDesc;

  /// No description provided for @levelAuto.
  ///
  /// In tr, this message translates to:
  /// **'Otomatik'**
  String get levelAuto;

  /// No description provided for @level1.
  ///
  /// In tr, this message translates to:
  /// **'Büyük alanlar'**
  String get level1;

  /// No description provided for @level2.
  ///
  /// In tr, this message translates to:
  /// **'Daha çok alan'**
  String get level2;

  /// No description provided for @level3.
  ///
  /// In tr, this message translates to:
  /// **'İnce ayrıntı'**
  String get level3;

  /// No description provided for @fullVersion.
  ///
  /// In tr, this message translates to:
  /// **'Tam Sürüm'**
  String get fullVersion;

  /// No description provided for @fullVersionShort.
  ///
  /// In tr, this message translates to:
  /// **'Bütün sayfaları aç'**
  String get fullVersionShort;

  /// Full Version screen; count is the number of bundled coloring pages, read from the app
  ///
  /// In tr, this message translates to:
  /// **'Ücretsiz sürümde her kategoriden 8 sayfa var. Tam Sürüm, {count} sayfanın hepsini bir kez ödemeyle sonsuza kadar açar. Abonelik yoktur. Çocuğunuzun boyadığı resimler her durumda Eserlerim\'de kalır.'**
  String fullVersionDesc(int count);

  /// No description provided for @buy.
  ///
  /// In tr, this message translates to:
  /// **'Satın al'**
  String get buy;

  /// No description provided for @restorePurchases.
  ///
  /// In tr, this message translates to:
  /// **'Satın alımları geri yükle'**
  String get restorePurchases;

  /// No description provided for @familySharingNote.
  ///
  /// In tr, this message translates to:
  /// **'Aile Paylaşımı ile en fazla 5 aile üyesiyle paylaşılır.'**
  String get familySharingNote;

  /// No description provided for @storeUnavailable.
  ///
  /// In tr, this message translates to:
  /// **'Mağazaya şu an ulaşılamıyor.'**
  String get storeUnavailable;

  /// No description provided for @tryAgain.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get tryAgain;

  /// No description provided for @fullVersionOwned.
  ///
  /// In tr, this message translates to:
  /// **'Tam Sürüm açık. Teşekkürler!'**
  String get fullVersionOwned;

  /// No description provided for @purchasePending.
  ///
  /// In tr, this message translates to:
  /// **'Satın alma onay bekliyor. Onay gelince sayfalar açılır.'**
  String get purchasePending;

  /// No description provided for @rainbowBrush.
  ///
  /// In tr, this message translates to:
  /// **'Gökkuşağı fırçası'**
  String get rainbowBrush;

  /// No description provided for @crayon.
  ///
  /// In tr, this message translates to:
  /// **'Pastel boya'**
  String get crayon;

  /// The brush button while it sprays a cloud of dots; spray paint, not a spray bottle
  ///
  /// In tr, this message translates to:
  /// **'Sprey boya'**
  String get sprayBrush;

  /// The brush button while it leaves a sparkling band, like glitter glue
  ///
  /// In tr, this message translates to:
  /// **'Simli fırça'**
  String get glitterBrush;

  /// The brush button while it draws a glowing line (Büyük mode only)
  ///
  /// In tr, this message translates to:
  /// **'Neon kalem'**
  String get neonBrush;

  /// Mirror button on the free drawing page while the mirror is off; the next three are its on states
  ///
  /// In tr, this message translates to:
  /// **'Ayna kapalı'**
  String get mirrorOff;

  /// No description provided for @mirror2.
  ///
  /// In tr, this message translates to:
  /// **'İki yönlü ayna'**
  String get mirror2;

  /// No description provided for @mirror4.
  ///
  /// In tr, this message translates to:
  /// **'Dört yönlü ayna'**
  String get mirror4;

  /// No description provided for @mirror6.
  ///
  /// In tr, this message translates to:
  /// **'Altı yönlü ayna'**
  String get mirror6;

  /// The brush button while it stamps stickers; VoiceOver adds the next sticker's name
  ///
  /// In tr, this message translates to:
  /// **'Çıkartma'**
  String get sticker;

  /// No description provided for @licenses.
  ///
  /// In tr, this message translates to:
  /// **'Lisanslar'**
  String get licenses;

  /// Home card that opens a blank page for free drawing
  ///
  /// In tr, this message translates to:
  /// **'Çiz'**
  String get freeDraw;

  /// Food category
  ///
  /// In tr, this message translates to:
  /// **'Yiyecekler'**
  String get food;

  /// Save button
  ///
  /// In tr, this message translates to:
  /// **'Kaydet'**
  String get save;

  /// Share button
  ///
  /// In tr, this message translates to:
  /// **'Paylaş'**
  String get share;

  /// Undo button
  ///
  /// In tr, this message translates to:
  /// **'Geri Al'**
  String get undo;

  /// Redo button
  ///
  /// In tr, this message translates to:
  /// **'İleri Al'**
  String get redo;

  /// Clear button
  ///
  /// In tr, this message translates to:
  /// **'Temizle'**
  String get clear;

  /// Fill tool
  ///
  /// In tr, this message translates to:
  /// **'Doldur'**
  String get fill;

  /// VoiceOver name of the bucket in its dots state
  ///
  /// In tr, this message translates to:
  /// **'Doldur: benekli'**
  String get fillDots;

  /// VoiceOver name of the bucket in its stripes state
  ///
  /// In tr, this message translates to:
  /// **'Doldur: çizgili'**
  String get fillStripes;

  /// VoiceOver name of the bucket in its rainbow state
  ///
  /// In tr, this message translates to:
  /// **'Doldur: gökkuşağı'**
  String get fillRainbow;

  /// VoiceOver announcement when every area of a page has paint; never drawn on screen
  ///
  /// In tr, this message translates to:
  /// **'Resim bitti'**
  String get pageFinished;

  /// Eraser tool
  ///
  /// In tr, this message translates to:
  /// **'Silgi'**
  String get eraser;

  /// Selected label
  ///
  /// In tr, this message translates to:
  /// **'Seçili'**
  String get selected;

  /// Cancel button
  ///
  /// In tr, this message translates to:
  /// **'İptal'**
  String get cancel;

  /// Select button
  ///
  /// In tr, this message translates to:
  /// **'Seç'**
  String get select;

  /// Share error
  ///
  /// In tr, this message translates to:
  /// **'Paylaşma hatası'**
  String get shareError;

  /// Language setting
  ///
  /// In tr, this message translates to:
  /// **'Dil'**
  String get language;

  /// Turkish language
  ///
  /// In tr, this message translates to:
  /// **'Türkçe'**
  String get turkish;

  /// English language
  ///
  /// In tr, this message translates to:
  /// **'İngilizce'**
  String get english;

  /// Sound effects setting
  ///
  /// In tr, this message translates to:
  /// **'Ses Efektleri'**
  String get soundEffects;

  /// No description provided for @themeCoral.
  ///
  /// In tr, this message translates to:
  /// **'Mercan'**
  String get themeCoral;

  /// No description provided for @themeOcean.
  ///
  /// In tr, this message translates to:
  /// **'Okyanus'**
  String get themeOcean;

  /// No description provided for @themeForest.
  ///
  /// In tr, this message translates to:
  /// **'Orman'**
  String get themeForest;

  /// No description provided for @themeSunset.
  ///
  /// In tr, this message translates to:
  /// **'Gün Batımı'**
  String get themeSunset;

  /// Text that goes with a shared artwork
  ///
  /// In tr, this message translates to:
  /// **'Cobi Paint ile boyadım! 🎨'**
  String get shareText;

  /// Parents area switch for haptic feedback
  ///
  /// In tr, this message translates to:
  /// **'Titreşim'**
  String get haptics;

  /// Parents area switch for spoken category and colour names
  ///
  /// In tr, this message translates to:
  /// **'Sesli adlar'**
  String get voiceNames;

  /// No description provided for @shareBlankPage.
  ///
  /// In tr, this message translates to:
  /// **'Boş sayfayı paylaş'**
  String get shareBlankPage;

  /// Grown-up sheet in My Artworks, Android only: saves the picture to the device gallery
  ///
  /// In tr, this message translates to:
  /// **'Galeriye kaydet'**
  String get saveToGallery;

  /// No description provided for @savedToGallery.
  ///
  /// In tr, this message translates to:
  /// **'Galeriye kaydedildi'**
  String get savedToGallery;

  /// No description provided for @saveError.
  ///
  /// In tr, this message translates to:
  /// **'Kaydedilemedi'**
  String get saveError;

  /// Grown-up sheet in My Artworks, Android only: opens the system print dialog with the picture
  ///
  /// In tr, this message translates to:
  /// **'Yazdır'**
  String get printPicture;

  /// Grown-up sheet in My Artworks, Android only: prints the uncoloured line art to colour on paper
  ///
  /// In tr, this message translates to:
  /// **'Boş sayfayı yazdır'**
  String get printBlankPage;

  /// No description provided for @printError.
  ///
  /// In tr, this message translates to:
  /// **'Yazdırılamadı'**
  String get printError;

  /// Privacy policy button
  ///
  /// In tr, this message translates to:
  /// **'Gizlilik Politikası'**
  String get privacyPolicy;

  /// About button
  ///
  /// In tr, this message translates to:
  /// **'Hakkında'**
  String get about;

  /// Start coloring button
  ///
  /// In tr, this message translates to:
  /// **'Boyamaya Başla'**
  String get startColoring;

  /// Delete button
  ///
  /// In tr, this message translates to:
  /// **'Sil'**
  String get delete;

  /// No description provided for @paintAgain.
  ///
  /// In tr, this message translates to:
  /// **'Bu sayfayı baştan boya'**
  String get paintAgain;

  /// No description provided for @paintAgainHint.
  ///
  /// In tr, this message translates to:
  /// **'Eski resim burada kalır'**
  String get paintAgainHint;

  /// Delete confirmation title
  ///
  /// In tr, this message translates to:
  /// **'Eseri Sil'**
  String get deleteConfirmTitle;

  /// Delete confirmation message
  ///
  /// In tr, this message translates to:
  /// **'Bu eseri silmek istediğinize emin misiniz?'**
  String get deleteConfirmMessage;

  /// Contact us button
  ///
  /// In tr, this message translates to:
  /// **'Bize Ulaşın'**
  String get contactUs;

  /// Parents area row that opens the app's store page to leave a rating; behind the gate
  ///
  /// In tr, this message translates to:
  /// **'Uygulamaya puan ver'**
  String get rateApp;

  /// Subtitle of the rate row: it leaves the app for the App Store or Google Play
  ///
  /// In tr, this message translates to:
  /// **'Uygulama mağazasında açılır'**
  String get rateAppHint;

  /// No description provided for @marker.
  ///
  /// In tr, this message translates to:
  /// **'Keçeli kalem'**
  String get marker;

  /// No description provided for @brushSize.
  ///
  /// In tr, this message translates to:
  /// **'Fırça boyutu'**
  String get brushSize;

  /// No description provided for @importedPages.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğraflarım'**
  String get importedPages;

  /// No description provided for @gateTitle.
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn kontrolü'**
  String get gateTitle;

  /// No description provided for @gateInstruction.
  ///
  /// In tr, this message translates to:
  /// **'Devam etmek için sonucu yaz:'**
  String get gateInstruction;

  /// No description provided for @parentsArea.
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn alanı'**
  String get parentsArea;

  /// No description provided for @parentsHint.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar burada. Paylaşmak, yazdırmak, baştan boyamak ve silmek için Eserlerim\'de bir resmi basılı tutun.'**
  String get parentsHint;

  /// No description provided for @ageMode.
  ///
  /// In tr, this message translates to:
  /// **'Mod'**
  String get ageMode;

  /// No description provided for @ageModeLittle.
  ///
  /// In tr, this message translates to:
  /// **'Minik (3–5 yaş)'**
  String get ageModeLittle;

  /// No description provided for @ageModeLittleDesc.
  ///
  /// In tr, this message translates to:
  /// **'Kocaman düğmeler, 9 renk, yakınlaştırma yok. Kalem çizginin dışına taşmaz.'**
  String get ageModeLittleDesc;

  /// No description provided for @ageModeBig.
  ///
  /// In tr, this message translates to:
  /// **'Büyük (6+ yaş)'**
  String get ageModeBig;

  /// No description provided for @ageModeBigDesc.
  ///
  /// In tr, this message translates to:
  /// **'18 renk, iki parmakla yakınlaştırma, fırça boyutları, ileri al.'**
  String get ageModeBigDesc;

  /// No description provided for @coloringSection.
  ///
  /// In tr, this message translates to:
  /// **'Boyama'**
  String get coloringSection;

  /// No description provided for @autoComplete.
  ///
  /// In tr, this message translates to:
  /// **'Fırçayla boyarken küçük boşlukları tamamla'**
  String get autoComplete;

  /// No description provided for @autoCompleteDesc.
  ///
  /// In tr, this message translates to:
  /// **'Keçeli kalemle bir alanın neredeyse tamamı tek renkle boyanınca kalan küçük beyaz köşeler aynı renkle dolar. İnce motor alıştırması için kapatabilirsiniz.'**
  String get autoCompleteDesc;

  /// No description provided for @soundVolume.
  ///
  /// In tr, this message translates to:
  /// **'Ses seviyesi'**
  String get soundVolume;

  /// No description provided for @theme.
  ///
  /// In tr, this message translates to:
  /// **'Tema'**
  String get theme;

  /// No description provided for @privacyPolicyText.
  ///
  /// In tr, this message translates to:
  /// **'Cobi Paint hiçbir kişisel veri toplamaz.\n\n• Hesap, reklam, analiz aracı ve internet bağlantısı yoktur.\n• Çocuğunuzun boyadığı resimler yalnız bu cihazda saklanır ve hiçbir sunucuya gönderilmez. Bitirilen resimlerin İngilizce kelimeleri, her kelimenin en son duyulduğu gün ve kaç kez geri geldiği de öyle; bir kelime bunlarla birkaç gün sonra yeniden gelir. Cihazınız uygulamaları yedekliyorsa sistem bunları sizin kendi yedeğinize ekleyebilir; bize hiçbir zaman gelmez.\n• Bir resim yalnız siz ebeveyn kontrolünü geçip paylaşmayı seçtiğinizde, sistemin paylaşım menüsüyle ve sizin seçtiğiniz uygulamaya gönderilir.\n• Android\'de yazdırma ve galeriye kaydetme de ebeveyn kontrolünün arkasındadır: yazdırma sistemin yazdırma penceresinden geçer, kayıt yalnız bu cihazın galerisine yapılır.\n• Kayıtlı bir resmi Eserlerim\'de basılı tutup ebeveyn kontrolünü geçerek silebilirsiniz. Uygulamayı silmek bütün resimleri ve kelimeleri siler.\n\nSorularınız için: cobipaint@gmail.com'**
  String get privacyPolicyText;

  /// No description provided for @privacyPolicyPurchase.
  ///
  /// In tr, this message translates to:
  /// **'Tam Sürüm tek seferlik bir satın almadır, abonelik değildir. Ödemeyi Apple ya da Google alır; uygulama ödeme bilgisini görmez ve hiçbir veri toplamaz.'**
  String get privacyPolicyPurchase;

  /// No description provided for @guidedAccessTitle.
  ///
  /// In tr, this message translates to:
  /// **'Çocuk uygulamada kalsın'**
  String get guidedAccessTitle;

  /// No description provided for @guidedAccessText.
  ///
  /// In tr, this message translates to:
  /// **'iPhone ve iPad\'de Rehberli Erişim\'i kullanabilirsiniz: Ayarlar > Erişilebilirlik > Rehberli Erişim\'i açın, sonra uygulama açıkken yan düğmeye (Ana Ekran düğmeli cihazlarda Ana Ekran düğmesine) üç kez basın. Android\'de Ayarlar > Güvenlik > Uygulama sabitleme\'yi kullanın.'**
  String get guidedAccessText;

  /// No description provided for @colorNames.
  ///
  /// In tr, this message translates to:
  /// **'kırmızı,turuncu,sarı,yeşil,mavi,mor,pembe,kahverengi,siyah,açık mavi,açık yeşil,şeftali,açık sarı,lacivert,koyu yeşil,gri,karamel,kakao'**
  String get colorNames;

  /// No description provided for @canvasLabel.
  ///
  /// In tr, this message translates to:
  /// **'Boyama sayfası'**
  String get canvasLabel;

  /// Home card of the scene mode: put pieces (sun, house, tree) in a garden and colour them. Only in builds with COBI_SCENE.
  ///
  /// In tr, this message translates to:
  /// **'Manzara'**
  String get scene;

  /// Screen reader label of the scene canvas
  ///
  /// In tr, this message translates to:
  /// **'Manzara: parçaları resme koy'**
  String get sceneLabel;

  /// Screen and home card with the English words of finished pictures
  ///
  /// In tr, this message translates to:
  /// **'Kelimelerim'**
  String get myWords;

  /// Screen reader hint of the word strip: a tap says the English word again
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dinle'**
  String get listenAgain;

  /// No description provided for @wordCard.
  ///
  /// In tr, this message translates to:
  /// **'İngilizce kelime kartı'**
  String get wordCard;

  /// No description provided for @wordCardDesc.
  ///
  /// In tr, this message translates to:
  /// **'Bir resim bitince adı İngilizce olarak iri harflerle, altında Türkçesiyle görünür. Cihazda yüklü bir İngilizce ses varsa kelime internet olmadan okunur. Kelimeler Kelimelerim\'de durur.'**
  String get wordCardDesc;

  /// Screen reader announcement when the word card appears
  ///
  /// In tr, this message translates to:
  /// **'İngilizcesi: {word}'**
  String wordInEnglish(String word);

  /// Screen reader label of the ear button in My Words: says one of the words, the child looks for its picture
  ///
  /// In tr, this message translates to:
  /// **'Bir kelime dinle'**
  String get hearAWord;

  /// Screen reader hint of the ear button in My Words while a word waits to be found (Big age mode, after the first press): a second press rings the word's picture
  ///
  /// In tr, this message translates to:
  /// **'Resmini görmek için yine basın.'**
  String get hearAWordWaiting;

  /// Parents area: title of the list of English words of the pictures the child finished, to say together
  ///
  /// In tr, this message translates to:
  /// **'Birlikte tekrar'**
  String get sayTogether;

  /// Parents area: subtitle of the Say Together row
  ///
  /// In tr, this message translates to:
  /// **'Çocuğunuzun bitirdiği resimlerin İngilizce adları'**
  String get sayTogetherDesc;

  /// Say Together: the paragraph above the list, a suggestion for the parent
  ///
  /// In tr, this message translates to:
  /// **'Bunlar çocuğunuzun bitirdiği resimlerin İngilizce adları. Bir kelime seçin ve birlikte söyleyin. Sonra resmi gösterip sorun: “What is this?”'**
  String get sayTogetherIntro;

  /// Say Together: heading over the words due to come back today (no number)
  ///
  /// In tr, this message translates to:
  /// **'Bugün söylemek için'**
  String get sayTogetherDue;

  /// Say Together: heading over the other words
  ///
  /// In tr, this message translates to:
  /// **'Diğer kelimeler'**
  String get sayTogetherOthers;

  /// Say Together: shown instead of the play buttons when no word can be heard
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazda yüklü bir İngilizce ses yok; kelimeleri siz okuyun.'**
  String get sayTogetherNoVoice;

  /// Say Together: shown instead of the play buttons when the app's Sound Effects are switched off
  ///
  /// In tr, this message translates to:
  /// **'Ses Efektleri kapalı; kelimeleri siz okuyun.'**
  String get sayTogetherSoundOff;

  /// Say Together: shown instead of the play buttons when the Spoken names switch is off
  ///
  /// In tr, this message translates to:
  /// **'Sesli adlar kapalı; kelimeleri siz okuyun.'**
  String get sayTogetherNamesOff;

  /// Screen reader label of a play button that says one English word
  ///
  /// In tr, this message translates to:
  /// **'Dinle'**
  String get listen;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
