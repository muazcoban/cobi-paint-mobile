import 'dart:async';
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

  /// Opens My Words; [pushed] puts it on top of another screen, as the
  /// child comes to it from the home screen, so its home button goes back.
  Future<void> open(
    WidgetTester tester,
    AppProvider app, {
    int seed = 1,
    bool ear = true,
    Locale locale = const Locale('en'),
    bool pushed = false,
  }) async {
    final screen = MyWordsScreen(key: ValueKey('words-$seed'), random: math.Random(seed));
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: app,
        child: MaterialApp(
          navigatorKey: navigator,
          theme: AppTheme.lightTheme,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: pushed ? const Scaffold() : screen,
        ),
      ),
    );
    if (pushed) {
      unawaited(navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => screen)));
      await tester.pumpAndSettle();
    }
    // The bundled clip list and the device voice answer asynchronously.
    bool ready() => find.byKey(MyWordsScreen.listenKey).evaluate().isNotEmpty;
    for (var i = 0; i < (ear ? 60 : 10) && !(ear && ready()); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    if (ear) expect(ready(), isTrue, reason: 'the ear button came');
    await tester.pumpAndSettle();
  }

  /// The ear button's pause after a press it acts on: a press meanwhile
  /// only squishes and ticks.
  const cooldown = Duration(milliseconds: 800);

  /// One press of the ear button, then a pause longer than [cooldown], as a
  /// child's next press comes; a quicker press is tested on its own.
  Future<void> press(WidgetTester tester) async {
    await tester.tap(find.byKey(MyWordsScreen.listenKey));
    await tester.pumpAndSettle();
    await tester.pump(cooldown);
  }

  /// How far the grid is scrolled.
  double offset(WidgetTester tester) => tester.widget<GridView>(find.byType(GridView)).controller!.offset;

  /// Whether the ear button shows that a word is waiting to be found.
  bool earWaiting(WidgetTester tester) => tester.widget<KidButton>(find.byKey(MyWordsScreen.listenKey)).selected;

  /// The ear button's VoiceOver hint; empty when it has none.
  String earHint(WidgetTester tester) => tester.getSemantics(find.byKey(MyWordsScreen.listenKey)).hint;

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

  /// The white card of [page], inside the ring.
  Finder cardOf(ColoringImage page) => find.descendant(
        of: tileOf(page),
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).color == Colors.white,
        ),
      );

  /// The ear badge on the tile of [page].
  Finder badgeOn(ColoringImage page) => find.descendant(of: tileOf(page), matching: find.byIcon(Icons.hearing_rounded));

  /// The borders drawn on the tile of [page], as (colour, width).
  List<(Color, double)> bordersOn(WidgetTester tester, ColoringImage page) => [
        for (final box in tester.widgetList<DecoratedBox>(
          find.descendant(of: tileOf(page), matching: find.byType(DecoratedBox)),
        ))
          if (box.decoration case BoxDecoration(border: final Border border)) (border.top.color, border.top.width),
      ];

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
    await tester.tap(find.byKey(MyWordsScreen.listenKey));
    await tester.pump();
    expect(earWaiting(tester), isFalse, reason: 'little: the ring comes at once, nothing waits');
    await tester.pumpAndSettle();

    expect(speeches, hasLength(1));
    expect(speeches.single['language'], 'en-US');
    final word = spoken().single;
    expect(words.map((p) => p.nameEn), contains(word));
    expect(badges(), findsOneWidget);
    expect(ringed(tester), [word], reason: 'the ringed tile is the word just heard');
    expect(badgeOn(pageOf(word)), findsOneWidget);
    expect(earWaiting(tester), isFalse);
    expect(
      bordersOn(tester, pageOf(word)),
      containsAll([(const Color(0xFFFFB300), 6.0), (const Color(0xFF2D3142), 2.0)]),
      reason: 'the amber ring has a thin dark line inside: amber alone is about 1.8:1 on white',
    );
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
    expect(growing(), findsNothing, reason: 'grown once, then the found mark goes');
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
    final handle = tester.ensureSemantics();
    withVoice();
    final words = pages.take(3).toList();
    final app = await provider(tester, words, mode: AgeMode.big);
    await open(tester, app);
    expect(earWaiting(tester), isFalse, reason: 'nothing asked yet');

    await press(tester);
    final first = spoken().single;
    expect(badges(), findsNothing, reason: 'the child looks for it first');
    expect(ringed(tester), isEmpty);
    expect(earWaiting(tester), isTrue, reason: 'the press shows on screen, also with the Silent switch on');
    expect(
      tester.getSemantics(find.byKey(MyWordsScreen.listenKey)),
      containsSemantics(label: 'Hear a word', isSelected: true, isButton: true),
      reason: 'VoiceOver reads a word as waiting; which one stays hidden',
    );

    await press(tester);
    expect(spoken(), [first, first]);
    expect(ringed(tester), [first]);
    expect(badges(), findsOneWidget);
    expect(earWaiting(tester), isFalse, reason: 'the ring shows the word now');

    await press(tester);
    expect(spoken(), hasLength(3));
    expect(spoken().last, isNot(first));
    expect(ringed(tester), isEmpty, reason: 'a new word, and again no ring at first');
    expect(earWaiting(tester), isTrue);
    handle.dispose();
  });

  testWidgets('big: while a word waits the ear button tells VoiceOver what a press does, in one stop; not otherwise',
      (tester) async {
    final handle = tester.ensureSemantics();
    withVoice();
    const hint = 'Press again to see its picture.';
    final app = await provider(tester, pages.take(3).toList(), mode: AgeMode.big);
    await open(tester, app);
    expect(earHint(tester), isEmpty, reason: 'nothing asked yet');

    await press(tester);
    expect(
      tester.getSemantics(find.byKey(MyWordsScreen.listenKey)),
      containsSemantics(label: 'Hear a word', hint: hint, isSelected: true, isButton: true, hasTapAction: true),
      reason: 'selected alone does not say what to do',
    );
    expect(find.semantics.byLabel('Hear a word'), findsOne);
    expect(find.semantics.byPredicate((node) => node.hint == hint), findsOne, reason: 'the hint is on the button');

    await press(tester);
    expect(earHint(tester), isEmpty, reason: 'the ring shows the word: nothing waits');

    await press(tester);
    expect(earHint(tester), hint, reason: 'a new word waits');
    await tapWord(tester, pageOf(spoken().last));
    expect(earHint(tester), isEmpty, reason: 'found: nothing waits');
    handle.dispose();
  });

  testWidgets('the waiting hint in Turkish; little has no hint, the ring comes at once', (tester) async {
    final handle = tester.ensureSemantics();
    withVoice();
    final words = pages.take(3).toList();
    var app = await provider(tester, words, mode: AgeMode.big);
    await open(tester, app, locale: const Locale('tr'));
    await press(tester);
    expect(earHint(tester), 'Resmini görmek için yine basın.');

    app = await provider(tester, words);
    await open(tester, app, seed: 2);
    await press(tester);
    expect(ringed(tester), hasLength(1));
    expect(earHint(tester), isEmpty);
    handle.dispose();
  });

  testWidgets('big: finding the word before the ring means the next press asks a new word', (tester) async {
    withVoice();
    final words = pages.take(3).toList();
    final app = await provider(tester, words, mode: AgeMode.big);
    await open(tester, app);
    await press(tester);
    final asked = pageOf(spoken().single);
    expect(earWaiting(tester), isTrue);

    await tester.tap(find.text(WordCard.wordOf(asked)));
    await tester.pump();
    expect(growing(), findsOneWidget);
    expect(earWaiting(tester), isFalse, reason: 'found: nothing waits any more');
    await tester.pumpAndSettle();
    expect(spoken(), [asked.nameEn, asked.nameEn]);

    await press(tester);
    expect(spoken(), hasLength(3));
    expect(spoken().last, isNot(asked.nameEn), reason: 'found: no ring for it, a new word');
    expect(ringed(tester), isEmpty);
  });

  testWidgets('big, one word: a press after the ring says it again and the ring stays', (tester) async {
    withVoice();
    final word = pages.first;
    final app = await provider(tester, [word], mode: AgeMode.big);
    await open(tester, app);
    await press(tester);
    expect(ringed(tester), isEmpty);
    await press(tester);
    expect(ringed(tester), [word.nameEn]);

    await press(tester);
    expect(spoken(), [word.nameEn, word.nameEn, word.nameEn]);
    expect(ringed(tester), [word.nameEn], reason: 'the only word, already shown: the ring does not blink away');
    expect(badges(), findsOneWidget);
    expect(earWaiting(tester), isFalse);
  });

  testWidgets('a quick second press only squishes and ticks; a press after the pause asks again', (tester) async {
    withVoice();
    final ticks = <Object?>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') ticks.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final app = await provider(tester, pages.take(3).toList());
    await open(tester, app);
    final ear = find.byKey(MyWordsScreen.listenKey);

    await tester.tap(ear); // at 0 ms
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final first = spoken().single;
    expect(ringed(tester), [first]);

    await tester.tap(ear); // at 300 ms: inside the pause
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(ticks, hasLength(2), reason: 'the button still answers the finger');
    expect(spoken(), [first], reason: 'no new word, the word is not started again');
    expect(ringed(tester), [first], reason: 'the ring does not move');

    await tester.tap(ear); // at 900 ms: after the pause
    await tester.pumpAndSettle();
    expect(ticks, hasLength(3));
    expect(spoken(), hasLength(2));
    expect(spoken().last, isNot(first));
    expect(ringed(tester), [spoken().last]);
  });

  testWidgets('big: a quick double press does not show the ring; a press after the pause does', (tester) async {
    withVoice();
    final app = await provider(tester, pages.take(3).toList(), mode: AgeMode.big);
    await open(tester, app);
    final ear = find.byKey(MyWordsScreen.listenKey);

    await tester.tap(ear);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(ear);
    await tester.pumpAndSettle();
    final first = spoken().single;
    expect(ringed(tester), isEmpty, reason: 'a double press is one press: the child still looks first');
    expect(badges(), findsNothing);
    expect(earWaiting(tester), isTrue);

    await tester.pump(cooldown);
    await press(tester);
    expect(spoken(), [first, first]);
    expect(ringed(tester), [first]);
    expect(earWaiting(tester), isFalse);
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

    Future<AppProvider> fortyWords(WidgetTester tester, {AgeMode mode = AgeMode.little, bool pushed = false}) async {
      withVoice();
      final app = await provider(tester, words, reviews: metToday(words.where((p) => p.id != due.id)), mode: mode);
      await open(tester, app, pushed: pushed);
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

    /// Starts a press and pumps until the grid is half way to the asked
    /// picture: moved, not there yet, nothing said.
    Future<void> pressAndScrollHalfWay(WidgetTester tester) async {
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(offset(tester), greaterThan(0), reason: 'the grid is moving');
      expect(speeches, isEmpty, reason: 'still scrolling to the word');
    }

    testWidgets('a second press during the scroll does nothing: the first word is heard once, ringed',
        (tester) async {
      final app = await fortyWords(tester);
      await pressAndScrollHalfWay(tester);
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pumpAndSettle();

      expect(spoken(), [due.nameEn], reason: 'the ringed picture and the voice always agree');
      expect(ringed(tester), [due.nameEn]);
      expectWhole(tester);
      expect(app.isWordDue(due), isFalse, reason: 'heard');
    });

    testWidgets('big: a second press during the scroll does nothing: the word is said once and the ring waits',
        (tester) async {
      final app = await fortyWords(tester, mode: AgeMode.big);
      await pressAndScrollHalfWay(tester);
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pumpAndSettle();

      expect(spoken(), [due.nameEn]);
      expect(ringed(tester), isEmpty, reason: 'a quick second press does not show the ring');
      expect(earWaiting(tester), isTrue);
      expectWhole(tester);
      expect(app.isWordDue(due), isFalse, reason: 'heard');
    });

    testWidgets('a touch on the grid during the scroll does not leave the asked picture off screen',
        (tester) async {
      await fortyWords(tester);
      await pressAndScrollHalfWay(tester);
      // Flutter stops a driven scroll when a finger lands on the list and
      // drops that touch for the tiles.
      final gesture = await tester.startGesture(tester.getCenter(find.byType(GridView)));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(spoken(), [due.nameEn]);
      expectWhole(tester);
      expect(ringed(tester), [due.nameEn]);
    });

    testWidgets('the picture found grows once: not again when it scrolls away and back', (tester) async {
      await fortyWords(tester);
      await press(tester);
      expect(spoken(), [due.nameEn]);
      await tester.tap(find.text(WordCard.wordOf(due)));
      await tester.pump();
      expect(growing(), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 750));
      expect(growing(), findsNothing, reason: 'the found mark goes after a moment');

      final scroll = tester.widget<GridView>(find.byType(GridView)).controller!;
      final at = scroll.offset;
      scroll.jumpTo(0);
      await tester.pump();
      expect(find.text(WordCard.wordOf(due)), findsNothing, reason: 'its tile was let go');
      scroll.jumpTo(at);
      await tester.pump();
      expect(find.text(WordCard.wordOf(due)), findsOneWidget);
      expect(growing(), findsNothing, reason: 'built again, it does not grow again');
    });

    testWidgets('big, a phone in landscape: a picture taller than the grid shows its top, and the second press '
        'does not move the grid', (tester) async {
      tester.view.devicePixelRatio = 3.0;
      tester.view.physicalSize = const Size(852 * 3, 393 * 3); // 852 x 393 pt: an iPhone in landscape
      addTearDown(tester.view.reset);
      await fortyWords(tester, mode: AgeMode.big);

      await press(tester);
      expect(spoken(), [due.nameEn]);
      final grid = tester.getRect(find.byType(GridView));
      var tile = tester.getRect(tileOf(due));
      expect(tile.height + 32, greaterThan(grid.height), reason: 'the case under test: taller than the grid');
      expect(tile.top - grid.top, closeTo(16, 1), reason: 'its top shows, one gap below the grid top');
      final after = offset(tester);

      await press(tester);
      expect(spoken(), [due.nameEn, due.nameEn]);
      expect(ringed(tester), [due.nameEn]);
      expect(offset(tester), after, reason: 'the ring comes where the child is already looking');
      tile = tester.getRect(tileOf(due));
      expect(tile.top - grid.top, closeTo(16, 1));
      final badge = tester.getRect(badgeOn(due));
      expect(badge.top, greaterThanOrEqualTo(grid.top), reason: 'the ear badge is on screen');
      expect(badge.bottom, lessThanOrEqualTo(grid.bottom));
    });

    testWidgets('leaving during the scroll says nothing afterwards', (tester) async {
      await fortyWords(tester);
      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(speeches, isEmpty);
    });

    for (final mode in AgeMode.values) {
      testWidgets('${mode.name}: leaving with the home button during the scroll says nothing and records nothing',
          (tester) async {
        final app = await fortyWords(tester, mode: mode, pushed: true);
        await pressAndScrollHalfWay(tester);
        await tester.tap(find.byIcon(Icons.home_rounded));
        await tester.pump();
        // The scroll (350 ms) ends while the screen is still on its way out.
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(MyWordsScreen), findsOneWidget, reason: 'the case under test: leaving, not gone yet');
        await tester.pumpAndSettle();

        expect(find.byType(MyWordsScreen), findsNothing, reason: 'back on the screen before');
        expect(methods, isNot(contains('speak')), reason: 'a child who left hears no word');
        expect(app.isWordDue(due), isTrue, reason: 'not heard, so still due');
      });
    }

    testWidgets('big: leaving during the scroll of the second press does not say the word again', (tester) async {
      await fortyWords(tester, mode: AgeMode.big, pushed: true);
      await press(tester);
      expect(spoken(), [due.nameEn]);
      // The child scrolled back to the top before pressing again.
      tester.widget<GridView>(find.byType(GridView)).controller!.jumpTo(0);
      await tester.pump();

      await tester.tap(find.byKey(MyWordsScreen.listenKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(offset(tester), greaterThan(0), reason: 'the grid is moving back to the word');
      await tester.tap(find.byIcon(Icons.home_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(MyWordsScreen), findsOneWidget, reason: 'the case under test: leaving, not gone yet');
      await tester.pumpAndSettle();

      expect(find.byType(MyWordsScreen), findsNothing);
      expect(spoken(), [due.nameEn], reason: 'a child who left hears no word');
    });
  });

  testWidgets('with Reduce Motion the picture found does not grow: it wears the ring and ear badge for a moment',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    withVoice();
    final words = pages.take(3).toList();
    for (final mode in AgeMode.values) {
      final app = await provider(tester, words, mode: mode);
      await open(tester, app, seed: mode.index + 1);
      speeches.clear();
      await press(tester);
      final asked = pageOf(spoken().single);
      expect(ringed(tester), mode == AgeMode.little ? [asked.nameEn] : isEmpty, reason: '$mode');

      await tester.tap(find.text(WordCard.wordOf(asked)));
      await tester.pump();
      expect(growing(), findsNothing, reason: '$mode');
      expect(badgeOn(asked), findsOneWidget, reason: '$mode: the find shows, standing still');
      expect(bordersOn(tester, asked), contains((const Color(0xFFFFB300), 6.0)), reason: '$mode');
      expect(ringed(tester), isEmpty, reason: '$mode: no longer the word asked, so VoiceOver does not say selected');
      await tester.pump(const Duration(milliseconds: 750));
      expect(spoken(), [asked.nameEn, asked.nameEn], reason: '$mode');
      expect(badges(), findsNothing, reason: '$mode: then it goes');
      expect(bordersOn(tester, asked), isEmpty, reason: '$mode');
    }
  });

  testWidgets('the ring does not change the card: in Turkish on a phone the card keeps its size and place',
      (tester) async {
    tester.view.devicePixelRatio = 3.0;
    tester.view.physicalSize = const Size(393 * 3, 852 * 3); // 393 x 852 pt: an iPhone in portrait
    addTearDown(tester.view.reset);
    withVoice();
    final words = pages.take(4).toList();
    for (final mode in AgeMode.values) {
      final app = await provider(tester, words, mode: mode);
      await open(tester, app, seed: mode.index + 1, locale: const Locale('tr'));
      speeches.clear();
      final cards = {for (final p in words) p.id: tester.getRect(cardOf(p))};
      expect(find.text(WordCard.translationOf(words.first, 'tr')!), findsOneWidget, reason: 'two lines of text');

      await press(tester);
      if (mode == AgeMode.big) await press(tester);
      final asked = pageOf(spoken().last);
      expect(ringed(tester), [asked.nameEn], reason: '$mode');
      for (final p in words) {
        expect(tester.getRect(cardOf(p)), cards[p.id], reason: '$mode, ${p.nameEn} with the ring on ${asked.nameEn}');
      }

      await tester.tap(find.text(WordCard.wordOf(asked)));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 750));
      expect(tester.getRect(cardOf(asked)), cards[asked.id], reason: '$mode, after the find');
    }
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
