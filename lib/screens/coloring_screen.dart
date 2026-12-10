import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/stickers.dart';
import '../engine/document/coloring_document.dart';
import '../engine/document/stroke.dart';
import '../engine/document/page_progress.dart';
import '../engine/region/label_map.dart';
import '../l10n/app_localizations.dart';
import '../models/coloring_image.dart';
import '../models/saved_artwork.dart';
import '../models/user_settings.dart';
import '../providers/app_provider.dart';
import '../services/haptics.dart';
import '../services/sound_service.dart';
import '../services/system_gestures.dart';
import '../services/voice_service.dart';
import '../services/word_voice.dart';
import '../widgets/celebration.dart';
import '../widgets/idle_hint.dart';
import '../widgets/kid_button.dart';
import '../widgets/kid_metrics.dart';
import '../widgets/kid_palette.dart';
import '../widgets/liveliness.dart';
import '../widgets/motion.dart';
import '../widgets/paint_canvas.dart';
import '../widgets/word_card.dart';
import 'coloring/artwork_autosaver.dart';

/// Nine clearly different colours for Minik mode; the eraser is the tenth cell.
const littlePalette = <Color>[
  Color(0xFFE53935),
  Color(0xFFFB8C00),
  Color(0xFFFDD835),
  Color(0xFF43A047),
  Color(0xFF1E88E5),
  Color(0xFF8E24AA),
  Color(0xFFEC407A),
  Color(0xFF8D6E63),
  Color(0xFF212121),
];

/// Büyük mode adds lighter, darker and neutral colours, and two warm tones
/// (caramel and cocoa) so that with peach and brown every child finds the
/// colours of the people they know (8 Nov 2026).
const bigPalette = <Color>[
  ...littlePalette,
  Color(0xFF4FC3F7),
  Color(0xFFAED581),
  Color(0xFFFFAB91),
  Color(0xFFFFF59D),
  Color(0xFF283593),
  Color(0xFF2E7D32),
  Color(0xFF9E9E9E),
  Color(0xFFD9A066),
  Color(0xFF5D4037),
];

/// Brush diameters as a share of the page's shorter side.
const _brushSteps = [0.025, 0.05, 0.09];

/// Brushes only Büyük cycles through; Minik keeps to the ones whose mark a
/// three-year-old reads at a glance.
const _bigOnlyBrushes = {BrushKind.crayon, BrushKind.neon};

/// Sticker widths as a share of the page's shorter side; Minik uses the
/// middle one.
const _stickerSteps = [0.12, 0.18, 0.26];

final _stickerCodes = [for (final s in stickers) s.code];

class ColoringScreen extends StatefulWidget {
  final ColoringImage image;
  final SavedArtwork? existingArtwork;

  const ColoringScreen({super.key, required this.image, this.existingArtwork});

  @override
  State<ColoringScreen> createState() => _ColoringScreenState();
}

class _ColoringScreenState extends State<ColoringScreen> with WidgetsBindingObserver, UndoManagerClient {
  final SoundService _sound = SoundService();

  ColoringDocument? _document;
  ui.Image? _page;
  ArtworkAutosaver? _saver;
  bool _failed = false;
  bool _leaving = false;
  int _revisionAtOpen = 0;

  CanvasTool _tool = CanvasTool.fill;
  BrushKind _brush = BrushKind.marker;
  bool _celebrated = false;

  /// Moves the finished picture (council P8, 8 Nov 2026); a touch settles it.
  final LivelinessController _liveliness = LivelinessController();

  /// The breath waits for the last fill's reveal; a touch in between cancels it.
  Timer? _livelinessTimer;

  /// The finished page's English word (owner request, 10 Dec 2026): the
  /// card comes up after the confetti and stays until a touch elsewhere.
  final WordVoice _wordVoice = WordVoice();
  Timer? _wordTimer;
  bool _showWord = false;
  bool _wordCanSpeak = false;

  /// How the bucket fills (council P9, 8 Nov 2026): plain, dots, stripes or
  /// rainbow; a new page starts plain.
  FillPattern _pattern = FillPattern.solid;
  Timer? _hintTimer;
  Offset? _hintAt;
  Color _color = littlePalette.first;
  int _brushStep = 1;

  /// Mirror copies per stroke on the free drawing page (see [symmetryWays]).
  int _symmetry = 1;

