import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs before every test file in `test/`. The word card's device speech
/// (`cobi.paint/speech`, lib/services/speech_service.dart) answers "no
/// voice" at once in every test, so no request waits on its 3 s time-out
/// after a page closes. A test that wants a voice installs its own handler.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const speech = MethodChannel('cobi.paint/speech');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() => messenger.setMockMethodCallHandler(speech, (call) async => call.method == 'stop' ? null : false));
  tearDown(() => messenger.setMockMethodCallHandler(speech, null));
  await testMain();
}
