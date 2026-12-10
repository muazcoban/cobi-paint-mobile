import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/builtin_images.dart';
import '../l10n/app_localizations.dart';
import '../models/coloring_image.dart';
import '../models/saved_artwork.dart';
import '../providers/app_provider.dart';
import '../services/word_voice.dart';
import '../widgets/kid_button.dart';
import '../widgets/one_line_label.dart';
import '../widgets/word_card.dart';
import 'category_screen.dart' show pageThumbnailWidth;
import 'home_screen.dart' show gridColumns;

/// My Words (owner request, 10 Dec 2026): the English words of the pictures
/// the child has finished, each on the child's own picture. A tap says the
/// word. Only the words met so far are here: no total, no empty slots, no
/// "words left", no order to follow (a picture of the Full Version's locked
/// pages would also be a nudge to buy).
class MyWordsScreen extends StatefulWidget {
  const MyWordsScreen({super.key});

  @override
  State<MyWordsScreen> createState() => _MyWordsScreenState();
}

class _MyWordsScreenState extends State<MyWordsScreen> {
  final WordVoice _voice = WordVoice();

  /// Whether each word can be heard, asked once per visit; the device
  /// voice is asked once for all of them, so every tile agrees. A word that
  /// cannot be heard (no offline English voice, sound off) is a picture,
  /// not a button: a tap that answers with nothing would teach "broken" (Ç8).
  late final Future<bool> _deviceVoice = _voice.canSpeakDevice();
  final Map<String, Future<bool>> _canSay = {};

  Future<bool> _canSayFor(ColoringImage page) =>
      _canSay[page.id] ??= _voice.canSay(page, deviceVoice: _deviceVoice);

  @override
  void dispose() {
    unawaited(_voice.stop());
    super.dispose();
  }

  /// A tap says the word; with VoiceOver on, a double tap says it in the
  /// device's speaking voice after VoiceOver has read the card.
  Future<void> _say(ColoringImage page) async {
    if (await _canSayFor(page)) await _voice.say(page);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
                ],
              ),
            ),
            Expanded(
              child: Consumer<AppProvider>(
                builder: (context, app, _) {
                  final words = app.learnedWords;
                  if (words.isEmpty) {
                    // Like an empty My Artworks: nothing to read, one way on.
                    return Center(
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
                    );
                  }
                  final languageCode = Localizations.localeOf(context).languageCode;
                  return LayoutBuilder(
                    builder: (context, constraints) => GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: gridColumns(constraints.maxWidth),
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: 0.78,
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
                            onTap: canSay.data == true ? () => unawaited(_say(page)) : null,
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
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
  const _WordTile({required this.page, required this.artwork, required this.languageCode, required this.onTap});

  final ColoringImage page;
  final SavedArtwork? artwork;
  final String languageCode;

  /// Null when the word cannot be heard: the tile is then not a button.
  final VoidCallback? onTap;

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
    final card = Container(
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
    return Semantics(
      button: tap != null,
      attributedLabel: WordCard.englishLabel(word),
      value: translation,
      onTap: tap,
      excludeSemantics: true,
      child: tap == null ? card : PressableCard(onTap: tap, child: card),
    );
  }
}
