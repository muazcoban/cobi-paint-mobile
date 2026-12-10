import '../models/coloring_image.dart';
import 'sound_service.dart';
import 'speech_service.dart';
import 'voice_service.dart';

/// The word card's voice. A recorded clip `assets/voice/en/word_<word>.mp3`
/// comes first when one is bundled (the council's rule for spoken words is
/// a human voice); otherwise the device's own offline speech says the word;
/// otherwise nothing is heard and the card shows the word only. The Parents
/// switches for sound effects and for spoken names both silence it.
class WordVoice {
  WordVoice({VoiceService? clips, SpeechService? speech})
      : _clips = clips ?? VoiceService(),
        _speech = speech ?? SpeechService.instance;

  final VoiceService _clips;
  final SpeechService _speech;

  /// The word is English; American spelling, like the app's English text.
  static const language = 'en-US';

  /// The recorded clip's key: `word_` and the English word in lower case,
  /// spaces and hyphens as `_` (`word_ice_cream`, `word_t_rex`). The key is
  /// the word, not the page: two pages with one word share a clip, and so
  /// does the Scene mode (tool/voice/README.md, `word_tree`).
  static String clipKey(ColoringImage page) {
    final word = page.nameEn.toLowerCase().replaceAll('ñ', 'n').replaceAll(RegExp('[^a-z0-9]+'), '_');
    return 'word_${word.replaceAll(RegExp(r'^_+|_+$'), '')}';
  }

  /// Word clips are English only, whatever the app's language.
  static const _clipLanguage = 'en';

  static String _clipPath(ColoringImage page) => 'assets/voice/$_clipLanguage/${clipKey(page)}.mp3';

  /// The spoken-names switch only shows once clips are bundled, so the
  /// sound switch, which every parent sees, silences the word too.
  bool get _enabled => _clips.enabled && SoundService().soundEnabled;

  /// Whether a word with no recorded clip can be heard: the switches are
  /// on and the device has an offline English voice.
  Future<bool> canSpeakDevice() async => _enabled && await _speech.canSpeak(language);

  /// Whether [page]'s word can be heard on this device. A screen that asks
  /// for many words passes its one [deviceVoice] answer.
  Future<bool> canSay(ColoringImage page, {Future<bool>? deviceVoice}) async {
    if (!_enabled || !page.hasWord) return false;
    if (await _clips.hasAll([_clipPath(page)])) return true;
    return deviceVoice ?? _speech.canSpeak(language);
  }

  /// Says [page]'s English word once, cutting off what was playing.
  Future<void> say(ColoringImage page) async {
    if (!_enabled || !page.hasWord) return;
    if (await _clips.hasAll([_clipPath(page)])) {
      await _clips.say(clipKey(page), languageCode: _clipLanguage);
      return;
    }
    await _speech.speak(page.nameEn, language: language);
  }

  Future<void> stop() async {
    await _clips.stop();
    await _speech.stop();
  }
}
