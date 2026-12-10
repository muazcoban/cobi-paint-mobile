import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cobi_paint_mobile/models/saved_artwork.dart';
import 'package:cobi_paint_mobile/models/user_settings.dart';
import 'package:cobi_paint_mobile/providers/app_provider.dart';
import 'package:cobi_paint_mobile/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory docs;
  late StorageService storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    docs = Directory.systemTemp.createTempSync('storage_test');
    storage = StorageService(documentsDirectory: () async => docs);
    await storage.init();
  });

  tearDown(() => docs.deleteSync(recursive: true));

  final png = Uint8List.fromList([1, 2, 3]);

  test('artwork files are written under artworks/<id> with relative paths', () async {
    final files = await storage.writeArtworkFiles('a1', document: {'schema': 2}, imagePng: png, thumbnailPng: png);

    expect(files.image, 'artworks/a1/image.png');
    expect(storage.resolveArtworkFile(files.thumbnail).existsSync(), isTrue);
    expect(await storage.readArtworkDocument('a1'), {'schema': 2});
  });

  test('a version 1 absolute path from an old app container is found by name', () async {
    File('${docs.path}/artworks/old.png').writeAsBytesSync(png);
    final file = storage.resolveArtworkFile('/var/mobile/Containers/Data/Application/OLD/Documents/artworks/old.png');

    expect(file.path, '${docs.path}/artworks/old.png');
    expect(file.existsSync(), isTrue);
  });

  test('writing version 2 files removes the old flat version 1 files', () async {
    File('${docs.path}/artworks/a1.png').writeAsBytesSync(png);
    File('${docs.path}/artworks/a1_thumb.png').writeAsBytesSync(png);

    await storage.writeArtworkFiles('a1', document: {}, imagePng: png, thumbnailPng: png);

    expect(File('${docs.path}/artworks/a1.png').existsSync(), isFalse);
    expect(File('${docs.path}/artworks/a1_thumb.png').existsSync(), isFalse);
  });

  test('deleting an artwork removes its entry and its folder', () async {
    await storage.writeArtworkFiles('a1', document: {}, imagePng: png, thumbnailPng: png);
    final now = DateTime(2026, 11, 3);
    await storage.saveArtwork(SavedArtwork(
      id: 'a1',
      originalImageId: 'animal_cat',
      originalImagePath: 'assets/images/categories/animals/cat.png',
      savedImagePath: 'artworks/a1/image.png',
      thumbnailPath: 'artworks/a1/thumb.png',
      name: 'Kedi',
      createdAt: now,
      updatedAt: now,
    ));

    await storage.deleteArtwork('a1');

    expect(await storage.getSavedArtworks(), isEmpty);
    expect(Directory('${docs.path}/artworks/a1').existsSync(), isFalse);
  });

  test('a corrupt document reads as missing instead of crashing', () async {
    await storage.writeArtworkFiles('a1', document: {}, imagePng: png, thumbnailPng: png);
    File('${docs.path}/artworks/a1/doc.json').writeAsStringSync('{not json');

    expect(await storage.readArtworkDocument('a1'), isNull);
  });

  test('an imported page or a scene from an old app container is found by name (E4)', () async {
    Directory('${docs.path}/imported').createSync();
    File('${docs.path}/imported/p1.png').writeAsBytesSync(png);
    const old = '/var/mobile/Containers/Data/Application/OLD/Documents';
    expect(storage.resolvePageFile('$old/imported/p1.png').path, '${docs.path}/imported/p1.png');
    expect(storage.resolvePageFile('$old/scenes/s1.png').path, '${docs.path}/scenes/s1.png');
    final today = '${docs.path}/imported/p1.png';
    expect(storage.resolvePageFile(today).path, today, reason: 'a path that still works is kept');
  });

  test('the app reads imported pages at today\'s path after an iOS update moved the folder (E4)', () async {
    Directory('${docs.path}/imported').createSync();
    File('${docs.path}/imported/p1.png').writeAsBytesSync(png);
    SharedPreferences.setMockInitialValues({
      'imported_images': jsonEncode([
        {
          'id': 'imported_p1',
          'name': 'Fotoğraf',
          'category': 'imported',
          'imagePath': '/var/mobile/Containers/Data/Application/OLD/Documents/imported/p1.png',
          'isImported': true,
        },
      ]),
    });
    final app = AppProvider(storage: StorageService(documentsDirectory: () async => docs), cacheDirectory: () async => docs);
    await app.init();
    expect(app.importedImages.single.imagePath, '${docs.path}/imported/p1.png');
    expect(File(app.pagesById['imported_p1']!.imagePath).existsSync(), isTrue);
  });

  test('the picture painted last comes first, also after a restart (C10)', () async {
    SavedArtwork art(String id, DateTime created, DateTime updated) => SavedArtwork(
          id: id,
          originalImageId: 'animals_1f408',
          originalImagePath: 'assets/pages/animals/1f408.png',
          savedImagePath: 'artworks/$id/image.png',
          thumbnailPath: 'artworks/$id/thumb.png',
          name: 'Kedi',
          createdAt: created,
          updatedAt: updated,
        );
    AppProvider provider() => AppProvider(storage: StorageService(documentsDirectory: () async => docs), cacheDirectory: () async => docs);
    final app = provider();
    await app.init();
    await app.saveArtwork(art('a', DateTime(2026, 12, 1), DateTime(2026, 12, 1)));
    await app.saveArtwork(art('b', DateTime(2026, 12, 2), DateTime(2026, 12, 2)));
    await app.saveArtwork(art('a', DateTime(2026, 12, 1), DateTime(2026, 12, 3))); // painted on today
    expect(app.savedArtworks.map((a) => a.id), ['a', 'b']);

    final again = provider();
    await again.init();
    expect(again.savedArtworks.map((a) => a.id), ['a', 'b'], reason: 'kept that way on the device');
  });

  group('a stored value that cannot be read (D4)', () {
    Map<String, Object?> entry(String id) => SavedArtwork(
          id: id,
          originalImageId: 'animals_1f408',
          originalImagePath: 'assets/pages/animals/1f408.png',
          savedImagePath: 'artworks/$id/image.png',
          thumbnailPath: 'artworks/$id/thumb.png',
          name: 'Kedi',
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ).toJson();

    Future<StorageService> storageWith(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues(values);
      final s = StorageService(documentsDirectory: () async => docs);
      await s.init();
      return s;
    }

    test('one bad gallery entry is skipped, the others stay, and the text is kept', () async {
      final raw = jsonEncode([entry('a'), entry('bad')..remove('name'), entry('b')]);
      final s = await storageWith({'saved_artworks': raw});
      expect((await s.getSavedArtworks()).map((a) => a.id), ['a', 'b']);
      expect((await SharedPreferences.getInstance()).getString('saved_artworks_unreadable'), raw);
    });

    test('a gallery list that is not JSON reads as empty and saving works again', () async {
      final s = await storageWith({'saved_artworks': '[{not json'});
      expect(await s.getSavedArtworks(), isEmpty);
      await s.saveArtwork(SavedArtwork.fromJson(entry('new')));
      expect((await s.getSavedArtworks()).map((a) => a.id), ['new']);
      expect((await SharedPreferences.getInstance()).getString('saved_artworks_unreadable'), '[{not json');
    });

    test('settings that are not JSON or have a wrong type give the defaults', () async {
      expect((await (await storageWith({'user_settings': '{oops'})).getUserSettings()).soundEnabled, isTrue);
      final wrongType = await storageWith({'user_settings': jsonEncode({'soundEnabled': 'yes'})});
      expect((await wrongType.getUserSettings()).ageMode, UserSettings().ageMode);
    });

    test('imported pages that cannot be read read as none', () async {
      expect(await (await storageWith({'imported_images': '{oops'})).getImportedImages(), isEmpty);
    });
  });
}
