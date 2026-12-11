import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/saved_artwork.dart';
import '../models/user_settings.dart';
import '../models/coloring_image.dart';
import '../models/word_review.dart';

/// Relative paths written by [StorageService.writeArtworkFiles].
class ArtworkFiles {
  const ArtworkFiles({required this.image, required this.thumbnail});

  final String image;
  final String thumbnail;
}

class StorageService {
  StorageService({Future<Directory> Function()? documentsDirectory})
      : _documentsDirectory = documentsDirectory ?? getApplicationDocumentsDirectory;

  static const String _artworksKey = 'saved_artworks';
  static const String _artworksBackupKey = 'saved_artworks_unreadable';
  static const String _settingsKey = 'user_settings';
  static const String _importedImagesKey = 'imported_images';
  static const String _firstLaunchKey = 'first_launch_at';
  static const String _ratingAskedKey = 'rating_asked_at';
  static const String _learnedWordsKey = 'learned_words';
  static const String _wordReviewsKey = 'word_reviews';

  final Future<Directory> Function() _documentsDirectory;
  late SharedPreferences _prefs;
  late Directory _appDir;
  late Directory _artworksDir;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _appDir = await _documentsDirectory();

    _artworksDir = Directory('${_appDir.path}/artworks');

    if (!await _artworksDir.exists()) {
      await _artworksDir.create(recursive: true);
    }
  }

  // User Settings
  /// Settings that cannot be read (a value of the wrong type from another
  /// version) give the defaults instead of an app that never starts.
  Future<UserSettings> getUserSettings() async {
    final data = _prefs.getString(_settingsKey);
    if (data == null) return UserSettings();
    try {
      return UserSettings.fromJson(jsonDecode(data) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('Settings unreadable, using the defaults: $e');
      return UserSettings();
    }
  }

  Future<void> saveUserSettings(UserSettings settings) async {
    await _prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  // Rating request (lib/services/rating_prompt.dart)

  /// When the app was first opened on this device; an update to a version
  /// that records it counts from the update.
  Future<DateTime?> getFirstLaunchAt() async => _readTime(_firstLaunchKey);

  /// Records [now] as the first launch unless one is recorded already.
  Future<void> recordFirstLaunch(DateTime now) async {
    if (_prefs.getString(_firstLaunchKey) != null) return;
    await _prefs.setString(_firstLaunchKey, now.toIso8601String());
  }

  Future<DateTime?> getRatingAskedAt() async => _readTime(_ratingAskedKey);

  Future<void> saveRatingAskedAt(DateTime at) => _prefs.setString(_ratingAskedKey, at.toIso8601String());

  // Word card (lib/widgets/word_card.dart)

  /// Ids of the pages whose word the child has met, the newest first; null
  /// before the first word was kept (an update from 2.4.0 or older). A value
  /// of the wrong type reads as empty instead of stopping the app's start.
  List<String>? getLearnedWords() {
    try {
      return _prefs.getStringList(_learnedWordsKey);
    } catch (e) {
      debugPrint('Learned words unreadable: $e');
      return const [];
    }
  }

  Future<void> saveLearnedWords(List<String> pageIds) => _prefs.setStringList(_learnedWordsKey, pageIds);

  /// When each word comes back, by the English word in lower case
  /// ([WordReview]). An entry that cannot be read is left out, so that word
  /// is simply due; a value that cannot be read at all reads as empty.
  Map<String, WordReview> getWordReviews() {
    try {
      final raw = _prefs.getString(_wordReviewsKey);
      if (raw == null) return {};
      final json = jsonDecode(raw);
      if (json is! Map) return {};
      return {
        for (final entry in json.entries)
          if (WordReview.fromJson(entry.value) case final review?) '${entry.key}': review,
      };
    } catch (e) {
      debugPrint('Word reviews unreadable: $e');
      return {};
    }
  }

  Future<void> saveWordReviews(Map<String, WordReview> reviews) =>
      _prefs.setString(_wordReviewsKey, jsonEncode({for (final e in reviews.entries) e.key: e.value.toJson()}));

  DateTime? _readTime(String key) {
    final raw = _prefs.getString(key);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  // Saved Artworks
  /// The gallery, newest first. One entry that cannot be read is skipped
  /// instead of emptying the gallery, and a list that cannot be read at
  /// all reads as empty instead of failing every later save (D4, 10 Dec
  /// 2026). The unread text is kept once under [_artworksBackupKey], so
  /// the next save, which writes the readable entries back, loses nothing
  /// that could still be recovered by hand.
  Future<List<SavedArtwork>> getSavedArtworks() async {
    final data = _prefs.getString(_artworksKey);
    if (data == null) return [];
    final artworks = <SavedArtwork>[];
    var skipped = false;
    try {
      for (final json in jsonDecode(data) as List<dynamic>) {
        try {
          artworks.add(SavedArtwork.fromJson(json as Map<String, dynamic>));
        } catch (e) {
          skipped = true;
          debugPrint('Artwork entry unreadable, skipped: $e');
        }
      }
    } catch (e) {
      skipped = true;
      debugPrint('Artwork list unreadable: $e');
    }
    if (skipped && !_prefs.containsKey(_artworksBackupKey)) await _prefs.setString(_artworksBackupKey, data);
    return artworks;
  }

  /// Stores [artwork] first: the list is kept newest painted first.
  Future<void> saveArtwork(SavedArtwork artwork) async {
    final artworks = await getSavedArtworks()
      ..removeWhere((a) => a.id == artwork.id)
      ..insert(0, artwork);

    await _prefs.setString(
      _artworksKey,
      jsonEncode(artworks.map((a) => a.toJson()).toList()),
    );
  }

  Future<void> deleteArtwork(String id) async {
    final artworks = await getSavedArtworks();
    artworks.removeWhere((a) => a.id == id);

    await _prefs.setString(
      _artworksKey,
      jsonEncode(artworks.map((a) => a.toJson()).toList()),
    );

    // Version 2 folder and version 1 files
    final folder = _artworkFolder(id);
    if (await folder.exists()) {
      await folder.delete(recursive: true);
    }
    for (final name in ['$id.png', '${id}_thumb.png']) {
      final file = File('${_artworksDir.path}/$name');
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  // Version 2 artwork files: artworks/<id>/{doc.json,image.png,thumb.png}
  Directory _artworkFolder(String id) => Directory('${_artworksDir.path}/$id');

  /// Writes the drawing alone, before its pictures are drawn: if drawing
  /// them fails (the app sent to the background mid-save), the strokes and
  /// fills are already on disk (bug sweep E5, 10 Dec 2026).
  Future<void> writeArtworkDocument(String id, Map<String, Object?> document) async {
    final folder = _artworkFolder(id);
    await folder.create(recursive: true);
    await _writeAtomically(File('${folder.path}/doc.json'), utf8.encode(jsonEncode(document)));
  }

  /// Writes the drawing (unless [writeArtworkDocument] already did) and its
  /// pictures; returns the paths to store in [SavedArtwork], relative to the
  /// documents folder.
  Future<ArtworkFiles> writeArtworkFiles(
    String id, {
    Map<String, Object?>? document,
    required Uint8List imagePng,
    required Uint8List thumbnailPng,
  }) async {
    final folder = _artworkFolder(id);
    await folder.create(recursive: true);
    if (document != null) await _writeAtomically(File('${folder.path}/doc.json'), utf8.encode(jsonEncode(document)));
    await _writeAtomically(File('${folder.path}/image.png'), imagePng);
    await _writeAtomically(File('${folder.path}/thumb.png'), thumbnailPng);
    // A migrated version 1 artwork no longer needs its old flat files.
    for (final name in ['$id.png', '${id}_thumb.png']) {
      final legacy = File('${_artworksDir.path}/$name');
      if (await legacy.exists()) await legacy.delete();
    }
    return ArtworkFiles(image: 'artworks/$id/image.png', thumbnail: 'artworks/$id/thumb.png');
  }

  Future<Map<String, Object?>?> readArtworkDocument(String id) async {
    final file = File('${_artworkFolder(id).path}/doc.json');
    if (!await file.exists()) return null;
    try {
      final json = jsonDecode(await file.readAsString());
      return json is Map<String, Object?> ? json : null;
    } catch (_) {
      return null;
    }
  }

  /// Finds a stored artwork file. Relative paths are resolved against the
  /// documents folder; a version 1 absolute path from an older app
  /// container is looked up by file name in today's artworks folder.
  File resolveArtworkFile(String storedPath) {
    if (storedPath.isEmpty) return File('');
    if (!storedPath.startsWith('/')) return File('${_appDir.path}/$storedPath');
    final file = File(storedPath);
    if (file.existsSync()) return file;
    final name = storedPath.split('/').last;
    return File('${_artworksDir.path}/$name');
  }

  /// Writes a composed scene page (the scene prototype). A saved artwork
  /// points at it, so it stays as long as the app does.
  Future<File> writeScenePage(String name, List<int> bytes) async {
    final dir = Directory('${_appDir.path}/scenes');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$name.png');
    await _writeAtomically(file, bytes);
    return file;
  }

  /// Finds a page kept in the app's files: a composed scene (`scenes/`) or
  /// a photo imported before the freeze (`imported/`). An app update moves
  /// the documents folder on iOS, so a stale absolute path is looked up by
  /// file name in today's folder (for imported pages: bug sweep E4).
  File resolvePageFile(String storedPath) {
    final file = File(storedPath);
    if (file.existsSync()) return file;
    final folder = isScenePage(storedPath) ? 'scenes' : 'imported';
    return File('${_appDir.path}/$folder/${storedPath.split('/').last}');
  }

  Future<void> _writeAtomically(File target, List<int> bytes) async {
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
  }

  // Pages imported before the photo import freeze (read-only)
  Future<List<ColoringImage>> getImportedImages() async {
    final data = _prefs.getString(_importedImagesKey);
    if (data == null) return [];
    try {
      return [
        for (final json in jsonDecode(data) as List<dynamic>) ColoringImage.fromJson(json as Map<String, dynamic>),
      ];
    } catch (e) {
      debugPrint('Imported pages unreadable: $e');
      return [];
    }
  }
}