  /// The sticker the next stamp uses; the brush button shows it.
  int _stickerIndex = 0;

  /// The age mode the last build saw; Büyük hands undo to the system.
  bool _big = false;

  /// The Parents setting that finishes almost coloured regions.
  bool _autoComplete = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A blank page is for drawing, so the brush is in hand from the start.
    if (widget.image.freeDraw) _tool = CanvasTool.marker;
    unawaited(_load());
    unawaited(_sound.preload());
    unawaited(SystemGestures.deferEdgeGestures(true));
    // An Android speech engine takes a moment to start: asking now has it
    // ready by the time the page is finished.
    if (widget.image.hasWord && context.read<AppProvider>().settings.wordCard) {
      unawaited(_wordVoice.canSay(widget.image));
    }
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _livelinessTimer?.cancel();
    // A word still being said stops with the page, not on the next screen.
    if (_wordTimer != null) unawaited(_wordVoice.stop());
    _wordTimer?.cancel();
    _liveliness.dispose();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(SystemGestures.deferEdgeGestures(false));
    _document?.removeListener(_syncSystemUndo);
    _releaseSystemUndo();
    final saver = _saver;
    final page = _page;
    if (saver != null) {
      // Finish the last save before letting go of the page image.
      unawaited(
        saver.flush().catchError((Object e) => debugPrint('Autosave failed: $e')).whenComplete(() {
          saver.dispose();
          page?.dispose();
        }),
      );
    } else {
      page?.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      unawaited(_flush());
    }
  }

  Future<void> _flush() async {
    try {
      await _saver?.flush();
    } catch (e) {
      debugPrint('Autosave failed: $e');
    }
  }

  Future<void> _load() async {
    try {
      final app = context.read<AppProvider>();
      final bytes = widget.image.isImported
          ? await File(widget.image.imagePath).readAsBytes()
          : (await rootBundle.load(widget.image.imagePath)).buffer.asUint8List();
      final codec = await ui.instantiateImageCodec(bytes);
      final page = (await codec.getNextFrame()).image;
      codec.dispose();
      final map = await app.regionService.labelMapFor(bytes);
      if (!mounted) {
        page.dispose();
        return;
      }

      final document = ColoringDocument(map);
      final saver = ArtworkAutosaver(
        document: document,
        page: page,
        image: widget.image,
        app: app,
        existing: widget.existingArtwork,
        delay: const Duration(milliseconds: 400),
      );
      final existing = widget.existingArtwork;
      if (existing != null) {
        if (existing.schema >= 2) {
          final json = await app.storageService.readArtworkDocument(existing.id);
          if (json != null) document.restore(json);
        } else if (existing.coloredRegions.isNotEmpty) {
          // A version 1 drawing: convert it and write it in the new format.
          document.restoreLegacyPixels(existing.coloredRegions);
          saver.markDirty();
        }
      }
      saver.start();
      if (!mounted) {
        saver.dispose();
        page.dispose();
        return;
      }
      setState(() {
        _document = document;
        _page = page;
        _saver = saver;
        _revisionAtOpen = document.revision;
        // A mirror drawing opened again goes on the way it was left.
        if (widget.image.freeDraw) _symmetry = document.strokes.lastOrNull?.symmetry ?? 1;
      });
      document.addListener(_syncSystemUndo);
      _syncSystemUndo();
      _scheduleHint(app, document);
    } catch (e) {
      // No error text for the child: a sad face and the home button.
      debugPrint('Coloring page could not be loaded: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  /// After 6 s without a touch on an untouched page, the mascot shows where
  /// a tap would land. Only until the child has made their first few fills,
  /// never with a screen reader, and never on the free drawing page.
  void _scheduleHint(AppProvider app, ColoringDocument document) {
    final mode = context.read<AppProvider>().settings.ageMode;
    if (widget.image.freeDraw || mode != AgeMode.little || !document.isEmpty) return;
    if (app.settings.firstFills >= 3 || MediaQuery.accessibleNavigationOf(context)) return;
    final map = document.map;
    final background = PageProgress.backgroundLabel(map);
    RegionInfo? biggest;
    for (var label = 1; label <= map.regionCount; label++) {
      if (label == background) continue;
      final r = map.region(label);
      if (biggest == null || r.area > biggest.area) biggest = r;
    }
    if (biggest == null) return;
    final at = Offset((biggest.left + biggest.right) / 2 / map.width, (biggest.top + biggest.bottom) / 2 / map.height);
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(seconds: 6), () {
      if (mounted && (_document?.isEmpty ?? false)) setState(() => _hintAt = at);
    });
  }

  void _hideHint() {
    _hintTimer?.cancel();
    if (_hintAt != null) setState(() => _hintAt = null);
  }

  // Actions ------------------------------------------------------------------

  void _say(String key) {
    unawaited(VoiceService().say(
      key,
      languageCode: Localizations.localeOf(context).languageCode,
      screenReader: MediaQuery.accessibleNavigationOf(context),
    ));
  }

  /// Crayon and neon are Büyük brushes; Minik falls back to the marker.
  BrushKind _brushFor(bool big) => !big && _bigOnlyBrushes.contains(_brush) ? BrushKind.marker : _brush;

  /// First tap picks the brush; the next taps cycle what it does: marker,
  /// rainbow, crayon (Büyük), spray, glitter, neon (Büyük), then stickers.
  /// No menu, no extra button; every state has its own glyph and its name.
  void _tapBrush(bool big) {
    _closeWord();
    if (_tool != CanvasTool.marker && _tool != CanvasTool.sticker) {
      _selectTool(CanvasTool.marker);
      return;
    }
    // null stands for the sticker tool.
    final modes = <BrushKind?>[
      BrushKind.marker,
      BrushKind.rainbow,
      if (big) BrushKind.crayon,
      BrushKind.spray,
      BrushKind.glitter,
      if (big) BrushKind.neon,
      null,
    ];
    final current = _tool == CanvasTool.sticker ? null : _brushFor(big);
    final next = modes[(modes.indexOf(current) + 1) % modes.length];
    unawaited(_sound.playClickSound());
    _say(next == null ? 'sticker' : (next == BrushKind.marker ? 'brush' : next.name));
    setState(() {
      if (next == null) {
        _tool = CanvasTool.sticker;
      } else {
        _tool = CanvasTool.marker;
        _brush = next;
      }
    });
  }

  void _onStamped(int count) {
    unawaited(_sound.playFillSound());
    Haptics.light();
    _hideHint();
    setState(() => _stickerIndex = (_stickerIndex + count) % stickers.length);
  }

  /// The mirror on the free drawing page. Minik has one switch: four-way
  /// on or off. Büyük cycles off, two, four and six. The tool, the colour
  /// and the page stay as they are.
  void _tapMirror(bool big) {
    _closeWord();
    unawaited(_sound.playClickSound());
    final next = big
        ? symmetryWays[(symmetryWays.indexOf(_symmetry) + 1) % symmetryWays.length]
        : (_symmetry > 1 ? 1 : 4);
    if (next > 1) _say('mirror');
    setState(() => _symmetry = next);
  }

  void _selectTool(CanvasTool tool) {
    if (_tool == tool) return;
    unawaited(_sound.playClickSound());
    _say(tool == CanvasTool.fill ? 'fill' : 'brush');
    setState(() => _tool = tool);
  }

  /// The bucket's patterns (council P9): Minik toggles plain and dots, the
  /// way its mirror switches; Büyük cycles plain, dots, stripes and rainbow.
  List<FillPattern> _patternCycle(bool big) => big ? FillPattern.values : const [FillPattern.solid, FillPattern.dots];

  /// Stripes and the rainbow are Büyük patterns; Minik falls back to plain
  /// (the mode can change in the Parents area while a page is open).
  FillPattern _patternFor(bool big) => _patternCycle(big).contains(_pattern) ? _pattern : FillPattern.solid;

  /// First tap picks the bucket; the next taps change its pattern. No menu,
  /// no extra button: the glyph, the badge and the VoiceOver name say which.
  void _tapFill(bool big) {
    _closeWord();
    if (_tool != CanvasTool.fill) {
      _selectTool(CanvasTool.fill);
      return;
    }
    final cycle = _patternCycle(big);
    final next = cycle[(cycle.indexOf(_patternFor(big)) + 1) % cycle.length];
    unawaited(_sound.playClickSound());
    _say(switch (next) {
      FillPattern.dots => 'fill_dots',
      FillPattern.stripes => 'fill_stripes',
      FillPattern.rainbow => 'rainbow',
      FillPattern.solid => 'fill',
    });
    setState(() => _pattern = next);
    // A focused button whose label changed is not read again on its own.
    _announce(_fillLabel(next));
  }

  String _fillLabel(FillPattern pattern) {
    final l10n = AppLocalizations.of(context)!;
    return switch (pattern) {
      FillPattern.dots => l10n.fillDots,
      FillPattern.stripes => l10n.fillStripes,
      FillPattern.rainbow => l10n.fillRainbow,
      FillPattern.solid => l10n.fill,
    };
  }

  /// One VoiceOver sentence; nothing is drawn (Ç1).
  void _announce(String text) {
    if (!MediaQuery.accessibleNavigationOf(context)) return;
    unawaited(SemanticsService.sendAnnouncement(View.of(context), text, Directionality.of(context)));
  }

  /// A touch anywhere on the screen brings a breathing picture to rest.
  void _settleLiveliness() {
    _livelinessTimer?.cancel();
    _liveliness.settle();
  }

  void _selectPaletteItem(int index, List<Color> colors) {
    // VoiceOver's double tap is no touch outside the word card, so every
    // control (palette, fill, brush, mirror, undo, redo) closes it itself.
    _closeWord();
    if (index < colors.length) {
      unawaited(_sound.playColorSelectSound());
      _say('color_$index');
      setState(() {
        _color = colors[index];
        // Picking a colour while erasing or stamping means "I want to paint
        // again"; the free drawing page has no fill, so the brush comes back.
        if (_tool == CanvasTool.eraser || _tool == CanvasTool.sticker) {
          _tool = widget.image.freeDraw ? CanvasTool.marker : CanvasTool.fill;
        }
      });
    } else if (index == colors.length) {
      unawaited(_sound.playClickSound());
      _say('eraser');
      setState(() => _tool = CanvasTool.eraser);
    } else {
      unawaited(_sound.playClickSound());
      setState(() => _brushStep = (_brushStep + 1) % _brushSteps.length);
    }
  }

  void _undo() {
    _closeWord();
    if (_document?.canUndo != true) return;
    unawaited(_sound.playUndoSound());
    _document!.undo();
  }

  void _redo() {
    _closeWord();
    if (_document?.canRedo != true) return;
    unawaited(_sound.playUndoSound());
    _document!.redo();
  }

  // System undo ---------------------------------------------------------------

  /// Büyük hands the picture's undo stack to the system: on iPadOS and iOS
  /// the three-finger gestures, a hardware keyboard's Cmd-Z and the Undo and
  /// Redo bubble then work the way they do everywhere else. Minik never does,
  /// so a palm with three fingers on the page changes nothing (Ç5). Shaking
  /// is off for everyone (AppDelegate).
  void _syncSystemUndo() {
    final document = _document;
    if (_big && document != null && mounted) {
      UndoManager.client = this;
      UndoManager.setUndoState(canUndo: document.canUndo, canRedo: document.canRedo);
    } else {
      _releaseSystemUndo();
    }
  }

  void _releaseSystemUndo() {
    if (UndoManager.client != this) return;
    UndoManager.setUndoState();
    UndoManager.client = null;
  }

  @override
  void handlePlatformUndo(UndoDirection direction) {
    if (direction == UndoDirection.undo) {
      _undo();
    } else {
      _redo();
    }
  }

  @override
  void undo() => _undo();

  @override
  void redo() => _redo();

  @override
  bool get canUndo => _document?.canUndo ?? false;

  @override
  bool get canRedo => _document?.canRedo ?? false;

  /// Hardware keyboard undo in Büyük: Cmd-Z and Shift-Cmd-Z where Apple's
  /// keyboards are, Ctrl-Z, Ctrl-Shift-Z and Ctrl-Y elsewhere. Minik has no
  /// bindings: a toddler's keyboard, if any, changes nothing.
  Map<ShortcutActivator, VoidCallback> _keyboardUndo(bool big) {
    if (!big) return const {};
    final apple = defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS;
    return {
      SingleActivator(LogicalKeyboardKey.keyZ, control: !apple, meta: apple): _undo,
      SingleActivator(LogicalKeyboardKey.keyZ, control: !apple, meta: apple, shift: true): _redo,
      if (!apple) const SingleActivator(LogicalKeyboardKey.keyY, control: true): _redo,
    };
  }

  void _onFilled(int label) {
    unawaited(_sound.playFillSound());
    Haptics.light();
    _hideHint();
    final app = context.read<AppProvider>();
    if (app.settings.firstFills < 3) {
      unawaited(app.updateSettings(app.settings.copyWith(firstFills: app.settings.firstFills + 1)));
    }
    final document = _document;
    if (document == null || _celebrated || widget.image.freeDraw) return;
    // The picture is done when every finger-sized area has paint: one short
    // celebration, no star and no counter anywhere.
    if (PageProgress.of(document).isComplete) {
      _celebrated = true;
      _saver?.completed = true;
      unawaited(_sound.playSuccessSound());
      unawaited(showCelebration(context, duration: const Duration(milliseconds: 1100)));
      // The child's own picture takes two small breaths (P8) once the last
      // fill's 220 ms reveal has shown. Only here, never on the way home; a
      // touch in between means no breath; Reduce Motion shows a still ring.
      // Scheduled after this frame: the tap that finished the page reaches
      // the screen's own Listener next, and that touch must not cancel it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _livelinessTimer?.cancel();
        _livelinessTimer = Timer(const Duration(milliseconds: 220), () {
          if (mounted) _liveliness.play();
        });
      });
      _announce(AppLocalizations.of(context)!.pageFinished);
      _scheduleWord(app);
    }
  }

  /// The word card comes up once the confetti has fallen (1.1 s), while the
  /// picture still breathes: only on a bundled page, only with the Parents
  /// switch on, and only if the page is still finished then (an undo in
  /// between means no card). The word joins My Words when the card shows.
  void _scheduleWord(AppProvider app) {
    final page = widget.image;
    if (!page.hasWord || !app.settings.wordCard) return;
    final canSay = _wordVoice.canSay(page);
    _wordTimer?.cancel();
    _wordTimer = Timer(const Duration(milliseconds: 1100), () async {
      final speak = await canSay;
      final document = _document;
      if (!mounted || _leaving || document == null || !PageProgress.of(document).isComplete) return;
      setState(() {
        _showWord = true;
        _wordCanSpeak = speak;
      });
      unawaited(app.learnWord(page));
      // A screen reader hears the word in its own voice instead; the two
      // never talk at once (VoiceService does the same).
      if (MediaQuery.accessibleNavigationOf(context)) {
        _announce(AppLocalizations.of(context)!.wordInEnglish(page.nameEn));
      } else if (speak) {
        unawaited(_wordVoice.say(page));
      }
    });
  }

  void _sayWordAgain() {
    if (_wordCanSpeak) unawaited(_wordVoice.say(widget.image));
  }

  void _closeWord() {
    if (_showWord) setState(() => _showWord = false);
  }

  /// Home: saves, celebrates when something was added, then leaves.
  Future<void> _goHome() async {
    if (_leaving) return;
    _leaving = true;
    _wordTimer?.cancel();
    final navigator = Navigator.of(context);
    final save = _flush();
    final changed = (_document?.revision ?? 0) != _revisionAtOpen && !(_document?.isEmpty ?? true);
    if (changed && !_celebrated) {
      unawaited(_sound.playSuccessSound());
      await showCelebration(context, duration: const Duration(milliseconds: 1100));
    } else {
      unawaited(_sound.playClickSound());
    }
    await save;
    if (mounted) navigator.pop();
  }

  // Layout -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final mode = context.select<AppProvider, AgeMode>((p) => p.settings.ageMode);
    final big = mode == AgeMode.big;
    // Read here, not in the layout builders below (select is build-only).
    _autoComplete = context.select<AppProvider, bool>((p) => p.settings.autoComplete);
    if (big != _big) {
      // The mode changes in the Parents area; on a tablet this page can be
      // open behind it. Only channel calls, no state, so it is fine here.
      _big = big;
      _syncSystemUndo();
    }
    return PopScope(
      // No pop without the save: the iOS edge swipe is off on this screen,
      // and Android back or the VoiceOver escape gesture go home the same
      // way as the home button.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_goHome());
      },
      child: CallbackShortcuts(
        bindings: _keyboardUndo(big),
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            // The first finger anywhere stops a breathing picture (P8) and
            // then does what it came for; nothing waits for the motion.
            body: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => _settleLiveliness(),
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final metrics = KidMetrics(constraints.biggest, big);
                    final wide = constraints.maxWidth > constraints.maxHeight * 1.1;
                    return wide ? _wideLayout(metrics, big) : _tallLayout(metrics, big);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Color> _colors(bool big) => big ? bigPalette : littlePalette;

  Widget _tallLayout(KidMetrics m, bool big) {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: _controls(m, big)),
        ),
        Expanded(
          // Clipped to its slot: a breathing card never covers a button.
          child: _withWordCard(ClipRect(child: Padding(padding: const EdgeInsets.all(12), child: _canvasArea(big)))),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          // Five columns in both modes: the nine Minik colours keep their
          // places when a child moves to Büyük (18 colours, eraser and brush
          // size make four full rows).
          child: _palette(m, big, columns: 5),
        ),
      ],
    );
  }

  Widget _wideLayout(KidMetrics m, bool big) {
    return Row(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: _controls(m, big)),
        ),
        Expanded(
          child: _withWordCard(
            ClipRect(child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: _canvasArea(big))),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          // Four columns keep Büyük's five rows at full size on a landscape
          // phone; three would shrink the cells under 44 pt.
          child: Center(child: _palette(m, big, columns: big ? 4 : 2)),
        ),
      ],
    );
  }

  /// The word card over the bottom of the picture, never over a control:
  /// undo, home and the palette stay in reach, and a touch anywhere outside
  /// the card closes it and still does what it came for. The canvas keeps
  /// its place in the tree, so showing the card never rebuilds the page.
  Widget _withWordCard(Widget canvas) {
    return Stack(
      fit: StackFit.expand,
      children: [
        canvas,
        if (_showWord)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: TapRegion(
                  onTapOutside: (_) => _closeWord(),
                  child: WordCard(
                    page: widget.image,
                    languageCode: Localizations.localeOf(context).languageCode,
                    canSpeak: _wordCanSpeak,
                    onSpeak: _sayWordAgain,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Home, fill, brush and undo (plus redo in Büyük mode). The free drawing
  /// page has the mirror where the fill is: a fifth button does not fit a
  /// 375 pt phone, and a bucket on a blank page only recolours the paper.
  List<Widget> _controls(KidMetrics m, bool big) {
    final l10n = AppLocalizations.of(context)!;
    final brush = _brushFor(big);
    final pattern = _patternFor(big);
    final document = _document;
    final listenable = document ?? const AlwaysStoppedAnimation<double>(0);
    return [
      KidButton(
        icon: Icons.home_rounded,
        size: m.primary,
        color: const Color(0xFFFFD54F),
        semanticLabel: l10n.home,
        onTap: () => unawaited(_goHome()),
      ),
      if (widget.image.freeDraw)
        KidButton(
          size: m.primary * 0.96,
          selected: _symmetry > 1,
          semanticLabel: switch (_symmetry) {
            2 => l10n.mirror2,
            4 => l10n.mirror4,
            6 => l10n.mirror6,
            _ => l10n.mirrorOff,
          },
          onTap: () => _tapMirror(big),
          child: MirrorGlyph(ways: _symmetry),
        )
      else
        // The bucket shows its pattern in its own shape (dots, stripes), the
        // rainbow in its badge; the colour stays in the badge.
        KidButton(
          icon: pattern == FillPattern.dots || pattern == FillPattern.stripes ? null : Icons.format_color_fill_rounded,
          size: m.primary * 0.96,
          selected: _tool == CanvasTool.fill,
          badgeColor: pattern == FillPattern.rainbow ? null : _color,
          badgeRainbow: pattern == FillPattern.rainbow,
          semanticLabel: _fillLabel(pattern),
          onTap: () => _tapFill(big),
          child: pattern == FillPattern.dots || pattern == FillPattern.stripes ? FillGlyph(pattern: pattern) : null,
        ),
      if (_tool == CanvasTool.sticker)
        // The button shows the sticker the next tap on the page will stick.
        KidButton(
          size: m.primary * 0.96,
          selected: true,
          semanticLabel:
              '${l10n.sticker}: ${stickers[_stickerIndex].localizedName(Localizations.localeOf(context).languageCode)}',
          onTap: () => _tapBrush(big),
          child: Image.asset(stickers[_stickerIndex].assetPath, filterQuality: FilterQuality.medium),
        )
      else
        KidButton(
          icon: switch (brush) {
            BrushKind.crayon => Icons.edit_rounded,
            BrushKind.glitter => Icons.auto_awesome_rounded,
            BrushKind.spray || BrushKind.neon => null,
            _ => Icons.brush_rounded,
          },
          size: m.primary * 0.96,
          selected: _tool == CanvasTool.marker,
          badgeColor: brush == BrushKind.rainbow ? null : _color,
          badgeRainbow: brush == BrushKind.rainbow,
          semanticLabel: switch (brush) {
            BrushKind.rainbow => l10n.rainbowBrush,
            BrushKind.crayon => l10n.crayon,
            BrushKind.spray => l10n.sprayBrush,
            BrushKind.glitter => l10n.glitterBrush,
            BrushKind.neon => l10n.neonBrush,
            _ => l10n.marker,
          },
          onTap: () => _tapBrush(big),
          child: switch (brush) {
            BrushKind.spray => const SprayGlyph(),
            BrushKind.neon => const NeonGlyph(),
            _ => null,
          },
        ),
      ListenableBuilder(
        listenable: listenable,
        builder: (context, _) => KidButton(
          icon: Icons.undo_rounded,
          size: m.primary,
          semanticLabel: l10n.undo,
          enabled: document?.canUndo ?? false,
          onTap: _undo,
        ),
      ),
      if (big)
        ListenableBuilder(
          listenable: listenable,
          builder: (context, _) => KidButton(
            icon: Icons.redo_rounded,
            size: m.primary,
            semanticLabel: l10n.redo,
            enabled: document?.canRedo ?? false,
            onTap: _redo,
          ),
        ),
    ];
  }

  Widget _canvasArea(bool big) {
    final document = _document;
    final page = _page;
    if (_failed) {
      return const Center(child: Icon(Icons.sentiment_dissatisfied_rounded, size: 96, color: Color(0xFFB0B3C6)));
    }
    if (document == null || page == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final map = document.map;
    final side = map.width < map.height ? map.width : map.height;
    // The white card is exactly the page, so every white spot the child
    // sees takes paint; strokes outside a wider card used to vanish.
    return Center(
      child: AspectRatio(
        aspectRatio: map.width / map.height,
        // Liveliness only transforms the card's raster (its own repaint
        // boundary), so the layers underneath are never redrawn for it.
        child: Liveliness(
          controller: _liveliness,
          enabled: !reduceMotion(context),
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 4)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (_) => _hideHint(),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Semantics(
                        label: AppLocalizations.of(context)!.canvasLabel,
                        child: PaintCanvas(
                          document: document,
                          page: page,
                          tool: _tool,
                          color: _color,
                          pattern: _patternFor(big),
                          brushSize: side * (big ? _brushSteps[_brushStep] : _brushSteps[1]),
                          brush: _brushFor(big),
                          stayInside: !widget.image.freeDraw,
                          eraseFills: !widget.image.freeDraw,
                          symmetry: widget.image.freeDraw ? _symmetry : 1,
                          allowZoom: big,
                          stickers: _stickerCodes,
                          stickerIndex: _stickerIndex,
                          stickerSize: side * (big ? _stickerSteps[_brushStep] : _stickerSteps[1]),
                          autoComplete: !widget.image.freeDraw && _autoComplete,
                          penPressure: big,
                          onFilled: _onFilled,
                          onStamped: _onStamped,
                        ),
                      ),
                      if (_hintAt != null) IdleHint(at: _hintAt!),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _palette(KidMetrics m, bool big, {required int columns}) {
    final l10n = AppLocalizations.of(context)!;
    final names = l10n.colorNames.split(',');
    final colors = _colors(big);
    final items = <PaletteItem>[
      for (var i = 0; i < colors.length; i++)
        PaletteItem.color(colors[i], label: i < names.length ? names[i].trim() : null),
      PaletteItem.glyph(const EraserGlyph(), label: l10n.eraser),
      if (big)
        PaletteItem.glyph(
          label: l10n.brushSize,
          Center(
            child: FractionallySizedBox(
              widthFactor: 0.35 + _brushStep * 0.3,
              heightFactor: 0.35 + _brushStep * 0.3,
              child: DecoratedBox(
                decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
              ),
            ),
          ),
        ),
    ];
    final selectedIndex = _tool == CanvasTool.eraser ? colors.length : colors.indexOf(_color);
    return KidPalette(
      items: items,
      columns: columns,
      cellSize: m.cell,
      gap: m.gap,
      selectedIndex: selectedIndex,
      onSelected: (i) => _selectPaletteItem(i, colors),
    );
  }
}
