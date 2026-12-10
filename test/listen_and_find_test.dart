import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cobi_paint_mobile/data/builtin_images.dart';
import 'package:cobi_paint_mobile/l10n/app_localizations.dart';
import 'package:cobi_paint_mobile/models/coloring_image.dart';
import 'package:cobi_paint_mobile/models/user_settings.dart';
import 'package:cobi_paint_mobile/providers/app_provider.dart';
import 'package:cobi_paint_mobile/screens/my_words_screen.dart';
import 'package:cobi_paint_mobile/services/sound_service.dart';
import 'package:cobi_paint_mobile/services/speech_service.dart';
import 'package:cobi_paint_mobile/services/storage_service.dart';
import 'package:cobi_paint_mobile/theme/app_theme.dart';
import 'package:cobi_paint_mobile/widgets/kid_button.dart';
import 'package:cobi_paint_mobile/widgets/word_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Listen and find in My Words (second learning round, 10 Dec 2026): the
/// ear button says one of the child's words, a word due to come back first;
/// the little ones see its picture ringed at once, the big ones on a second
/// press. No score, no rounds, no timer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const speechChannel = MethodChannel('cobi.paint/speech.listen_and_find_test');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final now = DateTime(2026, 12, 10, 9);
  late Directory dir;

  /// The arguments of every `speak`, and every method the screen asked for.
  late List<Map<Object?, Object?>> speeches;
  late List<String> methods;

  /// One page per English word, as My Words shows them.
  final pages = () {
    final seen = <String>{};
    return [for (final p in builtInImages) if (p.hasWord && seen.add(p.nameEn.toLowerCase())) p];
  }();

  setUp(() {
    SoundService.disabled = true;
    dir = Directory.systemTemp.createTempSync('cobi_listen_find_test');
    speeches = [];
    methods = [];
    SpeechService.instance = SpeechService(channel: speechChannel);
    // No offline English voice unless a test installs one.
    messenger.setMockMethodCallHandler(speechChannel, (call) async {
      methods.add(call.method);
      return false;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(speechChannel, null);
    SpeechService.instance = SpeechService();
    dir.deleteSync(recursive: true);
  });

  /// An offline English voice on the device.
  void withVoice() {
    messenger.setMockMethodCallHandler(speechChannel, (call) async {
      methods.add(call.method);
      if (call.method == 'speak') speeches.add(call.arguments as Map<Object?, Object?>);
      return call.method != 'stop';
    });
  }

  List<String> spoken() => [for (final s in speeches) s['text']! as String];

  /// Review records that make [met] not due today (met this morning).
  Map<String, Object> metToday(Iterable<ColoringImage> met) => {
        for (final p in met) p.nameEn.toLowerCase(): {'step': 0, 'day': '2026-12-10'},
      };

  Future<AppProvider> provider(
    WidgetTester tester,
    List<ColoringImage> words, {
    Map<String, Object> reviews = const {},
    AgeMode mode = AgeMode.little,
  }) async {
    SharedPreferences.setMockInitialValues({
      'learned_words': [for (final p in words) p.id],
      'word_reviews': jsonEncode(reviews),
    });
    final app = AppProvider(
      storage: StorageService(documentsDirectory: () async => Directory('${dir.path}/docs')..createSync(recursive: true)),
      cacheDirectory: () async => Directory('${dir.path}/cache')..createSync(recursive: true),
      clock: () => now,
    );
    await tester.runAsync(app.init);
    await tester.runAsync(() => app.setAgeMode(mode));
    expect(app.learnedWords.map((p) => p.id), [for (final p in words) p.id], reason: 'the grid keeps this order');
    return app;
  }

  Future<void> open(WidgetTester tester, AppProvider app, {int seed = 1, bool ear = true}) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: app,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MyWordsScreen(key: ValueKey('words-$seed'), random: math.Random(seed)),
        ),
      ),
    );
    // The bundled clip list and the device voice answer asynchronously.
    bool ready() => find.byKey(MyWordsScreen.listenKey).evaluate().isNotEmpty;
    for (var i = 0; i < (ear ? 60 : 10) && !(ear && ready()); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    if (ear) expect(ready(), isTrue, reason: 'the ear button came');
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester) async {
    await tester.tap(find.byKey(MyWordsScreen.listenKey));
    await tester.pumpAndSettle();
  }

  Future<void> tapWord(WidgetTester tester, ColoringImage page) async {
    await tester.tap(find.text(WordCard.wordOf(page)));
    await tester.pumpAndSettle();
  }

  ColoringImage pageOf(String word) => pages.firstWhere((p) => p.nameEn == word);

  /// The tile of [page]: its whole card, ring included.
  Finder tileOf(ColoringImage page) =>
      find.ancestor(of: find.text(WordCard.wordOf(page)), matching: find.byType(PressableCard));

  /// The English words of the tiles marked as asked: selected for VoiceOver.
  List<String> ringed(WidgetTester tester) => [
        for (final s in tester.widgetList<Semantics>(
          find.descendant(of: find.byType(GridView), matching: find.byType(Semantics)),
        ))
          if (s.properties.selected ?? false) s.properties.attributedLabel!.string,
      ];

  /// The ear badges on tiles (the ear button outside the grid has the same icon).
  Finder badges() => find.descendant(of: find.byType(GridView), matching: find.byIcon(Icons.hearing_rounded));

  /// Every piece of text on screen, icon glyphs included.
  Set<String> shownTexts() => {
        for (final e in find.byType(RichText).evaluate()) (e.widget as RichText).text.toPlainText(),
      };

  Finder growing() => find.byWidgetPredicate((w) => w is TweenAnimationBuilder && '${w.key}'.contains('found-'));

  testWidgets('the ear button shows only when a word can be heard; without a voice the tiles are pictures',
      (tester) async {
    final handle = tester.ensureSemantics();
    final words = pages.take(3).toList();
    var app = await provider(tester, words);
    await open(tester, app, ear: false);
    expect(methods, contains('canSpeak'), reason: 'the device was asked and said no');
    expect(find.byKey(MyWordsScreen.listenKey), findsNothing);
    expect(find.byType(PressableCard), findsNothing, reason: 'a tap that answers with nothing would teach "broken"');
    for (final page in words) {
      expect(
        tester.getSemantics(find.text(WordCard.wordOf(page))),
        containsSemantics(label: page.nameEn, isButton: false, hasTapAction: false),
      );
    }

    withVoice();
    app = await provider(tester, words);
    await open(tester, app, seed: 2);
    expect(find.byKey(MyWordsScreen.listenKey), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(MyWordsScreen.listenKey)),
      containsSemantics(label: 'Hear a word', isButton: true, hasTapAction: true),
    );
    expect(find.byType(PressableCard), findsNWidgets(words.length));
    handle.dispose();
  });

  testWidgets('nothing is said when the screen opens', (tester) async {
    withVoice();
    final app = await provider(tester, pages.take(3).toList());
    await open(tester, app);
    await tester.pump(const Duration(seconds: 2));
    expect(methods, isNot(contains('speak')));
    expect(badges(), findsNothing);
    expect(ringed(tester), isEmpty);
  });

  testWidgets('little: one press says one of the words once and rings its picture', (tester) async {
    withVoice();
    final words = pages.take(3).toList();
    final app = await provider(tester, words);
    await open(tester, app);
    await press(tester);

    expect(speeches, hasLength(1));
    expect(speeches.single['language'], 'en-US');
    final word = spoken().single;
    expect(words.map((p) => p.nameEn), contains(word));
    expect(badges(), findsOneWidget);
    expect(ringed(tester), [word], reason: 'the ringed tile is the word just heard');
    expect(find.descendant(of: tileOf(pageOf(word)), matching: find.byIcon(Icons.hearing_rounded)), findsOneWidget);
  });

  testWidgets('touching the ringed picture says its word, takes the ring away and adds nothing', (tester) async {
    withVoice();
    final words = pages.take(3).toList();
    final app = await provider(tester, words);
    await open(tester, app);
    await press(tester);
    final asked = pageOf(spoken().single);
    final before = shownTexts();
    speeches.clear();

    await tester.tap(find.text(WordCard.wordOf(asked)));
    await tester.pump();
    expect(growing(), findsOneWidget, reason: 'the picture found grows once');
    await tester.pumpAndSettle();

    expect(spoken(), [asked.nameEn]);
    expect(badges(), findsNothing);
    expect(ringed(tester), isEmpty);
    final after = shownTexts();
    expect(after.difference(before), isEmpty, reason: 'no new text or icon: no "well done", no stars');
    expect(after.where((t) => RegExp(r'\d').hasMatch(t)), isEmpty, reason: 'no score');
    await tester.pump(const Duration(seconds: 3));
    expect(spoken(), [asked.nameEn], reason: 'no next word by itself');
  });

  testWidgets('touching another picture says only its own word and the ring stays', (tester) async {
    withVoice();
    final words = pages.take(3).toList();
    final app = await provider(tester, words);
    await open(tester, app);
    await press(tester);
    final asked = pageOf(spoken().single);
    final other = words.firstWhere((p) => p.id != asked.id);
    final before = shownTexts();
    speeches.clear();

    await tapWord(tester, other);
    expect(spoken(), [other.nameEn], reason: 'no buzz, no second word');
    expect(ringed(tester), [asked.nameEn]);
    expect(badges(), findsOneWidget);
    expect(growing(), findsNothing);
    expect(shownTexts(), before);
  });

  testWidgets('big: the ring waits for a second press, which says the same word; the next press asks a new one',
      (tester) async {
    withVoice();
    final words = pages.take(3).toList();
    final app = await provider(tester, words, mode: AgeMode.big);
    await open(tester, app);

    await press(tester);
    final first = spoken().single;
    expect(badges(), findsNothing, reason: 'the child looks for it first');
    expect(ringed(tester), isEmpty);

    await press(tester);
    expect(spoken(), [first, first]);
    expect(ringed(tester), [first]);
    expect(badges(), findsOneWidget);

    await press(tester);
    expect(spoken(), hasLength(3));
    expect(spoken().last, isNot(first));
    expect(ringed(tester), isEmpty, reason: 'a new word, and again no ring at first');
  });

  testWidgets('big: finding the word before the ring means the next press asks a new word', (tester) async {
    withVoice();
    final words = pages.take(3).toList();
    final app = await provider(tester, words, mode: AgeMode.big);
    await open(tester, app);
    await press(tester);
    final asked = pageOf(spoken().single);

    await tester.tap(find.text(WordCard.wordOf(asked)));
    await tester.pump();
    expect(growing(), findsOneWidget);
    await tester.pumpAndSettle();
    expect(spoken(), [asked.nameEn, asked.nameEn]);

    await press(tester);
    expect(spoken(), hasLength(3));
    expect(spoken().last, isNot(asked.nameEn), reason: 'found: no ring for it, a new word');
    expect(ringed(tester), isEmpty);
  });

  testWidgets('never the same word twice in a row', (tester) async {
    withVoice();
    for (final count in [2, 3]) {
      final words = pages.take(count).toList();
      final app = await provider(tester, words);
      await open(tester, app, seed: count);
      speeches.clear();
      for (var i = 0; i < 12; i++) {
        await press(tester);
      }
      final heard = spoken();
      expect(heard, hasLength(12));
      for (var i = 1; i < heard.length; i++) {
        expect(heard[i], isNot(heard[i - 1]), reason: 'press ${i + 1} of $count words: $heard');
      }
      expect(heard.toSet(), hasLength(count), reason: 'every word comes up');
    }
  });

  testWidgets('a word due to come back is asked first', (tester) async {
    withVoice();
    final words = pages.take(9).toList();
    for (var seed = 1; seed <= 5; seed++) {
      final due = words[(seed * 4) % words.length];
      final app = await provider(tester, words, reviews: metToday(words.where((p) => p.id != due.id)));
      expect([for (final p in words) if (app.isWordDue(p)) p.id], [due.id]);
      await open(tester, app, seed: seed);
      speeches.clear();
      await press(tester);
      expect(spoken(), [due.nameEn], reason: 'seed $seed');
    }
  });

  testWidgets('a press records the hearing: the due word asked is not due any more', (tester) async {
    withVoice();
    final words = pages.take(4).toList();
    final due = words[2];
    final app = await provider(tester, words, reviews: metToday(words.where((p) => p.id != due.id)));
    expect(app.isWordDue(due), isTrue);
    await open(tester, app);
    await press(tester);
    expect(spoken(), [due.nameEn]);
    expect(app.isWordDue(due), isFalse);
  });

  group('forty words', () {
    late List<ColoringImage> words;
    late ColoringImage due;

    setUp(() {
      words = pages.take(40).toList();
      due = words[25];
    });

    Future<AppProvider> fortyWords(WidgetTester tester, {AgeMode mode = AgeMode.little}) async {
      withVoice();
      final app = await provider(tester, words, reviews: metToday(words.where((p) => p.id != due.id)), mode: mode);
      await open(tester, app);
      expect(find.text(WordCard.wordOf(due)), findsNothing, reason: 'far down the grid, not built yet');
      return app;
    }

    void expectWhole(WidgetTester tester) {
      final grid = tester.getRect(find.byType(GridView));
      final tile = tester.getRect(tileOf(due));
      expect(tile.top, greaterThanOrEqualTo(grid.top - 0.5), reason: '$tile in $grid');
      expect(tile.bottom, lessThanOrEqualTo(grid.bottom + 0.5), reason: '$tile in $grid');
    }

    testWidgets('a press scrolls just enough to bring the asked picture whole on screen', (tester) async {
      await fortyWords(tester);
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pump();
      expect(speeches, isEmpty, reason: 'the word comes when the picture is in view');
      await tester.pumpAndSettle();

      expect(spoken(), [due.nameEn]);
      expectWhole(tester);
      final grid = tester.getRect(find.byType(GridView));
      expect(grid.bottom - tester.getRect(tileOf(due)).bottom, closeTo(16, 1), reason: 'just enough, one gap below');
      expect(ringed(tester), [due.nameEn]);
    });

    testWidgets('with Reduce Motion the grid jumps instead of scrolling', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await fortyWords(tester);
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      // No time passes: two frames, the second for the new tile's voice answer.
      await tester.pump();
      await tester.pump();
      expectWhole(tester);
      expect(spoken(), [due.nameEn], reason: 'said at once, no scroll to wait for');
    });

    testWidgets('a second press during the scroll: only the word asked last is heard', (tester) async {
      final app = await fortyWords(tester);
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pump(const Duration(milliseconds: 100));
      expect(speeches, isEmpty, reason: 'still scrolling to the first word');
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pumpAndSettle();

      final asked = ringed(tester);
      expect(asked, hasLength(1));
      expect(asked.single, isNot(due.nameEn));
      expect(spoken(), asked, reason: 'the ringed picture and the voice always agree');
      expect(app.isWordDue(due), isTrue, reason: 'never said, so not heard');
    });

    testWidgets('big: a second press during the scroll says the word once, ringed, and still records it',
        (tester) async {
      final app = await fortyWords(tester, mode: AgeMode.big);
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pumpAndSettle();

      expect(spoken(), [due.nameEn]);
      expect(ringed(tester), [due.nameEn]);
      expectWhole(tester);
      expect(app.isWordDue(due), isFalse, reason: 'heard');
    });

    testWidgets('leaving during the scroll says nothing afterwards', (tester) async {
      await fortyWords(tester);
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(speeches, isEmpty);
    });
  });

  testWidgets('with Reduce Motion the picture found does not grow and the ring still shows', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    withVoice();
    final words = pages.take(3).toList();
    final app = await provider(tester, words);
    await open(tester, app);
    await press(tester);
    final asked = pageOf(spoken().single);
    expect(ringed(tester), [asked.nameEn]);
    expect(badges(), findsOneWidget);

    await tester.tap(find.text(WordCard.wordOf(asked)));
    await tester.pump();
    expect(growing(), findsNothing);
    await tester.pumpAndSettle();
    expect(spoken(), [asked.nameEn, asked.nameEn]);
    expect(ringed(tester), isEmpty);
  });

  testWidgets('with the ring shown the screen meets the tap target, label and contrast guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    withVoice();
    final app = await provider(tester, pages.take(6).toList());
    await open(tester, app);
    await press(tester);
    expect(badges(), findsOneWidget);
    expect(
      tester.getSemantics(tileOf(pageOf(spoken().single))),
      containsSemantics(isSelected: true, isButton: true, hasTapAction: true),
    );

    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
