import 'package:cobi_paint_mobile/models/coloring_image.dart';
import 'package:cobi_paint_mobile/services/sound_service.dart';
import 'package:cobi_paint_mobile/services/speech_service.dart';
import 'package:cobi_paint_mobile/services/voice_service.dart';
import 'package:cobi_paint_mobile/services/word_voice.dart';
import 'package:flutter_test/flutter_test.dart';

/// The bundle as [assets] say, the real clip lookup, and the clips that
/// would have played instead of the audio plugin.
class _Clips extends VoiceService {
  _Clips([super.assets = const []]) : super.bundling();

  final played = <String>[];

  @override
  Future<void> say(String key, {required String languageCode, bool screenReader = false}) async {
    if (enabled && !screenReader) played.add('$languageCode/$key');
  }

  @override
  Future<void> stop() async {}
}

/// The device's speech without the platform channel.
class _Speech extends SpeechService {
  _Speech({this.voice = true});

  final bool voice;
  final spoken = <String>[];

  @override
  Future<bool> canSpeak(String language) async => voice && language == 'en-US';

  @override
  Future<bool> speak(String text, {required String language}) async {
    spoken.add('$language $text');
    return voice;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  const cat = ColoringImage(
    id: 'animals_1f408',
    name: 'Kedi',
    nameEn: 'Cat',
    category: 'animals',
    imagePath: 'assets/pages/animals/1f408.png',
  );
  const catClip = 'assets/voice/en/word_cat.mp3';

  setUp(() => SoundService().setSoundEnabled(true));
  tearDown(() => SoundService().setSoundEnabled(true));

  test('a bundled clip is played and the device speech stays quiet', () async {
    final clips = _Clips([catClip]);
    final speech = _Speech();
    final voice = WordVoice(clips: clips, speech: speech);

    expect(await voice.canSay(cat), isTrue);
    await voice.say(cat);
    expect(clips.played, ['en/word_cat']);
    expect(speech.spoken, isEmpty);
  });

  test('a clip counts even on a device with no English voice', () async {
    final voice = WordVoice(clips: _Clips([catClip]), speech: _Speech(voice: false));
    expect(await voice.canSay(cat), isTrue);
  });

  test('with no clip the device says the English word in American English', () async {
    final clips = _Clips(['assets/voice/en/word_dog.mp3', 'assets/voice/tr/word_cat.mp3']);
    final speech = _Speech();
    final voice = WordVoice(clips: clips, speech: speech);

    expect(await voice.canSay(cat), isTrue);
    await voice.say(cat);
    expect(clips.played, isEmpty, reason: 'word clips are English only; another word is not this one');
    expect(speech.spoken, ['en-US Cat']);
  });

  test('with neither a clip nor a device voice the word cannot be heard', () async {
    final voice = WordVoice(clips: _Clips(), speech: _Speech(voice: false));
    expect(await voice.canSay(cat), isFalse);
    expect(await voice.canSpeakDevice(), isFalse);
  });

  test('the sound switch silences the clip and the device speech', () async {
    SoundService().setSoundEnabled(false);
    final clips = _Clips([catClip]);
    final speech = _Speech();
    final voice = WordVoice(clips: clips, speech: speech);

    expect(await voice.canSay(cat), isFalse);
    await voice.say(cat);
    await WordVoice(clips: _Clips(), speech: speech).say(cat);
    expect(clips.played, isEmpty);
    expect(speech.spoken, isEmpty);
  });

  test('the spoken-names switch silences the word too', () async {
    final clips = _Clips([catClip])..enabled = false;
    final speech = _Speech();
    final voice = WordVoice(clips: clips, speech: speech);

    expect(await voice.canSay(cat), isFalse);
    await voice.say(cat);
    expect(clips.played, isEmpty);
    expect(speech.spoken, isEmpty);
  });

  test('word clips alone do not show the spoken-names switch', () async {
    final words = VoiceService.bundling(['assets/voice/en/word_cat.mp3', 'assets/voice/en/word_sun.mp3']);
    expect(await words.hasVoice('en'), isFalse);
    expect(await words.hasVoice('tr'), isFalse);

    final names = VoiceService.bundling(['assets/voice/en/word_cat.mp3', 'assets/voice/en/color_0.mp3']);
    expect(await names.hasVoice('en'), isTrue);
    expect(await names.hasVoice('tr'), isFalse);
  });
}
