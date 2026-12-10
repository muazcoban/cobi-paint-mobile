import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/builtin_images.dart';
import '../l10n/app_localizations.dart';
import '../models/coloring_image.dart';
import '../models/saved_artwork.dart';
import '../models/user_settings.dart';
import '../providers/app_provider.dart';
import '../services/word_voice.dart';
import '../widgets/kid_button.dart';
import '../widgets/motion.dart';
import '../widgets/one_line_label.dart';
import '../widgets/word_card.dart';
import 'category_screen.dart' show pageThumbnailWidth;
import 'home_screen.dart' show gridColumns;

/// My Words (owner request, 10 Dec 2026): the English words of the pictures
/// the child has finished, each on the child's own picture. A tap says the
/// word. Only the words met so far are here: no total, no empty slots, no
/// "words left", no order to follow (a picture of the Full Version's locked
/// pages would also be a nudge to buy).
///
/// Listen and find (second learning round, 10 Dec 2026): the ear button
/// says one of the words, a word due to come back first ([WordReview]).
/// For the little ones its picture is ringed at once: they look, hear and
/// touch, with nothing to get wrong. For the big ones the ring waits for a
/// second press, so the child can first look for it; recalling a word
/// teaches more than hearing it again (Leonard et al. 2019). Every picture
/// still says its own word when touched; touching the asked one makes it
/// grow once. No score, no rounds, no timer, no next question by itself,
/// no sound or text for a picture that is not the one asked.
class MyWordsScreen extends StatefulWidget {
  const MyWordsScreen({super.key, this.random});

  /// Picks the word the ear button says; tests pass a seeded one.
  final math.Random? random;

  static const listenKey = ValueKey('my-words-listen');

  @override
  State<MyWordsScreen> createState() => _MyWordsScreenState();
}

class _MyWordsScreenState extends State<MyWordsScreen> {
  final WordVoice _voice = WordVoice();
  late final math.Random _random = widget.random ?? math.Random();
  final ScrollController _scroll = ScrollController();

  /// Whether each word can be heard, asked once per visit; the device
  /// voice is asked once for all of them, so every tile agrees. A word that
  /// cannot be heard (no offline English voice, sound off) is a picture,
  /// not a button: a tap that answers with nothing would teach "broken" (Ç8).
  late final Future<bool> _deviceVoice = _voice.canSpeakDevice();
  final Map<String, Future<bool>> _canSay = {};

  /// The words that can be heard, for the ear button; it shows only when
  /// there is one.
  Future<List<ColoringImage>>? _sayable;
  String _sayableFor = '';

  /// Listen and find: the word asked for, whether its picture is ringed,
  /// and the picture just found, which grows once.
  ColoringImage? _asked;
  bool _ringed = false;
  String? _found;
  int _finds = 0;
  String? _lastAsked;

  /// Counts the ear button's presses. A press whose scroll was cut short by
  /// a newer press, or by leaving the screen, says nothing: the word heard
  /// is always the one asked now, never an older one under a new ring.
  int _presses = 0;

  /// The grid's size and columns from its last layout, to bring the asked
  /// picture into view.
  Size _gridSize = Size.zero;
  int _columns = 2;
  static const _tileAspect = 0.78;
  static const _gap = 16.0;

  Future<bool> _canSayFor(ColoringImage page) =>
      _canSay[page.id] ??= _voice.canSay(page, deviceVoice: _deviceVoice);

  Future<List<ColoringImage>> _sayableNow(List<ColoringImage> words) {
    final key = words.map((p) => p.id).join(',');
    if (_sayable == null || key != _sayableFor) {
      _sayableFor = key;
      _sayable = Future.wait([for (final page in words) _canSayFor(page)])
          .then((can) => [for (var i = 0; i < words.length; i++) if (can[i]) words[i]]);
    }
    return _sayable!;
  }

  @override
  void dispose() {
    _scroll.dispose();
    unawaited(_voice.stop());
    super.dispose();
  }

  /// A tap says the word; with VoiceOver on, a double tap says it in the
  /// device's speaking voice after VoiceOver has read the card.
  Future<void> _say(ColoringImage page) async {
    if (await _canSayFor(page)) await _voice.say(page);
  }

