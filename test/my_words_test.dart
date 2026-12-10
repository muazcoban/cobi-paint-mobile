import 'dart:io';

import 'package:cobi_paint_mobile/data/builtin_images.dart';
import 'package:cobi_paint_mobile/data/free_pages.dart';
import 'package:cobi_paint_mobile/models/coloring_image.dart';
import 'package:cobi_paint_mobile/models/saved_artwork.dart';
import 'package:cobi_paint_mobile/models/user_settings.dart';
import 'package:cobi_paint_mobile/providers/app_provider.dart';
import 'package:cobi_paint_mobile/services/sound_service.dart';
import 'package:cobi_paint_mobile/services/storage_service.dart';
import 'package:cobi_paint_mobile/services/word_voice.dart';
import 'package:cobi_paint_mobile/widgets/word_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The word card's data: the Parents switch, the kept words, the clip keys.
void main() {
  late Directory dir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SoundService.disabled = true;
    dir = Directory.systemTemp.createTempSync('cobi_my_words_test');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  StorageService storage() => StorageService(documentsDirectory: () async => Directory('${dir.path}/docs')..createSync(recursive: true));

  Future<AppProvider> provider() async {
    final app = AppProvider(storage: storage(), cacheDirectory: () async => Directory('${dir.path}/cache')..createSync(recursive: true));
    await app.init();
    return app;
  }

  ColoringImage word(String nameEn) =>
      ColoringImage(id: 'test_x', name: 'x', nameEn: nameEn, category: 'test', imagePath: 'assets/pages/test/x.png');

  SavedArtwork artwork(String pageId, DateTime at, {required bool completed}) => SavedArtwork(
        id: 'art_${pageId}_${at.millisecondsSinceEpoch}',
        originalImageId: pageId,
        originalImagePath: 'assets/pages/x.png',
        savedImagePath: 'artworks/a/image.png',
        thumbnailPath: 'artworks/a/thumb.png',
        name: 'x',
        createdAt: at,
        updatedAt: at,
        isCompleted: completed,
      );

  group('Parents switch', () {
    test('is on by default, also for settings saved before it existed', () {
      expect(UserSettings().wordCard, isTrue);
      expect(UserSettings.fromJson({'selectedTheme': 'coral'}).wordCard, isTrue);
    });

    test('survives a save and load round trip when turned off', () {
      final restored = UserSettings.fromJson(UserSettings(wordCard: false).toJson());
      expect(restored.wordCard, isFalse);
      expect(restored.copyWith(autoComplete: false).wordCard, isFalse);
    });
  });

  group('which pages have a word', () {
    test('every bundled page has one; the free drawing page and photos do not', () {
      expect(builtInImages.where((p) => !p.freeDraw).every((p) => p.hasWord), isTrue);
      expect(freeDrawPage.hasWord, isFalse);
      const photo = ColoringImage(
        id: 'imported_1',
        name: 'Fotoğraf',
        nameEn: 'Photo',
        category: 'imported',
        imagePath: '/x/imported/1.png',
        isImported: true,
      );
      expect(photo.hasWord, isFalse);
    });

    test('the line under the word is the app\'s own name, never a copy of the word', () {
      const page = ColoringImage(id: 'a_1', name: 'Fil', nameEn: 'elephant', category: 'a', imagePath: 'assets/pages/a/1.png');
      const same = ColoringImage(id: 'a_2', name: 'koala', nameEn: 'koala', category: 'a', imagePath: 'assets/pages/a/2.png');
      expect(WordCard.translationOf(page, 'tr'), 'fil', reason: 'lower case, like the word over it');
      expect(WordCard.translationOf(page, 'en'), isNull);
      expect(WordCard.translationOf(same, 'tr'), isNull);
    });
  });

  test('a recorded clip is keyed by the word, so pages with one word share it', () {
    expect(WordVoice.clipKey(word('ice cream')), 'word_ice_cream');
    expect(WordVoice.clipKey(word('T-Rex')), 'word_t_rex');
    expect(WordVoice.clipKey(word('piñata')), 'word_pinata');
    expect(WordVoice.clipKey(word('tree')), 'word_tree', reason: 'the Scene mode clip of the same word');
  });

  group('My Words', () {
    test('keeps the newest word first and a word met again moves up', () async {
      final app = await provider();
      final pages = builtInImages.where((p) => p.hasWord).take(3).toList();
      for (final page in pages) {
        await app.learnWord(page);
      }
      await app.learnWord(pages.first);
      expect(app.learnedWords.map((p) => p.id), [pages[0].id, pages[2].id, pages[1].id]);

      final again = await provider();
      expect(again.learnedWords.map((p) => p.id), [pages[0].id, pages[2].id, pages[1].id], reason: 'kept on the device');
    });

    test('two pages with one English word make one card', () async {
      final byWord = <String, List<ColoringImage>>{};
      for (final page in builtInImages.where((p) => p.hasWord)) {
        byWord.putIfAbsent(page.nameEn.toLowerCase(), () => []).add(page);
      }
      final twins = byWord.values.firstWhere((pages) => pages.length > 1);
      final app = await provider();
      await app.learnWord(twins[0]);
      await app.learnWord(twins[1]);
      expect(app.learnedWords.map((p) => p.id), [twins[1].id]);
    });

    test('the free drawing page and unknown pages never become words', () async {
      final app = await provider();
      await app.learnWord(freeDrawPage);
      expect(app.learnedWords, isEmpty);

      SharedPreferences.setMockInitialValues({
        'learned_words': ['gone_page', builtInImages.first.id],
      });
      final later = await provider();
      expect(later.learnedWords.map((p) => p.id), [builtInImages.first.id], reason: 'a page that left the app is skipped');
    });

    test('an update starts My Words with the pictures already finished, the newest first', () async {
      final store = storage();
      await store.init();
      final pages = builtInImages.where((p) => p.hasWord).take(3).toList();
      await store.saveArtwork(artwork(pages[0].id, DateTime(2026, 11, 1), completed: true));
      await store.saveArtwork(artwork(pages[1].id, DateTime(2026, 11, 3), completed: false));
      await store.saveArtwork(artwork(pages[2].id, DateTime(2026, 11, 2), completed: true));

      final app = await provider();
      expect(app.learnedWords.map((p) => p.id), [pages[2].id, pages[0].id], reason: 'only finished pictures');
    });

    test('an unreadable list reads as empty instead of stopping the start', () async {
      SharedPreferences.setMockInitialValues({'learned_words': 'not a list'});
      final app = await provider();
      expect(app.isInitialized, isTrue);
      expect(app.learnedWords, isEmpty);
    });
  });
}
