import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/app/providers.dart';
import 'package:ups4me_mobile/core/storage/last_route_store.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// On-device proof for the navigation-trap fix.
///
/// Opening a full-screen page such as Sale Registry used to be a one-way door: it
/// lives outside the bottom-nav shell, the location was persisted, and on relaunch
/// it came back as the ONLY page in the stack — no back arrow, and reinstalling was
/// the only escape.
Future<void> _pumpUntil(WidgetTester tester, Finder f,
    {Duration timeout = const Duration(seconds: 40), String? label}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for ${label ?? f.toString()}');
}

Future<void> _login(WidgetTester tester, String email) async {
  await _pumpUntil(tester, find.text('Sign in'), label: 'login');
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), email);
  await tester.enterText(fields.at(1), 'Test@12345');
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(find.text('Sign in'));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await TokenStore().clear();
    await LastRouteStore().clear();
  });

  testWidgets('Sale Registry opens with a back button and can be left', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'sales@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');

    await tester.tap(find.text('Sale Registry'));
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Sale Registry'),
        label: 'sale registry');

    // The way out exists: a real back arrow, because the page was pushed.
    expect(find.byType(BackButton), findsOneWidget,
        reason: 'Sale Registry must never be a dead end');
    await tester.tap(find.byType(BackButton));
    await _pumpUntil(tester, find.text('Dashboard'), label: 'back on the dashboard');

    // ...and the trapped location was never written to disk.
    final saved = await LastRouteStore().read();
    expect(saved, isNot('/sale-registry'),
        reason: 'a full-screen page must never be persisted for restore');
  });

  testWidgets('an already-trapped install heals itself on next launch', (tester) async {
    // Exactly the state a stuck phone is in: the trapped location on disk.
    await LastRouteStore().save('/sale-registry');

    // Relaunch with that stored location, as the real app does at startup.
    await tester.pumpWidget(ProviderScope(
      overrides: [restoreRouteProvider.overrideWithValue('/sale-registry')],
      child: const UpsApp(),
    ));
    await _login(tester, 'sales@ups4me.dev');

    // We land on the dashboard, NOT on the trapped page.
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard after relaunch');
    expect(find.widgetWithText(AppBar, 'Sale Registry'), findsNothing,
        reason: 'a stale trapped location must be ignored, not restored');

    // The bad value is erased, so it cannot come back.
    expect(await LastRouteStore().read(), isNot('/sale-registry'));
  });
}
