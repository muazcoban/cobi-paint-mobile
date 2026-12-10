import 'package:cobi_paint_mobile/services/speech_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cobi.paint/speech.test');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('asks the platform once per language whether an offline voice is there', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'canSpeak' && (call.arguments as Map)['language'] == 'en-US';
    });
    final speech = SpeechService(channel: channel);

    expect(await speech.canSpeak('en-US'), isTrue);
    expect(await speech.canSpeak('en-US'), isTrue);
    expect(await speech.canSpeak('fr-FR'), isFalse);
    expect(calls.map((c) => c.method), ['canSpeak', 'canSpeak'], reason: 'the answer for en-US is kept');
  });

  test('a no is asked again next time, so an engine that started late is heard', () async {
    var ready = false;
    var asked = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked++;
      return ready;
    });
    final speech = SpeechService(channel: channel);

    expect(await speech.canSpeak('en-US'), isFalse);
    ready = true;
    expect(await speech.canSpeak('en-US'), isTrue, reason: 'the first no was not kept');
    expect(await speech.canSpeak('en-US'), isTrue);
    expect(asked, 2, reason: 'the yes is kept');
  });

  test('speaks the text in the language and reports whether it was spoken', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    final speech = SpeechService(channel: channel);

    expect(await speech.speak('Elephant', language: 'en-US'), isTrue);
    expect(calls.single.method, 'speak');
    expect(calls.single.arguments, {'text': 'Elephant', 'language': 'en-US'});
    expect(await speech.speak('  ', language: 'en-US'), isFalse, reason: 'nothing to say');
    expect(calls, hasLength(1));
  });

  test('without the platform side (tests, desktop, web) the word card stays silent', () async {
    final speech = SpeechService(channel: channel); // no handler: MissingPluginException
    expect(await speech.canSpeak('en-US'), isFalse);
    expect(await speech.speak('Cat', language: 'en-US'), isFalse);
    await speech.stop(); // does not throw
  });

  test('without the platform side the channel is not asked again', () async {
    var asked = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked++;
      throw MissingPluginException();
    });
    final speech = SpeechService(channel: channel);
    expect(await speech.canSpeak('en-US'), isFalse);
    expect(await speech.canSpeak('en-US'), isFalse);
    expect(await speech.speak('Cat', language: 'en-US'), isFalse);
    await speech.stop();
    expect(asked, 1);
  });

  test('a platform error reads as no voice', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'tts'));
    final speech = SpeechService(channel: channel);
    expect(await speech.canSpeak('en-US'), isFalse);
    expect(await speech.speak('Cat', language: 'en-US'), isFalse);
  });

  test('a platform that never answers does not keep the card waiting', () {
    messenger.setMockMethodCallHandler(channel, (call) => Future<Object?>.delayed(const Duration(minutes: 1)));
    final speech = SpeechService(channel: channel);
    // The three-second timeout answers false; see SpeechService._timeout.
    expect(speech.canSpeak('en-US'), completion(isFalse));
  }, timeout: const Timeout(Duration(seconds: 10)));
}
