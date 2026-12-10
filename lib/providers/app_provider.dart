import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../data/builtin_images.dart';
import '../data/free_pages.dart';
import '../engine/region/region_service.dart';
import '../models/user_settings.dart';
import '../models/category.dart';
import '../models/coloring_image.dart';
import '../models/saved_artwork.dart';
import '../models/word_review.dart';
import '../services/haptics.dart';
import '../services/purchase_service.dart';
import '../services/rating_prompt.dart';
import '../services/storage_service.dart';
import '../services/voice_service.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';

class AppProvider extends ChangeNotifier {
  /// [storage] and [cacheDirectory] default to the device's own folders;
  /// tests pass temporary ones, a fake [storeReview] and a [clock].
  AppProvider({
    StorageService? storage,
    Future<Directory> Function()? cacheDirectory,
    StoreReview? storeReview,
    DateTime Function()? clock,
  })  : _storageService = storage ?? StorageService(),
        regionService = RegionService(cacheDirectory: cacheDirectory ?? getApplicationCacheDirectory),
        _storeReview = storeReview,
        _now = clock ?? DateTime.now;

  final StorageService _storageService;
  final StoreReview? _storeReview;
  final DateTime Function() _now;

  /// Label maps are derived data, so the OS may clear them with the cache.
  final RegionService regionService;

  /// Asks a grown-up for a rating, only when its policy allows.
  late final RatingPrompt ratingPrompt = RatingPrompt(storage: _storageService, review: _storeReview);

  UserSettings _settings = UserSettings();
  List<Category> _categories = [];
  List<ColoringImage> _importedImages = [];
  List<SavedArtwork> _savedArtworks = [];
  List<String> _learnedWordIds = [];
  Map<String, WordReview> _wordReviews = {};
  bool _isLoading = true;
  bool _isInitialized = false;

  UserSettings get settings => _settings;
  List<Category> get categories => _categories;
  List<ColoringImage> get staticImages => builtInImages;

  /// Every page a saved artwork can point at, by id.
  Map<String, ColoringImage> get pagesById => {
        for (final p in builtInImages) p.id: p,
        for (final p in _importedImages) p.id: p,
        freeDrawPage.id: freeDrawPage,
      };
  List<ColoringImage> get importedImages => _importedImages;
  List<SavedArtwork> get savedArtworks => _savedArtworks;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;

  StorageService get storageService => _storageService;

  Future<void> init() async {
    if (_isInitialized) return;

    _isLoading = true;
    notifyListeners();

    try {
      // Initialize services
      await _storageService.init();
      // The rating request waits a few days from here.
      await _storageService.recordFirstLaunch(DateTime.now());

      // Load settings
      _settings = await _storageService.getUserSettings();

      // Apply saved theme
      AppTheme.setTheme(_settings.selectedTheme);

      // Apply saved sound settings
      SoundService().setSoundEnabled(_settings.soundEnabled);
      SoundService().setVolume(_settings.soundVolume);
      Haptics.enabled = _settings.hapticsEnabled;
      VoiceService().enabled = _settings.voiceEnabled;
      // The gallery grows quietly when the Full Version arrives.
      PurchaseService().isFull.addListener(notifyListeners);

      // Photo import is frozen until it is rebuilt on the new coloring engine.
      // Pages imported before the freeze stay reachable through the import category.
      // Their stored paths name the documents folder of the version that
      // imported them, which an iOS update moves.
      _importedImages = [
        for (final page in await _storageService.getImportedImages())
          page.copyWith(imagePath: _storageService.resolvePageFile(page.imagePath).path),
      ];

      // Only categories that have pages: the import category once photos
      // were imported, and no category whose pages left the bundle.
      _categories = Category.getDefaultCategories()
          .where((c) => getImagesForCategory(c.id).isNotEmpty)
          .toList()
        ..sort((a, b) => a.order.compareTo(b.order));

      // Load saved artworks
      _savedArtworks = (await _storageService.getSavedArtworks())
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      // A child who finished pictures before the word card came finds
      // those words in My Words too, the newest first.
      _learnedWordIds = _storageService.getLearnedWords() ??
          [
            for (final artwork in [..._savedArtworks.where((a) => a.isCompleted)]
              ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)))
              artwork.originalImageId,
          ];
      _wordReviews = _storageService.getWordReviews();