  void _tap(AppProvider app, ColoringImage page) {
    if (_asked?.id == page.id) {
      setState(() {
        _asked = null;
        _ringed = false;
        _found = page.id;
        _finds++;
      });
    }
    unawaited(app.hearWord(page));
    unawaited(_say(page));
  }

  /// The ear button: a new word, or, for the big ones, the same word again
  /// with its picture ringed when it was not shown yet.
  Future<void> _listen(AppProvider app, List<ColoringImage> words) async {
    final press = ++_presses;
    final asked = _asked;
    if (asked != null && !_ringed) {
      setState(() => _ringed = true);
      await _bringIntoView(words.indexOf(asked));
      if (!mounted || press != _presses) return;
      // The first press may have been cut short before it was recorded.
      unawaited(app.hearWord(asked));
      await _voice.say(asked);
      return;
    }
    final sayable = await _sayableNow(words);
    if (sayable.isEmpty || !mounted || press != _presses) return;
    // Never the same word twice in a row, when there is another.
    final fresh = sayable.length > 1 ? [for (final p in sayable) if (p.id != _lastAsked) p] : sayable;
    final due = [for (final p in fresh) if (app.isWordDue(p)) p];
    final pool = due.isNotEmpty ? due : fresh;
    final pick = pool[_random.nextInt(pool.length)];
    setState(() {
      _asked = pick;
      _ringed = app.settings.ageMode == AgeMode.little;
      _found = null;
    });
    _lastAsked = pick.id;
    await _bringIntoView(words.indexOf(pick));
    if (!mounted || press != _presses) return;
    unawaited(app.hearWord(pick));
    await _voice.say(pick);
  }

  /// Scrolls just enough for the picture at [index] to be whole on screen:
  /// a child of three does not scroll to look for it.
  Future<void> _bringIntoView(int index) async {
    if (index < 0 || !_scroll.hasClients || _gridSize.isEmpty) return;
    final width = (_gridSize.width - 2 * _gap - _gap * (_columns - 1)) / _columns;
    final height = width / _tileAspect;
    final top = _gap + (index ~/ _columns) * (height + _gap);
    final position = _scroll.position;
    var target = position.pixels;
    if (top < target) {
      target = top - _gap;
    } else if (top + height > target + _gridSize.height) {
      target = top + height + _gap - _gridSize.height;
    }
    target = target.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target == position.pixels) return;
    if (reduceMotion(context)) {
      _scroll.jumpTo(target);
    } else {
      await _scroll.animateTo(target, duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final app = context.watch<AppProvider>();
    final words = app.learnedWords;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  KidButton(
                    icon: Icons.home_rounded,
                    color: const Color(0xFFFFD54F),
                    semanticLabel: l10n.home,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: OneLineLabel(
                      l10n.myWords,
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF2D3142)),
                    ),
                  ),
                  if (words.isNotEmpty)
                    FutureBuilder<List<ColoringImage>>(
                      future: _sayableNow(words),
                      builder: (context, sayable) => (sayable.data?.isNotEmpty ?? false)
                          ? Padding(
                              padding: const EdgeInsets.only(left: 16),
                              child: KidButton(
                                key: MyWordsScreen.listenKey,
                                icon: Icons.hearing_rounded,
                                color: const Color(0xFF4FC3F7),
                                semanticLabel: l10n.hearAWord,
                                onTap: () => unawaited(_listen(app, words)),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
            Expanded(
              child: words.isEmpty
                  // Like an empty My Artworks: nothing to read, one way on.
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.abc_rounded, size: 140, color: Color(0xFF4FC3F7)),
                          const SizedBox(height: 16),
                          KidButton(
                            icon: Icons.palette_rounded,
                            size: 96,
                            color: const Color(0xFF43A047),
                            iconColor: Colors.white,
                            semanticLabel: l10n.startColoring,
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                        ],
                      ),
                    )
                  : _grid(context, app, words),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(BuildContext context, AppProvider app, List<ColoringImage> words) {
    final languageCode = Localizations.localeOf(context).languageCode;
    final calm = reduceMotion(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _gridSize = constraints.biggest;
        _columns = gridColumns(constraints.maxWidth);
        return GridView.builder(
          controller: _scroll,
          padding: const EdgeInsets.all(_gap),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _columns,
            crossAxisSpacing: _gap,
            mainAxisSpacing: _gap,
            childAspectRatio: _tileAspect,
          ),
          itemCount: words.length,
          itemBuilder: (context, index) {
            final page = words[index];
            return FutureBuilder<bool>(
              future: _canSayFor(page),
              builder: (context, canSay) => _WordTile(
                page: page,
                artwork: latestArtworkFor(app.savedArtworks, page),
                languageCode: languageCode,
                ringed: _ringed && _asked?.id == page.id,
                found: _found == page.id && !calm ? _finds : null,
                onTap: canSay.data == true ? () => _tap(app, page) : null,
              ),
            );
          },
        );
      },
    );
  }
}

