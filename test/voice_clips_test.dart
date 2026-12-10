import 'dart:io';

import 'package:cobi_paint_mobile/data/builtin_images.dart';
import 'package:cobi_paint_mobile/data/builtin_scenes.dart';
import 'package:cobi_paint_mobile/engine/document/stroke.dart';
import 'package:cobi_paint_mobile/models/category.dart';
import 'package:cobi_paint_mobile/screens/coloring_screen.dart' show bigPalette;
import 'package:cobi_paint_mobile/services/word_voice.dart';
import 'package:flutter_test/flutter_test.dart';

/// tool/voice/README.md is the list of record for the spoken clips. These
/// tests keep the code, the README and the bundled clips in step with plain
/// file reads and no widget tree, so they pass before a single clip exists.
void main() {
  final readmeKeys = _readmeKeys(File('tool/voice/README.md'));
  // The word card's clip keys. They are not in the README and may be
  // recorded a few at a time; six of them are also Scene keys (word_sun).
  final pageWords = {for (final page in builtInImages.where((p) => p.hasWord)) WordVoice.clipKey(page)};

  test('the README lists both tables, with unique keys of lower-case letters, digits and underscores', () {
    expect(readmeKeys, contains('gate'), reason: 'the main table was read');
    expect(readmeKeys, contains('word_sun'), reason: 'the scene table was read');
    expect(readmeKeys.toSet(), hasLength(readmeKeys.length), reason: 'a key is listed twice');
    final shape = RegExp(r'^[a-z0-9_]+$');
    for (final key in readmeKeys) {
      expect(shape.hasMatch(key), isTrue, reason: '"$key" is not a clip file name');
    }
  });

  test('every key the code speaks has a row in the README', () {
    final spoken = _keysSpokenInCode();
    expect(
      spoken,
      containsAll(['gate', 'fill', 'draw', 'artworks', 'color_0', 'category_animals', 'rainbow', 'scene']),
      reason: 'the scan found the known call sites',
    );
    final missing = spoken.where((key) => !readmeKeys.contains(key)).toList()..sort();
    expect(missing, isEmpty, reason: 'spoken in lib/ but not listed in tool/voice/README.md');
  });

  test('every scene word clip has a row in the README', () {
    final clip = RegExp(r'^assets/voice/(tr|en)/([a-z0-9_]+)\.mp3$');
    for (final scene in builtInScenes) {
      for (final path in scene.clipPaths()) {
        final match = clip.firstMatch(path);
        expect(match, isNotNull, reason: path);
        expect(readmeKeys, contains(match!.group(2)), reason: path);
      }
    }
  });

  test('every page word is a clip file name', () {
    expect(pageWords, isNotEmpty);
    final shape = RegExp(r'^word_[a-z0-9]+(_[a-z0-9]+)*$');
    for (final key in pageWords) {
      expect(shape.hasMatch(key), isTrue, reason: '"$key" is not a clip file name');
    }
  });

  for (final lang in ['tr', 'en']) {
    // Word clips are English only.
    final words = lang == 'en' ? pageWords : const <String>{};

    test('assets/voice/$lang: clips mean a pubspec line, and the README clips are all there or none', () {
      final clips = _clipsIn(Directory('assets/voice/$lang'));
      final pubspec = File('pubspec.yaml').readAsStringSync();
      if (clips.isEmpty) {
        expect(pubspec, isNot(contains('assets/voice/$lang/')), reason: 'no clips, so no pubspec line');
        return;
      }
      expect(
        pubspec,
        contains('    - assets/voice/$lang/\n'),
        reason: 'run python3 tool/voice/process_clips.py --pubspec',
      );
      // Word clips alone do not start the README set; a README clip that is
      // not also a page word does, and then every README clip must be there.
      if (!readmeKeys.any((key) => clips.contains(key) && !words.contains(key))) return;
      final missing = readmeKeys.where((key) => !clips.contains(key)).toList();
      expect(missing, isEmpty, reason: 'clips still to record for $lang');
    });

    test('every word clip in assets/voice/$lang belongs to a page or to the README', () {
      final orphans = [
        for (final key in _clipsIn(Directory('assets/voice/$lang')))
          if (key.startsWith('word_') && !readmeKeys.contains(key) && !words.contains(key))
            'assets/voice/$lang/$key.mp3',
      ]..sort();
      expect(
        orphans,
        isEmpty,
        reason: lang == 'en'
            ? 'no page has this English word (a renamed page?) and the README does not list it'
            : 'word clips are English only: assets/voice/en/',
      );
    });
  }
}

/// The keys of the MP3 files in [folder]; empty when it does not exist.
Set<String> _clipsIn(Directory folder) {
  if (!folder.existsSync()) return {};
  return {
    for (final file in folder.listSync().whereType<File>())
      if (file.path.endsWith('.mp3')) file.uri.pathSegments.last.replaceFirst(RegExp(r'\.mp3$'), ''),
  };
}

/// The first cell of every data row of the README's tables, in order.
List<String> _readmeKeys(File readme) {
  final keys = <String>[];
  final separator = RegExp(r'^[-: ]+$');
  for (final line in readme.readAsLinesSync()) {
    if (!line.startsWith('|')) continue;
    // '| a | b | c |' splits into '', a, b, c, ''.
    final cells = line.split('|').map((cell) => cell.trim()).toList();
    if (cells.length < 4) continue;
    final key = cells[1];
    if (key.isEmpty || key == 'Anahtar' || separator.hasMatch(key)) continue;
    keys.add(key);
  }
  return keys;
}

/// The keys of every `_say(...)`, `sayName(context, ...)` and
/// `VoiceService().say(...)` call under lib/, with the patterns expanded:
/// `color_$index` to the big palette, `category_${category.id}` to the
/// coloring categories, and a brush's `.name` to every BrushKind, the marker
/// speaking as `brush`.
Set<String> _keysSpokenInCode() {
  final keys = <String>{};
  final call = RegExp(r'(?:_say|sayName|\.say)\(');
  final literal = RegExp(r"'([^']*)'");
  final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
  for (final file in files) {
    final source = file.readAsStringSync();
    for (final match in call.allMatches(source)) {
      final arguments = _arguments(source, match.end);
      for (final found in literal.allMatches(arguments)) {
        keys.addAll(_expand(found.group(1)!, file.path));
      }
      if (arguments.contains('.name')) {
        if (!arguments.contains('BrushKind')) {
          fail('${file.path} speaks a .name this test cannot expand: $arguments');
        }
        keys.addAll(BrushKind.values.map((b) => b == BrushKind.marker ? 'brush' : b.name));
      }
    }
  }
  return keys;
}

/// The text between a call's opening parenthesis, which ends at [start], and
/// the parenthesis that closes it.
String _arguments(String source, int start) {
  var depth = 1;
  for (var i = start; i < source.length; i++) {
    final c = source[i];
    if (c == '(') depth++;
    if (c == ')' && --depth == 0) return source.substring(start, i);
  }
  return source.substring(start);
}

Iterable<String> _expand(String literal, String path) {
  if (!literal.contains(r'$')) return [literal];
  if (literal.startsWith(r'color_$')) return List.generate(bigPalette.length, (i) => 'color_$i');
  if (literal.startsWith(r'category_$')) {
    return Category.getDefaultCategories().where((c) => !c.isImportCategory).map((c) => 'category_${c.id}');
  }
  fail('$path speaks "$literal", a pattern this test cannot expand; teach it the pattern');
}