      _isInitialized = true;
    } catch (e) {
      debugPrint('Error initializing app: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  List<ColoringImage> getImagesForCategory(String categoryId) {
    // Imported pages only live in the import category
    if (categoryId == 'import') return _importedImages;
    // The category's own pages first, then the pages other categories lend
    // it (ColoringImage.alsoIn); a page keeps one id wherever it shows.
    final pages = [
      ...builtInImages.where((img) => img.category == categoryId),
      ...builtInImages.where((img) => img.category != categoryId && img.alsoIn.contains(categoryId)),
    ];
    final locked = PurchaseService.enabled && !PurchaseService().isFull.value;
    return (locked ? pages.where((img) => img.free) : pages).toList();
  }

  // Settings management
  Future<void> updateSettings(UserSettings newSettings) async {
    _settings = newSettings;
    // The theme is read statically by the screens; keep it in step here so
    // every caller (not only the Parents chips) recolours the whole app.
    AppTheme.setTheme(newSettings.selectedTheme);
    await _storageService.saveUserSettings(newSettings);
    notifyListeners();
  }

  Future<void> setAgeMode(AgeMode mode) => updateSettings(_settings.copyWith(ageMode: mode));

  // My Words ---------------------------------------------------------------

  /// The words the child met when a picture was finished, the newest first:
  /// one card per English word (the two whale pages make one "Whale"), only
  /// for pages that are still in the app.
  List<ColoringImage> get learnedWords {
    final seen = <String>{};
    return [
      for (final id in _learnedWordIds)
        if (_builtInById[id] case final page? when page.hasWord && seen.add(page.nameEn.toLowerCase())) page,
    ];
  }

  static final Map<String, ColoringImage> _builtInById = {for (final p in builtInImages) p.id: p};

  /// Puts [page]'s word first in My Words; a word met again moves up. The
  /// strip shows it, so it also counts as heard.
  Future<void> learnWord(ColoringImage page) async {
    if (!page.hasWord) return;
    _learnedWordIds = [page.id, ..._learnedWordIds.where((id) => id != page.id)];
    notifyListeners();
    await _storageService.saveLearnedWords(_learnedWordIds);
    await hearWord(page);
  }

  static String _wordKey(ColoringImage page) => page.nameEn.toLowerCase();

  /// Whether [page]'s word is due to come back ([WordReview]); a word with
  /// no record yet (met before it was kept) is.
  bool isWordDue(ColoringImage page) => _wordReviews[_wordKey(page)]?.isDue(_now()) ?? true;

  /// Records that [page]'s word was heard: on time it moves to the next
  /// interval, early it changes nothing. No rebuild: what is on screen
  /// stays where it is; the order changes the next time a list opens.
  Future<void> hearWord(ColoringImage page) async {
    if (!page.hasWord) return;
    final key = _wordKey(page);
    final before = _wordReviews[key];
    final after = before?.heard(_now()) ?? WordReview.first(_now());
    if (identical(before, after)) return;
    _wordReviews[key] = after;
    await _storageService.saveWordReviews(_wordReviews);
  }

  /// [learnedWords] with the words due to come back first: those the
  /// calendar brought back (the longest waiting first), then due words
  /// with no record yet (words from before the record, newest first), then
  /// the rest as they are (the newest first). An update's backlog of words
  /// with no record so never pushes a word the calendar asks for today
  /// below the parents' first five.
  List<ColoringImage> get learnedWordsDueFirst {
    final words = learnedWords;
    final isDue = [for (final page in words) isWordDue(page)];
    // List.sort is not stable, and ties are common: a tie keeps its place
    // in [learnedWords], the newest first, so the list never shuffles.
    final due = [
      for (var i = 0; i < words.length; i++)
        if (isDue[i]) (index: i, page: words[i], due: _wordReviews[_wordKey(words[i])]?.due),
    ]..sort((a, b) {
        final ad = a.due, bd = b.due;
        if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
        if ((ad == null) != (bd == null)) return ad == null ? 1 : -1;
        return a.index.compareTo(b.index);
      });
    return [
      for (final entry in due) entry.page,
      for (var i = 0; i < words.length; i++)
        if (!isDue[i]) words[i],
    ];
  }

  // Saved artworks management
  /// The picture painted last comes first, in My Artworks and on the home
  /// card that leads back to it (C10, 10 Dec 2026): the gallery used to keep
  /// the order the pictures were started in.
  Future<void> saveArtwork(SavedArtwork artwork) async {
    _savedArtworks
      ..removeWhere((a) => a.id == artwork.id)
      ..insert(0, artwork);
    await _storageService.saveArtwork(artwork);
    notifyListeners();
  }

  Future<void> deleteArtwork(String id) async {
    _savedArtworks.removeWhere((a) => a.id == id);
    await _storageService.deleteArtwork(id);
    notifyListeners();
  }
}
