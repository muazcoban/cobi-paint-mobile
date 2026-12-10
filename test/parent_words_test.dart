import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cobi_paint_mobile/data/builtin_images.dart';
import 'package:cobi_paint_mobile/l10n/app_localizations.dart';
import 'package:cobi_paint_mobile/models/coloring_image.dart';
import 'package:cobi_paint_mobile/providers/app_provider.dart';
import 'package:cobi_paint_mobile/providers/locale_provider.dart';
import 'package:cobi_paint_mobile/screens/parent_words_screen.dart';
import 'package:cobi_paint_mobile/screens/parents_screen.dart';
import 'package:cobi_paint_mobile/services/sound_service.dart';
import 'package:cobi_paint_mobile/services/speech_service.dart';
import 'package:cobi_paint_mobile/services/storage_service.dart';
import 'package:cobi_paint_mobile/theme/app_theme.dart';
import 'package:cobi_paint_mobile/widgets/grown_up_area_guard.dart';
import 'package:cobi_paint_mobile/widgets/word_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Say Together (second learning round, 10 Dec 2026): the Parents' list of
/// the English words the child has met, to say together.
void main() {
  late Directory dir;
  const speechChannel = MethodChannel('cobi.paint/speech.parent_words_test');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> spoken;
  final now = DateTime(2026, 12, 10, 9);

  /// No offline English voice on the device.
  void noVoice() =>
      messenger.setMockMethodCallHandler(speechChannel, (call) async => call.method == 'stop' ? null : false);

  /// An offline English voice on the device.
  void withVoice() {
    messenger.setMockMethodCallHandler(speechChannel, (call) async {
      if (call.method == 'speak') spoken.add(call);
      return call.method != 'stop';
    });
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SoundService.disabled = true;
    dir = Directory.systemTemp.createTempSync('cobi_parent_words_test');
    spoken = [];
    SpeechService.instance = SpeechService(channel: speechChannel);
    noVoice();
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(speechChannel, null);
    SpeechService.instance = SpeechService();
    dir.deleteSync(recursive: true);
  });

  final digit = RegExp(r'\d');

  /// Pages with a word of their own, a Turkish name that differs and no
  /// digit in either name (so a digit on screen can only be a count).
  final pages = () {
    final seen = <String>{};
    return [
      for (final p in builtInImages)
        if (p.hasWord &&
            p.name != p.nameEn &&
            !digit.hasMatch(p.name + p.nameEn) &&
            seen.add(p.nameEn.toLowerCase()))
          p,
    ];
  }();

  String key(ColoringImage page) => page.nameEn.toLowerCase();

  /// [learned] newest first, as My Words keeps them, with [reviews] by page.
  void seed(List<ColoringImage> learned, [Map<ColoringImage, Map<String, Object>> reviews = const {}]) {
    SharedPreferences.setMockInitialValues({
      'learned_words': [for (final p in learned) p.id],
      'word_reviews': jsonEncode({for (final e in reviews.entries) key(e.key): e.value}),
    });
  }

  /// Met today: not due. Due since the 4th. No record (met before it was
  /// kept): due, and the longest waiting.
  const today = {'step': 0, 'day': '2026-12-10'};
  const dueSinceFourth = {'step': 1, 'day': '2026-12-01'};

  Future<AppProvider> provider(WidgetTester tester) async {
    final app = AppProvider(
      storage: StorageService(documentsDirectory: () async => Directory('${dir.path}/docs')..createSync(recursive: true)),
      cacheDirectory: () async => Directory('${dir.path}/cache')..createSync(recursive: true),
      clock: () => now,
    );
    await tester.runAsync(app.init);
    return app;
  }

  /// Lets the asset manifest and the speech channel answer on the real
  /// event loop: until [done], or a few rounds when there is nothing on
  /// screen to wait for.
  Future<void> settle(WidgetTester tester, [bool Function()? done]) async {
    for (var i = 0; i < (done == null ? 10 : 40) && !(done?.call() ?? false); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    if (done != null) expect(done(), isTrue, reason: 'in time');
  }

  Widget appWith(AppProvider app, GlobalKey<NavigatorState> navigator, {String language = 'en'}) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: app),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          theme: AppTheme.lightTheme,
          locale: Locale(language),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(),
        ),
      );

  /// Opens [screen] on top of a page in a new app, so it has its back
  /// button and nothing of an earlier one is left under it.
  Future<void> open(WidgetTester tester, AppProvider app, Widget screen, {String language = 'en'}) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(appWith(app, navigator, language: language));
    unawaited(navigator.currentState!.push(MaterialPageRoute(builder: (_) => screen)));
    await tester.pumpAndSettle();
  }

  /// The list, as opened from the Parents area. [voice] waits for the play
  /// buttons, else for the no-voice note; [wait] false only lets the
  /// answers come, for a screen where neither is in view yet.
  Future<void> openList(WidgetTester tester, AppProvider app,
      {String language = 'en', bool voice = false, bool wait = true}) async {
    await open(tester, app, const ParentWordsScreen(), language: language);
    final note = language == 'en' ? 'No English voice is installed' : 'Bu cihazda yüklü bir İngilizce ses yok';
    await settle(
      tester,
      !wait
          ? null
          : voice
              ? () => find.byIcon(Icons.volume_up_rounded).evaluate().isNotEmpty
              : () => find.textContaining(note).evaluate().isNotEmpty,
    );
  }

  group('the Parents row', () {
    Future<void> pumpParents(WidgetTester tester, AppProvider app, {bool guarded = false}) async {
      // As the home screen opens it, behind the gate.
      await open(tester, app, guarded ? const GrownUpAreaGuard(child: ParentsScreen()) : const ParentsScreen());
      await tester.scrollUntilVisible(find.text('English word card'), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
    }

    testWidgets('is hidden before the first word', (tester) async {
      final app = await provider(tester);
      await pumpParents(tester, app);
      expect(find.text('English word card'), findsOneWidget);
      expect(find.text('Say them together'), findsNothing);
    });

    testWidgets('is hidden with the word card off and comes back with it', (tester) async {
      seed(pages.take(2).toList());
      final app = await provider(tester);
      await tester.runAsync(() => app.updateSettings(app.settings.copyWith(wordCard: false)));
      await pumpParents(tester, app);
      expect(find.text('Say them together'), findsNothing);

      await tester.tap(find.text('English word card'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(app.settings.wordCard, isTrue);
      expect(find.text('Say them together'), findsOneWidget);
    });

    testWidgets('sits under the word card switch, meets the guidelines and opens the list', (tester) async {
      seed(pages.take(2).toList());
      final app = await provider(tester);
      await pumpParents(tester, app);
      final row = find.text('Say them together');
      expect(row, findsOneWidget);
      expect(find.text('The English words your child has seen'), findsOneWidget);
      expect(tester.getTopLeft(row).dy, greaterThan(tester.getTopLeft(find.text('English word card')).dy));

      final handle = tester.ensureSemantics();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(ParentWordsScreen), findsOneWidget);
      expect(find.text(WordCard.wordOf(pages[0])), findsOneWidget);
    });

    testWidgets('the list closes with the Parents area when the app goes to the background', (tester) async {
      seed(pages.take(2).toList());
      final app = await provider(tester);
      await pumpParents(tester, app, guarded: true);
      await tester.tap(find.text('Say them together'));
      await tester.pumpAndSettle();
      expect(find.byType(ParentWordsScreen), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(ParentWordsScreen), findsNothing);
      expect(find.byType(ParentsScreen), findsNothing, reason: 'behind the gate again');
    });
  });

  group('the list', () {
    testWidgets('puts the words due first under their heading, the rest under the other', (tester) async {
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      seed([pages[0], pages[1], pages[2]], {pages[0]: today, pages[1]: dueSinceFourth});
      final app = await provider(tester);
      await openList(tester, app);

      final dueHeading = find.text('Good to repeat today');
      final othersHeading = find.text('Seen before');
      expect(dueHeading, findsOneWidget);
      expect(othersHeading, findsOneWidget);
      final word = [for (final p in pages.take(3)) find.text(WordCard.wordOf(p))];
      expect(top(dueHeading), lessThan(top(word[2])), reason: 'no record: due, the longest waiting');
      expect(top(word[2]), lessThan(top(word[1])), reason: 'due since the 4th');
      expect(top(word[1]), lessThan(top(othersHeading)));
      expect(top(othersHeading), lessThan(top(word[0])), reason: 'met today');
    });

    testWidgets('has no heading over an empty group', (tester) async {
      seed([pages[0], pages[1]], {pages[0]: today, pages[1]: today});
      final app = await provider(tester);
      await openList(tester, app);
      expect(find.text('Good to repeat today'), findsNothing, reason: 'nothing is due');
      expect(find.text('Seen before'), findsOneWidget);

      seed([pages[0], pages[1]]);
      final fresh = await provider(tester);
      await openList(tester, fresh);
      expect(find.text('Good to repeat today'), findsOneWidget);
      expect(find.text('Seen before'), findsNothing, reason: 'everything is due');
    });

    testWidgets('shows no number anywhere', (tester) async {
      seed(pages.take(4).toList(), {pages[0]: today, pages[1]: dueSinceFourth});
      for (final language in ['en', 'tr']) {
        for (final voice in [false, true]) {
          // A new device each time: the speech service keeps a yes.
          SpeechService.instance = SpeechService(channel: speechChannel);
          voice ? withVoice() : noVoice();
          final app = await provider(tester);
          await openList(tester, app, language: language, voice: voice);
          final texts = [
            for (final t in tester.widgetList<Text>(find.byType(Text))) t.data ?? t.textSpan?.toPlainText() ?? '',
          ];
          expect(texts, isNotEmpty);
          for (final text in texts) {
            expect(digit.hasMatch(text), isFalse, reason: '"$text" ($language): no totals, counts or dates');
          }
          expect(find.textContaining('learned', findRichText: true), findsNothing);
        }
      }
    });

    testWidgets('with a voice: a play button says the word once, records it, and nothing moves', (tester) async {
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      withVoice();
      seed([pages[0], pages[1], pages[2]], {pages[0]: today, pages[1]: dueSinceFourth});
      final app = await provider(tester);
      final handle = tester.ensureSemantics();
      await openList(tester, app, language: 'tr', voice: true);

      expect(find.byIcon(Icons.volume_up_rounded), findsNWidgets(3));
      // VoiceOver reads the tooltip as the button's label.
      expect(find.byTooltip('Dinle'), findsNWidgets(3));
      expect(
        tester.getSemantics(find.byTooltip('Dinle').first),
        containsSemantics(tooltip: 'Dinle', isButton: true, hasTapAction: true),
      );
      final translation = WordCard.translationOf(pages[1], 'tr')!;
      expect(find.text(translation), findsOneWidget);
      expect(
        tester.getSemantics(find.text(WordCard.wordOf(pages[1]))),
        containsSemantics(label: pages[1].nameEn, value: translation, isButton: true, hasTapAction: true),
      );

      List<double> order() => [
            top(find.text('Bugün tekrar için')),
            for (final i in [2, 1]) top(find.text(WordCard.wordOf(pages[i]))),
            top(find.text('Daha önce görülenler')),
            top(find.text(WordCard.wordOf(pages[0]))),
          ];
      final before = order();
      expect(before, [...before]..sort(), reason: 'due first');
      expect(app.isWordDue(pages[1]), isTrue);

      await tester.tap(find.descendant(
        of: find.byKey(ParentWordsScreen.rowKey(pages[1])),
        matching: find.byIcon(Icons.volume_up_rounded),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(spoken, hasLength(1));
      expect((spoken.single.arguments as Map)['text'], pages[1].nameEn);
      expect((spoken.single.arguments as Map)['language'], 'en-US');
      expect(app.isWordDue(pages[1]), isFalse, reason: 'heard on time: it comes back in a few days');
      expect(order(), before, reason: 'the list keeps the order it opened with');
      // Even when something else rebuilds the screen.
      await tester.runAsync(() => app.updateSettings(app.settings));
      await tester.pumpAndSettle();
      expect(order(), before);

      // The whole row says it too.
      await tester.tap(find.text(WordCard.wordOf(pages[0])));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(spoken.map((c) => (c.arguments as Map)['text']), [pages[1].nameEn, pages[0].nameEn]);
      expect(order(), before);
      handle.dispose();
    });

    testWidgets('without a voice: no play buttons, the note, and rows that are not buttons', (tester) async {
      final asked = <String>[];
      messenger.setMockMethodCallHandler(speechChannel, (call) async {
        asked.add(call.method);
        return call.method == 'stop' ? null : false;
      });
      seed(pages.take(3).toList(), {pages[0]: today});
      final app = await provider(tester);
      final handle = tester.ensureSemantics();
      await openList(tester, app);

      expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
      expect(find.byTooltip('Listen'), findsNothing);
      expect(find.textContaining('No English voice is installed'), findsOneWidget);
      for (final p in pages.take(3)) {
        expect(
          tester.getSemantics(find.text(WordCard.wordOf(p))),
          containsSemantics(label: p.nameEn, isButton: false, hasTapAction: false),
        );
      }
      await tester.tap(find.text(WordCard.wordOf(pages[0])));
      await tester.pumpAndSettle();
      expect(asked, isNot(contains('speak')));
      expect(asked.where((m) => m == 'canSpeak'), hasLength(1), reason: 'one answer for the visit');
      handle.dispose();
    });

    testWidgets('with the sound switched off the note says so, not that a voice is missing', (tester) async {
      withVoice();
      seed(pages.take(2).toList(), {pages[0]: today});
      final app = await provider(tester);
      // After the provider, which applies the saved settings on start.
      SoundService().setSoundEnabled(false);
      addTearDown(() => SoundService().setSoundEnabled(true));
      await openList(tester, app, wait: false);
      await settle(tester, () => find.textContaining("The app's sound is off").evaluate().isNotEmpty);
      expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
      expect(find.textContaining('No English voice is installed'), findsNothing);
    });

    testWidgets('meets the tap target, label and contrast guidelines', (tester) async {
      withVoice();
      seed(pages.take(4).toList(), {pages[0]: today, pages[1]: dueSinceFourth});
      final app = await provider(tester);
      final handle = tester.ensureSemantics();
      await openList(tester, app, language: 'tr', voice: true);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    testWidgets('on the smallest phone at the largest text size every word stays whole', (tester) async {
      final longest = [...pages]..sort((a, b) => (b.nameEn.length + b.name.length).compareTo(a.nameEn.length + a.name.length));
      withVoice();
      seed(longest.take(12).toList(), {longest[0]: today, longest[1]: today});
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = const Size(750, 1334);
      tester.platformDispatcher.textScaleFactorTestValue = 3.12;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = await provider(tester);
      // The paragraph alone fills the first screen at this size.
      await openList(tester, app, language: 'tr', voice: true, wait: false);
      var playButtons = 0;
      for (var i = 0; i < 8; i++) {
        expect(tester.takeException(), isNull);
        for (final element in find.byType(RichText).evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          expect(paragraph.didExceedMaxLines, isFalse, reason: '"${paragraph.text.toPlainText()}" is cut off');
        }
        for (final button in find.byIcon(Icons.volume_up_rounded).evaluate()) {
          final size = tester.getSize(find.ancestor(of: find.byWidget(button.widget), matching: find.byType(IconButton)).first);
          expect(size.width >= 48 && size.height >= 48, isTrue, reason: 'the play button keeps its size');
          playButtons++;
        }
        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      expect(playButtons, greaterThan(0), reason: 'the rows were seen with their play buttons');
      expect(find.byKey(ParentWordsScreen.rowKey(longest[11])), findsOneWidget, reason: 'scrolled to the end');
    });

    testWidgets('in landscape the list keeps clear of the notch on both sides', (tester) async {
      withVoice();
      seed(pages.take(3).toList(), {pages[0]: today});
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = const Size(1334, 750);
      // A notched phone on its side: 47 pt each side, the home indicator below.
      const inset = FakeViewPadding(left: 94, right: 94, bottom: 42);
      tester.view.padding = inset;
      tester.view.viewPadding = inset;
      addTearDown(tester.view.reset);
      final app = await provider(tester);
      await openList(tester, app, voice: true);

      const side = 47.0;
      const width = 667.0;
      expect(tester.getTopLeft(find.textContaining('Your child finished')).dx, greaterThanOrEqualTo(side));
      expect(tester.getTopLeft(find.text('Good to repeat today')).dx, greaterThanOrEqualTo(side));
      for (final p in pages.take(3)) {
        final row = find.byKey(ParentWordsScreen.rowKey(p));
        await tester.scrollUntilVisible(row, 100, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(row).dx, greaterThanOrEqualTo(side), reason: '${p.nameEn}: clear of the left inset');
        expect(tester.getTopRight(row).dx, lessThanOrEqualTo(width - side), reason: '${p.nameEn}: clear of the right inset');
      }
    });
  });
}
