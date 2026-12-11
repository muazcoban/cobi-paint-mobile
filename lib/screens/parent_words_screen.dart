import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/coloring_image.dart';
import '../models/saved_artwork.dart';
import '../providers/app_provider.dart';
import '../services/sound_service.dart';
import '../services/voice_service.dart';
import '../services/word_voice.dart';
import '../theme/app_theme.dart';
import '../widgets/one_line_label.dart';
import '../widgets/word_card.dart';
import 'category_screen.dart' show pageThumbnailWidth;
import 'my_words_screen.dart' show latestArtworkFor;

/// Say Together (second learning round, 10 Dec 2026): the English words the
/// child has met, for a grown-up to say with the child. A child learns
/// little from a screen alone; a parent who uses it with them and asks
/// questions makes up for it. So this is a list to read from, nothing more:
/// no total, no count, no date, no streak, no chart, no badge, no export,
/// no share, no reminder and no Full Version offer.
///
/// It opens from the Parents area, so the `GrownUpAreaGuard` on that route
/// closes it too when the app goes to the background.
class ParentWordsScreen extends StatefulWidget {
  const ParentWordsScreen({super.key});

  static ValueKey<String> rowKey(ColoringImage page) => ValueKey('say-together-${page.id}');

  @override
  State<ParentWordsScreen> createState() => _ParentWordsScreenState();
}

/// The words that can be heard, and whether this is the last answer of the
/// visit (false while a "no" from the device voice waits to be asked again).
typedef _Sayable = ({Set<String> ids, bool last});

class _ParentWordsScreenState extends State<ParentWordsScreen> {
  final WordVoice _voice = WordVoice();

  /// At most this many words under "Good to say today". An update brings
  /// back every word met before reviews were kept, all of them due, and a
  /// long list under that heading reads as a to-do pile; the rest wait under
  /// "Other words". No number is shown for either.
  static const _dueShown = 5;

  /// How long a slow speech engine gets before it is asked once more.
  static const _askAgainAfter = Duration(milliseconds: 1500);

  /// The page content stays a readable width on an iPad.
  static const _maxContentWidth = 640.0;

  /// The order is taken once, when the page opens: a word played here may
  /// stop being due, and the list must not jump under the parent's finger.
  late final List<ColoringImage> _words;
  late final List<ColoringImage> _due;
  late final List<ColoringImage> _others;

  /// Which words can be heard, asked when the page opens. On Android the
  /// list is often the first speech request of the process, and an engine
  /// that starts slowly answers no (time-out) at first; `SpeechService`
  /// forgets a no, so it is asked once more after [_askAgainAfter]. This is
  /// re-assigned for that one retry only.
  late Future<_Sayable> _sayable;
  Timer? _askAgain;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppProvider>();
    _words = app.learnedWordsDueFirst;
    _due = [for (final page in _words) if (app.isWordDue(page)) page].take(_dueShown).toList();
    _others = [for (final page in _words) if (!_due.contains(page)) page];
    _sayable = _whichCanBeSaid(mayAskAgain: true);
  }

  /// The parent's switches: with either off nothing is heard, whatever the
  /// device has.
  static bool get _switchesOn => SoundService().soundEnabled && VoiceService().enabled;

  Future<_Sayable> _whichCanBeSaid({required bool mayAskAgain}) async {
    // The device voice is asked once for every word, so all rows agree.
    final deviceVoice = _voice.canSpeakDevice();
    final can = await Future.wait([for (final page in _words) _voice.canSay(page, deviceVoice: deviceVoice)]);
    final ids = {for (var i = 0; i < _words.length; i++) if (can[i]) _words[i].id};
    final askAgain = mayAskAgain && ids.length < _words.length && _switchesOn && !await deviceVoice;
    if (!askAgain || !mounted) return (ids: ids, last: true);
    _askAgain = Timer(_askAgainAfter, () {
      if (!mounted) return;
      setState(() {
        _sayable = _whichCanBeSaid(mayAskAgain: false);
      });
    });
    return (ids: ids, last: false);
  }

  @override
  void dispose() {
    _askAgain?.cancel();
    unawaited(_voice.stop());
    super.dispose();
  }

  void _play(AppProvider app, ColoringImage page) {
    unawaited(app.hearWord(page));
    unawaited(_voice.say(page));
  }

  /// Why nothing can be heard. A switch the parent turned off is their own
  /// choice, not a missing voice, so the note names the switch.
  static String _silentNote(AppLocalizations l10n) {
    if (!SoundService().soundEnabled) return l10n.sayTogetherSoundOff;
    if (!VoiceService().enabled) return l10n.sayTogetherNamesOff;
    return l10n.sayTogetherNoVoice;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final app = context.watch<AppProvider>();
    final languageCode = Localizations.localeOf(context).languageCode;
    return Scaffold(
      appBar: AppBar(title: OneLineLabel(l10n.sayTogether)),
      // Clear of the notch and the rounded corners in landscape; the list
      // still scrolls under the home indicator and ends above it.
      body: SafeArea(
        top: false,
        bottom: false,
        child: FutureBuilder<_Sayable>(
          future: _sayable,
          builder: (context, snapshot) {
            // Until the answer comes there are no buttons and no note, so
            // the note never flashes on a device that has a voice. While a
            // slow engine is asked again the rows keep the first answer
            // (words with a recorded clip) and the note still waits.
            final answer = snapshot.data;
            final sayable = answer?.ids;
            Widget row(ColoringImage page) => _WordRow(
                  key: ParentWordsScreen.rowKey(page),
                  page: page,
                  artwork: latestArtworkFor(app.savedArtworks, page),
                  languageCode: languageCode,
                  onPlay: (sayable?.contains(page.id) ?? false) ? () => _play(app, page) : null,
                );
            final items = <WidgetBuilder>[
              (_) => Text(l10n.sayTogetherIntro, style: const TextStyle(fontSize: 16, height: 1.5, color: AppTheme.textPrimary)),
              if (answer != null && answer.last && answer.ids.isEmpty) (_) => _NoVoiceNote(_silentNote(l10n)),
              if (_due.isNotEmpty) (_) => _Heading(l10n.sayTogetherDue),
              for (final page in _due) (_) => row(page),
              // "Other words" only means something under the due ones; alone
              // it would hang in the air, so a list with nothing due has no heading.
              if (_due.isNotEmpty && _others.isNotEmpty) (_) => _Heading(l10n.sayTogetherOthers),
              for (final page in _others) (_) => row(page),
            ];
            // The whole width scrolls; the content keeps a readable width
            // in the middle on an iPad.
            return ListView.builder(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
              itemCount: items.length,
              itemBuilder: (context, index) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                  child: SizedBox(width: double.infinity, child: items[index](context)),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 4),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
        ),
      ),
    );
  }
}

