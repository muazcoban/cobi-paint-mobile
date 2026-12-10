import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cobi_paint_mobile/data/builtin_images.dart';
import 'package:cobi_paint_mobile/engine/document/coloring_document.dart';
import 'package:cobi_paint_mobile/engine/document/stroke.dart';
import 'package:cobi_paint_mobile/providers/app_provider.dart';
import 'package:cobi_paint_mobile/screens/coloring/artwork_autosaver.dart';
import 'package:cobi_paint_mobile/services/sound_service.dart';
import 'package:cobi_paint_mobile/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The autosaver (Ç6, nothing is lost) when a save is still running as the
/// child leaves, and when drawing the pictures fails (bug sweep E5, D3).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SoundService.disabled = true;
    dir = Directory.systemTemp.createTempSync('cobi_autosaver_test');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<AppProvider> provider() async {
    final app = AppProvider(
      storage: StorageService(documentsDirectory: () async => Directory('${dir.path}/docs')..createSync()),
      cacheDirectory: () async => Directory('${dir.path}/cache')..createSync(),
    );
    await app.init();
    return app;
  }

  Future<ui.Image> decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }

  Stroke scribble(int seed) {
    final points = Float32List(40 * 3);
    for (var i = 0; i < 40; i++) {
      points[i * 3] = 100 + ((seed * 37 + i * 19) % 800).toDouble();
      points[i * 3 + 1] = 100 + ((seed * 53 + i * 23) % 800).toDouble();
      points[i * 3 + 2] = defaultPressure;
    }
    return Stroke(kind: BrushKind.marker, argb: 0xFFE53935, size: 51, points: points);
  }

  Future<({ArtworkAutosaver saver, ColoringDocument doc, ui.Image image})> open(AppProvider app) async {
    final page = builtInImages.firstWhere((p) => p.hasWord);
    final bytes = File(page.imagePath).readAsBytesSync();
    final map = await app.regionService.labelMapFor(bytes);
    final image = await decode(bytes);
    final doc = ColoringDocument(map);
    final saver = ArtworkAutosaver(document: doc, page: image, image: page, app: app, delay: const Duration(days: 1))
      ..start();
    return (saver: saver, doc: doc, image: image);
  }

  test('leaving while a save runs waits for it, and for the change it missed', () async {
    final app = await provider();
    final (:saver, :doc, :image) = await open(app);

    doc.addStroke(scribble(1));
    final first = saver.flush(); // the timer's save, still running
    doc.addStroke(scribble(2)); // painted during the confetti
    await saver.flush(); // what going home and dispose() wait for

    expect(app.savedArtworks, hasLength(1), reason: 'saved by the time flush() returns');
    final stored = await app.storageService.readArtworkDocument(app.savedArtworks.single.id);
    expect((stored!['strokes']! as List).length, 2, reason: 'the change made during the save is on disk too');

    image.dispose(); // dispose() lets go of the page image only now
    await first; // and the first save finished without it
    saver.dispose();
  });

  test('the drawing reaches the disk even when its pictures cannot be drawn', () async {
    final app = await provider();
    final (:saver, :doc, :image) = await open(app);
    doc.addStroke(scribble(1));
    image.dispose(); // the pictures can no longer be drawn

    await expectLater(saver.flush(), throwsA(anything));
    saver.markDirty();
    await expectLater(saver.flush(), throwsA(anything));

    final folders = Directory('${dir.path}/docs/artworks').listSync().whereType<Directory>().toList();
    expect(folders, hasLength(1), reason: 'a retry writes into the same folder');
    expect(File('${folders.single.path}/doc.json').existsSync(), isTrue, reason: 'the strokes are kept');
    saver.dispose();
  });
}
