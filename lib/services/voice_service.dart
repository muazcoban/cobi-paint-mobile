import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Short spoken names for a child who cannot read: a category, a colour, the
/// Draw card, and "ask a grown-up" at the gate.
///
/// Only recorded clips are played, from `assets/voice/{lang}/{key}.mp3` (see
/// tool/voice/README.md for the list to record). A missing clip is silently
/// skipped, so the app works before the recordings exist. One player: a new
/// tap cuts the previous clip. Never speaks while a screen reader is on.
class VoiceService {
  VoiceService._();

  static final VoiceService _instance = VoiceService._();

  factory VoiceService() => _instance;

  /// A service that sees only [assets] as bundled and is not the app's
  /// one; tests subclass it to record what would be played.
  @visibleForTesting
  VoiceService.bundling(Iterable<String> assets) : _assets = assets.toSet();

  AudioPlayer? _player;
  Set<String>? _assets;
  bool enabled = true;

  /// Created on the first clip, so a build without clips (and the tests)
  /// never touches the audio plugin.
  /// No position updater: it would ask for a frame on every vsync while a
  /// clip plays, and forever on Android, whose low-latency players never
  /// report the end (see SoundService).
  AudioPlayer get _speaker => _player ??= AudioPlayer()
    ..positionUpdater = null
    ..setPlayerMode(PlayerMode.lowLatency);

  Future<void> _loadManifest() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _assets = manifest.listAssets().where((a) => a.startsWith('assets/voice/')).toSet();
    } catch (e) {
      debugPrint('Voice manifest unavailable: $e');
      _assets = {};
    }
  }

  /// Whether any name clip is bundled for [languageCode]; it shows the
  /// spoken-names switch. Word clips (`word_*`) do not count: English word
  /// clips alone would show the switch in the English app only, and the
  /// sound switch already silences the word in both languages.
  Future<bool> hasVoice(String languageCode) async {
    _assets ?? await _loadManifest();
    final folder = 'assets/voice/$languageCode/';
    return _assets!.any((a) => a.startsWith(folder) && !a.startsWith('${folder}word_'));
  }

  /// Whether every one of [paths] is bundled.
  Future<bool> hasAll(Iterable<String> paths) async {
    _assets ?? await _loadManifest();
    return paths.every(_assets!.contains);
  }

  /// Plays `<key>` in [languageCode] if the clip exists; [screenReader]
  /// (VoiceOver/TalkBack) keeps the app quiet so the two voices never overlap.
  Future<void> say(String key, {required String languageCode, bool screenReader = false}) async {
    if (!enabled || screenReader) return;
    _assets ?? await _loadManifest();
    final path = 'assets/voice/$languageCode/$key.mp3';
    if (!_assets!.contains(path)) return;
    try {
      await _speaker.stop();
      await _speaker.play(AssetSource(path.substring('assets/'.length)));
    } catch (e) {
      debugPrint('Voice clip failed: $e');
    }
  }

  Future<void> stop() async => _player?.stop();
}
