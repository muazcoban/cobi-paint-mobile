import 'dart:io';

import 'package:cobi_paint_mobile/data/builtin_images.dart';
import 'package:cobi_paint_mobile/engine/document/coloring_document.dart';
import 'package:cobi_paint_mobile/engine/document/page_progress.dart';
import 'package:cobi_paint_mobile/engine/region/label_map.dart';
import 'package:cobi_paint_mobile/main.dart';
import 'package:cobi_paint_mobile/models/coloring_image.dart';
import 'package:cobi_paint_mobile/models/user_settings.dart';
import 'package:cobi_paint_mobile/providers/app_provider.dart';
import 'package:cobi_paint_mobile/screens/coloring_screen.dart';
import 'package:cobi_paint_mobile/screens/my_words_screen.dart';
import 'package:cobi_paint_mobile/services/sound_service.dart';
import 'package:cobi_paint_mobile/services/speech_service.dart';
import 'package:cobi_paint_mobile/services/storage_service.dart';
import 'package:cobi_paint_mobile/widgets/kid_button.dart';
import 'package:cobi_paint_mobile/widgets/one_line_label.dart';
import 'package:cobi_paint_mobile/widgets/paint_canvas.dart';
import 'package:cobi_paint_mobile/widgets/word_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The word card (owner request, 10 Dec 2026) on a real page, with the real
/// screens, engine and storage in a temporary folder (see app_test.dart).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  const speechChannel = MethodChannel('cobi.paint/speech.word_card_test');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> spoken;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SoundService.disabled = true;
    dir = Directory.systemTemp.createTempSync('cobi_word_card_test');
    spoken = [];
    SpeechService.instance = SpeechService(channel: speechChannel);
    // No offline English voice unless a test installs one.
    messenger.setMockMethodCallHandler(speechChannel, (call) async => false);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(speechChannel, null);
    SpeechService.instance = SpeechService();
    dir.deleteSync(recursive: true);
  });

  /// An offline English voice on the device.
  void withVoice() {
    messenger.setMockMethodCallHandler(speechChannel, (call) async {
      if (call.method == 'speak') spoken.add(call);
      return call.method != 'stop';
    });
  }

  AppProvider provider() => AppProvider(
        storage: StorageService(documentsDirectory: () async => Directory('${dir.path}/docs')..createSync()),
        cacheDirectory: () async => Directory('${dir.path}/cache')..createSync(),
      );

  Future<void> settle(WidgetTester tester, bool Function() done, {String reason = 'in time', int rounds = 240}) async {
    for (var i = 0; i < rounds && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: reason);
  }

  Future<void> openFirstPage(WidgetTester tester, AppProvider app, {String home = 'Animals', String food = 'Food'}) async {
    await tester.pumpWidget(CobiPaintApp(app: app));
    await settle(tester, () => app.isInitialized, reason: 'the provider read its folders');
    await settle(tester, () => find.text(home).evaluate().isNotEmpty, reason: 'the home screen');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(food));
    await tester.pumpAndSettle();
    await tester.tap(find.text(food));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PressableCard).hitTestable().first);
    await settle(tester, () => find.byType(PaintCanvas).evaluate().isNotEmpty, reason: 'the page loaded');
    await tester.pumpAndSettle();
  }

  ColoringDocument document(WidgetTester tester) => tester.widget<PaintCanvas>(find.byType(PaintCanvas)).document;

  ColoringImage page(WidgetTester tester) => tester.widget<ColoringScreen>(find.byType(ColoringScreen)).image;

  Future<void> tapPage(WidgetTester tester, ({int x, int y}) at) async {
    final rect = tester.getRect(find.byType(PaintCanvas));
    final map = document(tester).map;
    final scale = rect.width / map.width;
    await tester.tapAt(rect.topLeft + Offset((at.x + 0.5) * scale, (at.y + 0.5) * scale));
    await tester.pump();
  }

  ({int x, int y}) inside(LabelMap map, int label) {
    final r = map.region(label);
    final cx = (r.left + r.right) ~/ 2, cy = (r.top + r.bottom) ~/ 2;
    ({int x, int y})? best;
    var bestDistance = 1 << 40;
    for (var y = r.top; y <= r.bottom; y += 2) {
      for (var x = r.left; x <= r.right; x += 2) {
        if (map.labelAt(x, y) != label) continue;
        const d = 4;
        if (map.labelAt(x + d, y) != label ||
            map.labelAt(x - d, y) != label ||
            map.labelAt(x, y + d) != label ||
            map.labelAt(x, y - d) != label) {
          continue;
        }
        final distance = (x - cx) * (x - cx) + (y - cy) * (y - cy);
        if (distance < bestDistance) {
          bestDistance = distance;
          best = (x: x, y: y);
        }
      }
    }
    return best!;
  }

  List<int> toPaint(LabelMap map) {
    final background = PageProgress.backgroundLabel(map);
    final finger = (map.width * 0.1) * (map.height * 0.1);
    return [
      for (var label = 1; label <= map.regionCount; label++)
        if (label != background && map.region(label).area >= finger) label,
    ];
  }

  Future<void> finishPage(WidgetTester tester) async {
    final doc = document(tester);
    for (final label in toPaint(doc.map)) {
      await tapPage(tester, inside(doc.map, label));
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(PageProgress.of(doc).isComplete, isTrue);
  }

  testWidgets('a finished page shows its English word after the confetti and keeps it in My Words', (tester) async {
    final app = provider();
    await openFirstPage(tester, app);
    final shown = page(tester);
    await finishPage(tester);

    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(WordCard), findsNothing, reason: 'the confetti falls first');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(WordCard), findsOneWidget);
    expect(find.text(WordCard.wordOf(shown)), findsOneWidget);
    expect(find.text(shown.name), findsNothing, reason: 'an English app shows the word only');
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing, reason: 'no voice on this device: the word only');
    expect(app.learnedWords.map((p) => p.id), [shown.id]);

    // The card never covers a control: undo still works, and the touch
    // that reaches it closes the card on the way.
    final doc = document(tester);
    expect(tester.getRect(find.byType(WordCard)).overlaps(tester.getRect(find.bySemanticsLabel('Undo'))), isFalse);
    final revision = doc.revision;
    await tester.tap(find.bySemanticsLabel('Undo'));
    await tester.pumpAndSettle();
    expect(find.byType(WordCard), findsNothing);
    expect(doc.revision, isNot(revision), reason: 'the tap that closed the card undid the last fill');
  });

  testWidgets('a Turkish app shows the Turkish name under the word and says the word with an offline voice',
      (tester) async {
    SharedPreferences.setMockInitialValues({'selected_locale': 'tr'});
    withVoice();
    final app = provider();
    await openFirstPage(tester, app, home: 'Hayvanlar', food: 'Yiyecekler');
    final shown = page(tester);
    await finishPage(tester);
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(WordCard.wordOf(shown)), findsOneWidget);
    final translation = WordCard.translationOf(shown, 'tr');
    if (translation != null) expect(find.text(translation), findsOneWidget);
    expect(spoken.map((c) => (c.arguments as Map)['text']), [shown.nameEn], reason: 'said once when it comes');
    expect((spoken.single.arguments as Map)['language'], 'en-US');

    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.volume_up_rounded));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text(WordCard.wordOf(shown)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(spoken, hasLength(3), reason: 'the whole strip says it again: the speaker and the word');
    expect(find.byType(WordCard), findsOneWidget, reason: 'listening again keeps the card');

    // No close button: the first touch anywhere else closes it.
    final canvas = tester.getRect(find.byType(PaintCanvas));
    await tester.tapAt(canvas.topCenter + const Offset(0, 4));
    await tester.pumpAndSettle();
    expect(find.byType(WordCard), findsNothing);
  });

  testWidgets('with the Parents switch off there is no card and no word is kept', (tester) async {
    final app = provider();
    await openFirstPage(tester, app);
    await app.updateSettings(app.settings.copyWith(wordCard: false));
    await finishPage(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(WordCard), findsNothing);
    expect(app.learnedWords, isEmpty);
  });

  testWidgets('the Parents switch also hides My Words from the home screen', (tester) async {
    SharedPreferences.setMockInitialValues({
      'learned_words': [builtInImages.first.id],
    });
    final app = provider();
    await tester.pumpWidget(CobiPaintApp(app: app));
    await settle(tester, () => app.isInitialized, reason: 'the provider read its folders');
    await settle(tester, () => find.text('Animals').evaluate().isNotEmpty, reason: 'the home screen');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('My Words'), 300);
    expect(find.text('My Words'), findsOneWidget);

    await app.updateSettings(app.settings.copyWith(wordCard: false));
    await tester.pumpAndSettle();
    expect(find.text('My Words'), findsNothing);
  });

  testWidgets('an undo before the card comes means no card', (tester) async {
    final app = provider();
    await openFirstPage(tester, app);
    await finishPage(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('Undo'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(WordCard), findsNothing);
    expect(app.learnedWords, isEmpty);
  });

  testWidgets('My Words: the card comes after the categories, a tile says its word', (tester) async {
    withVoice();
    final app = provider();
    await openFirstPage(tester, app);
    final shown = page(tester);
    await finishPage(tester);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    spoken.clear();

    await tester.tap(find.bySemanticsLabel('Home'));
    await settle(tester, () => find.byType(PaintCanvas).evaluate().isEmpty, reason: 'back in the category');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Home'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('My Words'), 300);
    await tester.pumpAndSettle();
    final words = tester.getRect(find.text('My Words'));
    final celebrations = tester.getRect(find.text('Celebrations'));
    expect(words.top >= celebrations.top, isTrue, reason: 'My Words never moves a category card');
    await tester.tap(find.text('My Words'));
    await tester.pumpAndSettle();

    expect(find.byType(MyWordsScreen), findsOneWidget);
    expect(find.text(WordCard.wordOf(shown)), findsOneWidget);
    await tester.tap(find.text(WordCard.wordOf(shown)));
    await tester.pumpAndSettle();
    expect(spoken.map((c) => (c.arguments as Map)['text']), [shown.nameEn]);

    final handle = tester.ensureSemantics();
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('My Words on the smallest phone at the largest text size: every word whole', (tester) async {
    final words = builtInImages.where((p) => p.hasWord).toList()
      ..sort((a, b) => b.nameEn.length.compareTo(a.nameEn.length));
    SharedPreferences.setMockInitialValues({
      'learned_words': [for (final p in words.take(12)) p.id],
    });
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(750, 1334);
    tester.platformDispatcher.textScaleFactorTestValue = 3.12;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = provider();
    await tester.pumpWidget(CobiPaintApp(app: app));
    await settle(tester, () => app.isInitialized, reason: 'the provider read its folders');
    await settle(tester, () => find.text('My Words').evaluate().isNotEmpty || find.text('Animals').evaluate().isNotEmpty,
        reason: 'the home screen');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('My Words'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Words'));
    await tester.pumpAndSettle();
    expect(find.byType(MyWordsScreen), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      expect(tester.takeException(), isNull);
      for (final element in find.byType(RichText).evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        expect(paragraph.didExceedMaxLines, isFalse, reason: '"${paragraph.text.toPlainText()}" is cut off');
      }
      await tester.drag(find.byType(GridView), const Offset(0, -400));
      await tester.pumpAndSettle();
    }
  });

  // Listen and find on the narrowest phone, 320 x 568 pt (iPhone SE, first
  // generation): the ring, the ear badge and the waiting ear button must not
  // push a word out of its card or cover a letter.
  for (final locale in const ['en', 'tr']) {
    for (final mode in AgeMode.values) {
      for (final scale in const [1.0, 3.12]) {
        testWidgets('My Words with the ring at 320 pt, $locale, ${mode.name}, text x$scale: every word whole',
            (tester) async {
          final words = builtInImages.where((p) => p.hasWord).toList()
            ..sort((a, b) => b.nameEn.length.compareTo(a.nameEn.length));
          SharedPreferences.setMockInitialValues({
            'learned_words': [for (final p in words.take(6)) p.id],
            if (locale == 'tr') 'selected_locale': 'tr',
          });
          withVoice();
          tester.view.devicePixelRatio = 2.0;
          tester.view.physicalSize = const Size(640, 1136);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final title = locale == 'tr' ? 'Kelimelerim' : 'My Words';
          final animals = locale == 'tr' ? 'Hayvanlar' : 'Animals';
          final app = provider();
          await tester.pumpWidget(CobiPaintApp(app: app));
          await settle(tester, () => app.isInitialized, reason: 'the provider read its folders');
          await app.setAgeMode(mode);
          await settle(tester, () => find.text(title).evaluate().isNotEmpty || find.text(animals).evaluate().isNotEmpty,
              reason: 'the home screen');
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.text(title), 300);
          await tester.pumpAndSettle();
          await tester.tap(find.text(title));
          await tester.pumpAndSettle();
          await settle(tester, () => find.byKey(MyWordsScreen.listenKey).evaluate().isNotEmpty, reason: 'the ear button');
          await tester.pumpAndSettle();

          final badge = find.descendant(of: find.byType(GridView), matching: find.byIcon(Icons.hearing_rounded));
          final tile = find.ancestor(of: badge, matching: find.byType(PressableCard));
          final labels = find.descendant(
            of: find.descendant(of: tile, matching: find.byType(OneLineLabel)),
            matching: find.byType(RichText),
          );
          var rings = 0;
          for (var press = 1; press <= 4; press++) {
            await tester.tap(find.byKey(MyWordsScreen.listenKey));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'press $press');
            for (final element in find.byType(RichText).evaluate()) {
              final paragraph = element.renderObject! as RenderParagraph;
              expect(paragraph.didExceedMaxLines, isFalse,
                  reason: 'press $press: "${paragraph.text.toPlainText()}" is cut off');
            }
            if (badge.evaluate().isNotEmpty) {
              rings++;
              final card = tester.getRect(tile);
              final ear = tester.getRect(badge);
              expect(labels, findsAtLeast(1));
              for (var i = 0; i < labels.evaluate().length; i++) {
                final text = tester.getRect(labels.at(i));
                final name = (labels.evaluate().elementAt(i).widget as RichText).text.toPlainText();
                expect(
                  text.left >= card.left - 0.5 &&
                      text.right <= card.right + 0.5 &&
                      text.top >= card.top - 0.5 &&
                      text.bottom <= card.bottom + 0.5,
                  isTrue,
                  reason: 'press $press: "$name" $text inside its ringed card $card',
                );
                expect(text.overlaps(ear), isFalse, reason: 'press $press: the ear badge covers no letter of "$name"');
              }
            }
            // A child's next press comes after the ear button's pause.
            await tester.pump(const Duration(milliseconds: 800));
          }
          expect(rings, mode == AgeMode.little ? 4 : 2, reason: 'little rings at once, big on every second press');
        });
      }
    }
  }

  testWidgets('with VoiceOver on the device voice stays quiet and VoiceOver\'s undo closes the card', (tester) async {
    withVoice();
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      accessibleNavigation: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final handle = tester.ensureSemantics();
    final app = provider();
    await openFirstPage(tester, app);
    await finishPage(tester);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(WordCard), findsOneWidget);
    expect(spoken, isEmpty, reason: 'VoiceOver reads the word; the two never talk at once');

    // A VoiceOver double tap is a semantics action, not a touch outside the card.
    tester.semantics.tap(find.semantics.byLabel('Undo'));
    await tester.pumpAndSettle();
    expect(find.byType(WordCard), findsNothing);
    handle.dispose();
  });

  testWidgets('with the sound off the card shows the word without the speaker and says nothing', (tester) async {
    withVoice();
    final app = provider();
    await openFirstPage(tester, app);
    SoundService().setSoundEnabled(false);
    addTearDown(() => SoundService().setSoundEnabled(true));
    final shown = page(tester);
    await finishPage(tester);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(WordCard.wordOf(shown)), findsOneWidget);
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
    await tester.tap(find.text(WordCard.wordOf(shown)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(spoken, isEmpty);
  });

  testWidgets('My Words without an English voice: the tiles are pictures, not buttons', (tester) async {
    final pages = builtInImages.where((p) => p.hasWord).take(40).toList();
    final first = pages.first;
    SharedPreferences.setMockInitialValues({
      'learned_words': [for (final p in pages) p.id],
    });
    final asked = <String>[];
    messenger.setMockMethodCallHandler(speechChannel, (call) async {
      asked.add(call.method);
      return false;
    });
    final handle = tester.ensureSemantics();
    final app = provider();
    await tester.pumpWidget(CobiPaintApp(app: app));
    await settle(tester, () => app.isInitialized, reason: 'the provider read its folders');
    await settle(tester, () => find.text('Animals').evaluate().isNotEmpty, reason: 'the home screen');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('My Words'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Words'));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.text(WordCard.wordOf(first))),
      containsSemantics(label: first.nameEn, isButton: false, hasTapAction: false),
    );
    await tester.tap(find.text(WordCard.wordOf(first)));
    await tester.pumpAndSettle();
    expect(asked, isNot(contains('speak')));

    // Tiles scrolled into view do not ask again: one answer for the visit.
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(GridView), const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    expect(asked.where((m) => m == 'canSpeak'), hasLength(1));
    handle.dispose();
  });
}
