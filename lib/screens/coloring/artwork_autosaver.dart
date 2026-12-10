import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:uuid/uuid.dart';

import '../../engine/document/coloring_document.dart';
import '../../engine/render/artwork_renderer.dart';
import '../../models/coloring_image.dart';
import '../../models/saved_artwork.dart';
import '../../providers/app_provider.dart';

/// Saves the drawing on its own: shortly after every change, when the child
/// leaves the page and when the app goes to the background. Nothing a child
/// made is lost to a back swipe, and there is no Save button to forget.
class ArtworkAutosaver {
  ArtworkAutosaver({
    required this.document,
    required this.page,
    required this.image,
    required this.app,
    SavedArtwork? existing,
    this.delay = const Duration(milliseconds: 1200),
  }) : _artwork = existing;

  final ColoringDocument document;
  final ui.Image page;
  final ColoringImage image;
  final AppProvider app;
  final Duration delay;

  SavedArtwork? _artwork;

  /// The artwork's id from the first save on, also when that save fails
  /// half way, so a retry writes into the same folder.
  late final String _id = _artwork?.id ?? const Uuid().v4();

  /// Set once every finger-sized area has paint; kept on every save.
  bool completed = false;
  Timer? _timer;
  bool _saving = false;
  bool _again = false;
  bool _dirty = false;

  /// Completes when the save in progress, and the one it queued, are done.
  Completer<void>? _done;

  SavedArtwork? get artwork => _artwork;

  void start() => document.addListener(_changed);

  /// Marks the document as changed without an edit, e.g. after migrating a
  /// version 1 artwork, so it is written in the new format.
  void markDirty() => _changed();

  void _changed() {
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(flush()));
  }

  /// Writes now if anything changed since the last save. While a save is
  /// in progress it waits for that save, and for one more if something
  /// changed meanwhile: leaving the page lets go of the page image only
  /// after the last save has used it (bug sweep E5, 10 Dec 2026).
  Future<void> flush() async {
    _timer?.cancel();
    if (_saving) {
      if (_dirty) _again = true;
      return _done!.future;
    }
    if (!_dirty) return;
    // An untouched page is not worth a gallery entry.
    if (document.isEmpty && _artwork == null) {
      _dirty = false;
      return;
    }
    _saving = true;
    _dirty = false;
    final done = _done = Completer<void>();
    try {
      final id = _id;
      final storage = app.storageService;
      await storage.writeArtworkDocument(id, {
        ...document.toJson(),
        'pageId': image.id,
        'pagePath': image.imagePath,
      });
      final pngs = await renderArtworkPngs(document, page);
      final files = await storage.writeArtworkFiles(id, imagePng: pngs.image, thumbnailPng: pngs.thumbnail);
      // The gallery shows the new thumbnail instead of a cached old one.
      await FileImage(storage.resolveArtworkFile(files.thumbnail)).evict();
      await FileImage(storage.resolveArtworkFile(files.image)).evict();

      final now = DateTime.now();
      final saved = SavedArtwork(
        id: id,
        originalImageId: image.id,
        originalImagePath: image.imagePath,
        savedImagePath: files.image,
        thumbnailPath: files.thumbnail,
        name: image.name,
        createdAt: _artwork?.createdAt ?? now,
        updatedAt: now,
        isCompleted: completed || (_artwork?.isCompleted ?? false),
        schema: 2,
      );
      await app.saveArtwork(saved);
      _artwork = saved;
    } catch (e) {
      // Try again on the next change rather than lose the drawing silently.
      _dirty = true;
      rethrow;
    } finally {
      _saving = false;
      try {
        if (_again) {
          _again = false;
          await flush();
        }
      } finally {
        done.complete();
      }
    }
  }

  void dispose() {
    _timer?.cancel();
    document.removeListener(_changed);
  }
}
