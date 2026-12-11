import 'package:cobi_paint_mobile/data/builtin_images.dart';
import 'package:cobi_paint_mobile/l10n/app_localizations.dart';
import 'package:cobi_paint_mobile/models/coloring_image.dart';
import 'package:cobi_paint_mobile/theme/app_theme.dart';
import 'package:cobi_paint_mobile/widgets/word_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The word strip on the smallest phone, a landscape phone and a 13-inch
/// iPad, with the longest English word and the longest Turkish name, at the
/// usual text size and at the app's 200% cap: it never overflows, never
/// cuts a word, keeps its fixed height and meets the tap target, label and
/// contrast guidelines.
void main() {
  ColoringImage longest(String Function(ColoringImage) name) =>
      builtInImages.where((p) => p.hasWord).reduce((a, b) => name(b).length > name(a).length ? b : a);

  final longEnglish = longest((p) => p.nameEn);
  final longTurkish = longest((p) => p.name);

  Future<void> pumpStrip(WidgetTester tester, {required Size screen, required double scale, required ColoringImage page, required bool canSpeak}) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = screen * 2.0;
    addTearDown(tester.view.reset);
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Placed as the coloring screen places it.
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: WordCard(page: page, languageCode: 'tr', canSpeak: canSpeak, onSpeak: () => taps++),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(WordCard)).height, WordCard.heightFor(screen));
    for (final element in find.descendant(of: find.byType(WordCard), matching: find.byType(RichText)).evaluate()) {
      final paragraph = element.renderObject! as RenderParagraph;
      expect(paragraph.didExceedMaxLines, isFalse, reason: '"${paragraph.text.toPlainText()}" is cut off');
    }
    if (canSpeak) {
      await tester.tap(find.byKey(WordCard.speakKey));
      expect(taps, 1);
    }
  }

  const screens = {'small phone': Size(375, 667), 'landscape phone': Size(667, 375), '13-inch iPad': Size(1032, 1376)};

  for (final MapEntry(key: name, value: screen) in screens.entries) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('$name at ${(scale * 100).round()}% text: the longest words stay whole', (tester) async {
        final handle = tester.ensureSemantics();
        for (final page in [longEnglish, longTurkish]) {
          await pumpStrip(tester, screen: screen, scale: scale, page: page, canSpeak: true);
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await pumpStrip(tester, screen: screen, scale: scale, page: page, canSpeak: false);
        }
        handle.dispose();
      });
    }
  }

  testWidgets('a screen reader hears the English word in English and the Turkish name as its value', (tester) async {
    final handle = tester.ensureSemantics();
    const page = ColoringImage(id: 'a_1', name: 'Fil', nameEn: 'elephant', category: 'a', imagePath: 'assets/pages/a/1.png');
    await pumpStrip(tester, screen: const Size(375, 667), scale: 1, page: page, canSpeak: true);
    final node = tester.getSemantics(find.byKey(WordCard.speakKey));
    final data = node.getSemanticsData();
    expect(data.attributedLabel.string, 'elephant');
    expect(data.attributedLabel.attributes.single, isA<LocaleStringAttribute>());
    expect((data.attributedLabel.attributes.single as LocaleStringAttribute).locale, const Locale('en', 'US'));
    expect(data.value, 'fil');
    expect(data.hint, 'Tekrar dinle');
    expect(data.hasAction(SemanticsAction.tap), isTrue);

    await pumpStrip(tester, screen: const Size(375, 667), scale: 1, page: page, canSpeak: false);
    final quiet = tester.getSemantics(find.byKey(WordCard.speakKey)).getSemanticsData();
    expect(quiet.hasAction(SemanticsAction.tap), isFalse, reason: 'without a voice the word is not a button');
    expect(quiet.hint, isEmpty);
    handle.dispose();
  });
}
