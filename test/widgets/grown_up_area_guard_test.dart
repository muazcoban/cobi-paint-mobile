import 'dart:io';

import 'package:cobi_paint_mobile/main.dart';
import 'package:cobi_paint_mobile/providers/app_provider.dart';
import 'package:cobi_paint_mobile/screens/home_screen.dart';
import 'package:cobi_paint_mobile/screens/parents_screen.dart';
import 'package:cobi_paint_mobile/services/sound_service.dart';
import 'package:cobi_paint_mobile/services/storage_service.dart';
import 'package:cobi_paint_mobile/widgets/grown_up_area_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The grown-up area closes when the app goes to the background (bug sweep
/// E6, App Review 1.3), with everything opened from it.
void main() {
  late Directory dir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SoundService.disabled = true;
    dir = Directory.systemTemp.createTempSync('cobi_guard_test');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> background(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('a page opened from the area closes with it; a sheet that only makes the app inactive does not',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => GrownUpAreaGuard(
                child: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Text('inner'))),
                    child: const Text('area'),
                  ),
                ),
              ),
            ),
          ),
          child: const Text('home'),
        ),
      ),
    ));
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('area'));
    await tester.pumpAndSettle();
    expect(find.text('inner'), findsOneWidget);

    // The App Store payment sheet: inactive, then back.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('inner'), findsOneWidget, reason: 'buying keeps the area open');

    await background(tester);
    expect(find.text('inner'), findsNothing);
    expect(find.text('area'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('the parents area opened through the gate closes when the app goes to the background', (tester) async {
    final app = AppProvider(
      storage: StorageService(documentsDirectory: () async => Directory('${dir.path}/docs')..createSync()),
      cacheDirectory: () async => Directory('${dir.path}/cache')..createSync(),
    );
    await tester.pumpWidget(CobiPaintApp(app: app));
    for (var i = 0; i < 240 && find.byType(HomeScreen).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    final task = tester.widget<Text>(find.byKey(const ValueKey('gate-task'))).data!;
    final parts = task.split(' × ');
    final product = int.parse(parts[0]) * int.parse(parts[1].split(' ').first);
    for (final d in product.toString().split('')) {
      await tester.tap(find.byKey(ValueKey('gate-digit-$d')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(ParentsScreen), findsOneWidget, reason: 'the gate opened');

    await background(tester);
    expect(find.byType(ParentsScreen), findsNothing, reason: 'back on the home screen, behind the gate again');
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
  });
}
