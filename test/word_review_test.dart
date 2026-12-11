import 'dart:convert';
import 'dart:io';

import 'package:cobi_paint_mobile/data/builtin_images.dart';
import 'package:cobi_paint_mobile/models/word_review.dart';
import 'package:cobi_paint_mobile/providers/app_provider.dart';
import 'package:cobi_paint_mobile/services/sound_service.dart';
import 'package:cobi_paint_mobile/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Spaced repetition (second learning round, 10 Dec 2026): when a word the
/// child has met comes back.
void main() {
  group('WordReview', () {
    test('a word comes back 1, 3, 7, 14 days later, then every 30 days', () {
      var review = WordReview.first(DateTime(2026, 12, 10, 9));
      final dues = <DateTime>[];
      for (var i = 0; i < 6; i++) {
        dues.add(review.due);
        review = review.heard(review.due.add(const Duration(hours: 10)));
      }
      expect(dues, [
        DateTime(2026, 12, 11),
        DateTime(2026, 12, 14),
        DateTime(2026, 12, 21),
        DateTime(2027, 1, 4),
        DateTime(2027, 2, 3),
        DateTime(2027, 3, 5),
      ]);
    });

    test('hearing it again before it is due changes nothing', () {
      final review = WordReview.first(DateTime(2026, 12, 10, 9));
      expect(identical(review.heard(DateTime(2026, 12, 10, 18)), review), isTrue, reason: 'the same day');
      final next = review.heard(DateTime(2026, 12, 11, 8));
      expect(next.step, 1);
      expect(identical(next.heard(DateTime(2026, 12, 13, 20)), next), isTrue, reason: 'a day early');
    });

    test('days are calendar days: a word heard at night is due the next morning', () {
      final review = WordReview.first(DateTime(2026, 12, 10, 23, 50));
      expect(review.isDue(DateTime(2026, 12, 10, 23, 59)), isFalse);
      expect(review.isDue(DateTime(2026, 12, 11, 0, 5)), isTrue);
      // Across a clock change (Europe, last Sunday of March) the day still counts as one.
      expect(WordReview.first(DateTime(2027, 3, 27, 12)).due, DateTime(2027, 3, 28));
    });

    test('a stored value it cannot read gives no record, never an error', () {
      expect(WordReview.fromJson({'step': 2, 'day': '2026-12-10'})?.due, DateTime(2026, 12, 17));
      expect(WordReview.fromJson(null), isNull);
      expect(WordReview.fromJson('soon'), isNull);
      expect(WordReview.fromJson({'step': -1, 'day': '2026-12-10'}), isNull);
      expect(WordReview.fromJson({'step': 1, 'day': 'tomorrow'}), isNull);
      expect(WordReview.fromJson({'step': 1.5, 'day': '2026-12-10'}), isNull);
    });

    test('a step or a day out of range is clamped or refused, never an error', () {
      final big = WordReview.fromJson({'step': 9007199254740991, 'day': '2026-12-10'});
      expect(big?.step, WordReview.intervals.length - 1);
      expect(big?.due, DateTime(2027, 1, 9));
      expect(WordReview.fromJson({'step': 1, 'day': '+275760-09-13'}), isNull);
      expect(WordReview.fromJson({'step': 1, 'day': '1900-01-01'}), isNull);
      var review = WordReview.first(DateTime(2026, 12, 10));
      for (var i = 0; i < 20; i++) {
        review = review.heard(review.due);
      }
      expect(review.step, WordReview.intervals.length - 1, reason: 'the step stops at the last interval');
    });

    test('a word heard while the clock was ahead does not stick when it is set back', () {
      final ahead = WordReview.first(DateTime(2030, 1, 1, 9));
      final today = DateTime(2026, 12, 10, 9);
      expect(ahead.isDue(today), isTrue, reason: 'a day after today counts as due');
      final back = ahead.heard(today);
      expect(back.day, DateTime(2026, 12, 10));
      expect(back.step, ahead.step, reason: 'pulled back to today, no step gained');
      expect(back.isDue(today), isFalse);
      expect(back.isDue(DateTime(2026, 12, 11, 8)), isTrue);
    });
  });

  group('AppProvider', () {
    late Directory dir;
    late DateTime now;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      SoundService.disabled = true;
      dir = Directory.systemTemp.createTempSync('cobi_word_review_test');
      now = DateTime(2026, 12, 10, 9);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    Future<AppProvider> provider() async {
      final app = AppProvider(
        storage: StorageService(documentsDirectory: () async => Directory('${dir.path}/docs')..createSync(recursive: true)),
        cacheDirectory: () async => Directory('${dir.path}/cache')..createSync(recursive: true),
        clock: () => now,
      );
      await app.init();
      return app;
    }

    final pages = builtInImages.where((p) => p.hasWord).take(3).toList();

    test('a word met today is not due today, is due tomorrow, and the record survives a restart', () async {
      final app = await provider();
      await app.learnWord(pages[0]);
      expect(app.isWordDue(pages[0]), isFalse);
      now = DateTime(2026, 12, 11, 7);
      expect(app.isWordDue(pages[0]), isTrue);

      final again = await provider();
      expect(again.isWordDue(pages[0]), isTrue, reason: 'kept on the device');
      await again.hearWord(pages[0]);
      expect(again.isWordDue(pages[0]), isFalse, reason: 'heard on time: next due in 3 days');
      now = DateTime(2026, 12, 14, 7);
      expect(again.isWordDue(pages[0]), isTrue);
    });

    test('the words the calendar brings back come first, then words met before the record, then the rest', () async {
      SharedPreferences.setMockInitialValues({
        'learned_words': [pages[0].id, pages[1].id, pages[2].id],
        'word_reviews': jsonEncode({
          pages[0].nameEn.toLowerCase(): {'step': 0, 'day': '2026-12-10'}, // met today: not due
          pages[1].nameEn.toLowerCase(): {'step': 1, 'day': '2026-12-01'}, // due since the 4th
        }),
      });
      final app = await provider();
      expect(app.learnedWords.map((p) => p.id), [pages[0].id, pages[1].id, pages[2].id], reason: 'My Words keeps its order');
      expect(app.learnedWordsDueFirst.map((p) => p.id), [pages[1].id, pages[2].id, pages[0].id]);
    });

    test('an update backlog of words with no record never pushes a calendar word down', () async {
      final many = builtInImages.where((p) => p.hasWord).take(9).toList();
      SharedPreferences.setMockInitialValues({
        // The newest first: eight words from before the record, then one
        // word the calendar has wanted since the 4th.
        'learned_words': [for (final page in many) page.id],
        'word_reviews': jsonEncode({
          many[8].nameEn.toLowerCase(): {'step': 1, 'day': '2026-12-01'},
        }),
      });
      final app = await provider();
      expect(app.learnedWordsDueFirst.map((p) => p.id).toList(), [many[8].id, for (final page in many.take(8)) page.id]);
    });

    test('nothing is stored but the word and two small values', () async {
      final app = await provider();
      await app.learnWord(pages[0]);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString('word_reviews')!), {
        pages[0].nameEn.toLowerCase(): {'step': 0, 'day': '2026-12-10'},
      });
    });
  });
}