class _NoVoiceNote extends StatelessWidget {
  const _NoVoiceNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(child: Icon(Icons.info_outline_rounded, color: AppTheme.textPrimary)),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: const TextStyle(fontSize: 16, height: 1.4, color: AppTheme.textPrimary))),
            ],
          ),
        ),
      ),
    );
  }
}

/// One word: the child's own picture, the word, the app's name for it, and
/// a play button when it can be heard. The whole row, play button included,
/// is one stop for a screen reader (the English word in an English voice,
/// the app's word as the value, "Listen" as the hint): the row and the
/// button do the same thing, and two stops per word would double the swipes.
class _WordRow extends StatelessWidget {
  const _WordRow({
    super.key,
    required this.page,
    required this.artwork,
    required this.languageCode,
    required this.onPlay,
  });

  final ColoringImage page;
  final SavedArtwork? artwork;
  final String languageCode;

  /// Null when the word cannot be heard: the row is then not a button and
  /// has no play button, so nothing answers a tap with silence.
  final VoidCallback? onPlay;

  static const _pictureSize = 56.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final translation = WordCard.translationOf(page, languageCode);
    final play = onPlay;
    // The words stay whole at every Dynamic Type size: a word broken in the
    // middle is the wrong word to read aloud, so it shrinks to fit instead.
    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _picture(context),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                OneLineLabel(
                  WordCard.wordOf(page),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                ),
                if (translation != null)
                  OneLineLabel(
                    translation,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF5D6470)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    // The node spans the play button too, so touching the button with
    // VoiceOver lands on the word; the button's own node is left out.
    return Semantics(
      container: true,
      button: play != null,
      attributedLabel: WordCard.englishLabel(page.nameEn),
      value: translation,
      hint: play != null ? l10n.listen : null,
      onTap: play,
      excludeSemantics: true,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: play,
              excludeFromSemantics: true,
              borderRadius: BorderRadius.circular(12),
              child: body,
            ),
          ),
          if (play != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ExcludeSemantics(
                child: IconButton.filled(
                  onPressed: play,
                  tooltip: l10n.listen,
                  iconSize: 28,
                  constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD54F),
                    foregroundColor: AppTheme.textPrimary,
                  ),
                  icon: const Icon(Icons.volume_up_rounded),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _picture(BuildContext context) {
    final storage = context.read<AppProvider>().storageService;
    final picture = artwork;
    final file = picture == null
        ? null
        : storage.resolveArtworkFile(picture.thumbnailPath.isNotEmpty ? picture.thumbnailPath : picture.savedImagePath);
    // The bundled page when the child's picture was deleted or is unreadable.
    final fallback = Image.asset(page.imagePath, fit: BoxFit.contain, cacheWidth: pageThumbnailWidth);
    return Container(
      width: _pictureSize,
      height: _pictureSize,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x1F2D3142)),
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(4),
      child: file == null
          ? fallback
          : Image.file(
              file,
              fit: BoxFit.contain,
              cacheWidth: pageThumbnailWidth,
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
    );
  }
}
