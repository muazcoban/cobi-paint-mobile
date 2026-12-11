import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../l10n/app_localizations.dart';
import '../models/coloring_image.dart';
import 'kid_button.dart';
import 'motion.dart';
import 'one_line_label.dart';

/// The word strip (owner request, 10 Dec 2026): when a page is finished, its
/// English name shows big, with the name in the app's language under it when
/// that is not English. The whole strip is one button that says the word
/// again; without a voice it is the word alone.
///
/// It never blocks the page: it sits on the bottom edge of the picture, so
/// the palette, undo and home stay in reach, and the coloring screen closes
/// it on the first touch anywhere else, which still does what it came for.
/// No close button, no timer, no score, no quiz, no "next".
class WordCard extends StatefulWidget {
  const WordCard({
    super.key,
    required this.page,
    required this.languageCode,
    required this.canSpeak,
    required this.onSpeak,
  });

  final ColoringImage page;
  final String languageCode;

  /// False when the word cannot be heard (no offline voice, sound off): the
  /// strip then shows the word only and is not a button.
  final bool canSpeak;
  final VoidCallback onSpeak;

  static const speakKey = ValueKey('word-card-speak');

  /// Phone and tablet heights; the text shrinks to fit at the largest
  /// Dynamic Type sizes instead of growing the strip over the picture.
  static double heightFor(Size screen) => screen.shortestSide >= 600 ? 128 : 88;

  /// The English word as the strip, My Words and Say Together write it: in
  /// lower case, as early reading books print it ("elephant"; a reader of
  /// Turkish takes the capital I of "Ice" for an undotted one), proper nouns
  /// as tool/pages/catalog.json writes them (T-Rex, Earth). Display only:
  /// the voice, the clip key and VoiceOver keep [ColoringImage.nameEn].
  static String wordOf(ColoringImage page) => _lowerFirst(page.nameEn, _keepEn, turkish: false);

  /// The line under the English word: the app's own name for it, or none
  /// when the app is in English or the two are spelt the same (Koala).
  static String? translationOf(ColoringImage page, String languageCode) =>
      languageCode.startsWith('en') || page.name == page.nameEn ? null : _lowerFirst(page.name, _keepTr, turkish: true);

  /// The names catalog.json keeps capitalised; a test holds both sets to it.
  static const _keepEn = {'T-Rex', 'Christmas tree', 'Ferris wheel', 'Earth', 'Milky Way', 'T-shirt'};
  static const _keepTr = {'T-Rex', 'Hindistan cevizi', 'Dünya', 'Samanyolu', 'İngiliz anahtarı'};

  /// Dart's toLowerCase ignores the device's locale, so an English I stays
  /// i; the Turkish line maps its own two capitals (İnek -> inek, I -> ı).
  static String _lowerFirst(String name, Set<String> keep, {required bool turkish}) {
    if (name.isEmpty || keep.contains(name)) return name;
    final first = name[0];
    final lower = turkish ? (const {'İ': 'i', 'I': 'ı'}[first] ?? first.toLowerCase()) : first.toLowerCase();
    return lower + name.substring(1);
  }

  /// The English word for a screen reader: an English voice reads it
  /// whatever the app's language is.
  static AttributedString englishLabel(String word) => AttributedString(
        word,
        attributes: [LocaleStringAttribute(range: TextRange(start: 0, end: word.length), locale: const Locale('en', 'US'))],
      );

  @override
  State<WordCard> createState() => _WordCardState();
}

class _WordCardState extends State<WordCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final word = widget.page.nameEn;
    final shown = WordCard.wordOf(widget.page);
    final translation = WordCard.translationOf(widget.page, widget.languageCode);
    final calm = reduceMotion(context);
    final tablet = MediaQuery.sizeOf(context).shortestSide >= 600;
    final height = WordCard.heightFor(MediaQuery.sizeOf(context));
    final speaker = tablet ? 96.0 : 64.0;

    final strip = AnimatedScale(
      scale: _pressed ? 0.97 : 1,
      duration: const Duration(milliseconds: 100),
      child: Material(
        color: Colors.white,
        elevation: 6,
        shadowColor: Colors.black38,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          // A press shows even with the Silent switch on.
          side: BorderSide(color: const Color(0xFF2D3142), width: _pressed ? 4 : 0, style: _pressed ? BorderStyle.solid : BorderStyle.none),
        ),
        child: SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: (height - speaker) / 2),
            child: Row(
              children: [
                if (widget.canSpeak) ...[
                  Container(
                    width: speaker,
                    height: speaker,
                    decoration: const BoxDecoration(color: Color(0xFFFFD54F), shape: BoxShape.circle),
                    child: Icon(Icons.volume_up_rounded, size: speaker * 0.55, color: const Color(0xFF2D3142)),
                  ),
                  const SizedBox(width: 14),
                ] else
                  const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        flex: 3,
                        child: OneLineLabel(
                          shown,
                          style: TextStyle(
                            fontSize: tablet ? 56 : 34,
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFF2D3142),
                            height: 1.1,
                          ),
                        ),
                      ),
                      if (translation != null)
                        Flexible(
                          flex: 2,
                          child: OneLineLabel(
                            translation,
                            style: TextStyle(
                              fontSize: tablet ? 28 : 20,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF2D3142),
                              height: 1.1,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      // Reduce Motion: a short dissolve instead of the slide.
      duration: Duration(milliseconds: calm ? 150 : 260),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: calm ? child : Transform.translate(offset: Offset(0, (1 - t) * 24), child: child),
      ),
      // One node for a screen reader: the English word in an English voice,
      // the app's own word as the value, "listen again" as the hint.
      child: Semantics(
        key: WordCard.speakKey,
        container: true,
        button: widget.canSpeak,
        attributedLabel: WordCard.englishLabel(word),
        value: translation,
        hint: widget.canSpeak ? l10n.listenAgain : null,
        onTap: widget.canSpeak ? widget.onSpeak : null,
        excludeSemantics: true,
        child: ForgivingTap(
          onPressedChanged: widget.canSpeak ? (pressed) => setState(() => _pressed = pressed) : null,
          onTap: widget.canSpeak ? widget.onSpeak : null,
          child: strip,
        ),
      ),
    );
  }
}
