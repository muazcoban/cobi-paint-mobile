import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The device's own speech, for the word card's English word (owner request,
/// 10 Dec 2026). Never a network voice: iOS speaks with AVSpeechSynthesizer,
/// which runs on the device; Android uses TextToSpeech only with an installed
/// voice that needs no connection (`MainActivity.kt`, `AppDelegate.swift`,
/// channel `cobi.paint/speech`). No plugin, so nothing else comes with it.
///
/// Where the platform side is missing (tests, desktop, web) or there is no
/// offline voice, [canSpeak] is false and the card shows the word only.
class SpeechService {
  SpeechService({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('cobi.paint/speech');

  static SpeechService _instance = SpeechService();

  /// The app's speech; tests replace it with one on a mocked channel.
  static SpeechService get instance => _instance;

  @visibleForTesting
  static set instance(SpeechService service) => _instance = service;

  final MethodChannel _channel;
  final Map<String, Future<bool>> _canSpeak = {};

  /// A platform that never answers (no speech engine on an Android device)
  /// must not keep the card waiting.
  static const _timeout = Duration(seconds: 3);

  /// Whether an offline voice for [language] (a BCP 47 tag such as "en-US")
  /// is on this device. Asked once per language.
  Future<bool> canSpeak(String language) => _canSpeak[language] ??= _ask('canSpeak', {'language': language});

  /// Speaks [text] in [language], cutting off what was being said. False when
  /// nothing could be spoken.
  Future<bool> speak(String text, {required String language}) {
    if (text.trim().isEmpty) return Future.value(false);
    return _ask('speak', {'text': text, 'language': language});
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop').timeout(_timeout);
    } on MissingPluginException {
      // No speech on this platform.
    } catch (e) {
      debugPrint('Speech stop failed: $e');
    }
  }

  Future<bool> _ask(String method, Map<String, Object?> arguments) async {
    try {
      final answer = await _channel.invokeMethod<bool>(method, arguments).timeout(_timeout);
      return answer ?? false;
    } on MissingPluginException {
      return false;
    } on TimeoutException {
      debugPrint('Speech $method did not answer');
      return false;
    } on PlatformException catch (e) {
      debugPrint('Speech $method failed: $e');
      return false;
    }
  }
}