/// The newest picture the child coloured of [page] or of another page with
/// the same English word; null when it was deleted.
SavedArtwork? latestArtworkFor(List<SavedArtwork> artworks, ColoringImage page) {
  SavedArtwork? latest;
  final word = page.nameEn.toLowerCase();
  for (final artwork in artworks) {
    final same = artwork.originalImageId == page.id || _wordsById[artwork.originalImageId] == word;
    if (same && (latest == null || artwork.updatedAt.isAfter(latest.updatedAt))) latest = artwork;
  }
  return latest;
}

/// English words of the bundled pages by page id, for the pages that share
/// a word (two whales, two sunrises).
final Map<String, String> _wordsById = {
  for (final page in builtInImages) page.id: page.nameEn.toLowerCase(),
};

class _WordTile extends StatelessWidget {
  const _WordTile({
    required this.page,
    required this.artwork,
    required this.languageCode,
    required this.ringed,
    required this.found,
    required this.onTap,
  });

  final ColoringImage page;
  final SavedArtwork? artwork;
  final String languageCode;

  /// The word the ear button asked for: a thick ring and the ear badge, so
  /// it never rests on colour alone.
  final bool ringed;

  /// Which find this is, when this picture was just found: it grows once.
  /// Null otherwise and with Reduce Motion.
  final int? found;

  /// Null when the word cannot be heard: the tile is then not a button.
  final VoidCallback? onTap;

  static const _ring = Color(0xFFFFB300);

  @override
  Widget build(BuildContext context) {
    final storage = context.read<AppProvider>().storageService;
    final picture = artwork;
    final file = picture == null
        ? null
        : storage.resolveArtworkFile(picture.thumbnailPath.isNotEmpty ? picture.thumbnailPath : picture.savedImagePath);
    final translation = WordCard.translationOf(page, languageCode);
    final word = page.nameEn;
    final shown = WordCard.wordOf(page);
    final tap = onTap;
    Widget card = Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Expanded(
            child: file != null
                ? Image.file(
                    file,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        Image.asset(page.imagePath, fit: BoxFit.contain, cacheWidth: pageThumbnailWidth),
                  )
                : Image.asset(page.imagePath, fit: BoxFit.contain, cacheWidth: pageThumbnailWidth),
          ),
          const SizedBox(height: 6),
          OneLineLabel(
            shown,
            center: true,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF2D3142)),
          ),
          if (translation != null)
            OneLineLabel(
              translation,
              center: true,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF5D6470)),
            ),
        ],
      ),
    );
    if (ringed) {
      card = Stack(
        children: [
          card,
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _ring, width: 6),
                ),
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(color: _ring, shape: BoxShape.circle),
              child: const Icon(Icons.hearing_rounded, size: 26, color: Color(0xFF2D3142)),
            ),
          ),
        ],
      );
    }
    final times = found;
    if (times != null) {
      card = TweenAnimationBuilder<double>(
        key: ValueKey('found-$times'),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 450),
        builder: (context, t, child) => Transform.scale(scale: 1 + 0.08 * math.sin(math.pi * t), child: child),
        child: card,
      );
    }
    return Semantics(
      button: tap != null,
      selected: ringed,
      attributedLabel: WordCard.englishLabel(word),
      value: translation,
      onTap: tap,
      excludeSemantics: true,
      child: tap == null ? card : PressableCard(onTap: tap, child: card),
    );
  }
}
