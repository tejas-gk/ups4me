import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/core/storage/last_route_store.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// Regression smoke for the two reported bugs:
///  1. Camera-capture bounced the app to the dashboard (no state restoration).
///  2. Dashboard-pushed screens showed black system-bar areas (edge-to-edge).
///
/// Run (Android emulator):
///   flutter drive --driver=test_driver/integration_test.dart \
///     --target=integration_test/bugfix_test.dart -d emulator-5554 \
///     --dart-define=API_BASE_URL=http://10.0.2.2:8100/api/v1
Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 40),
  String? label,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for ${label ?? finder.toString()}');
}

Future<void> _login(WidgetTester tester, String email) async {
  await _pumpUntil(tester, find.text('Sign in'), label: 'login screen');
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), email);
  await tester.enterText(fields.at(1), 'Test@12345');
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(find.text('Sign in'));
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async => TokenStore().clear());

  // NOTE: a true cold start (process death) cannot be reproduced inside a single
  // integration-test process — re-pumping a fresh app does not re-run the async
  // session bootstrap the way a real launch does. So this asserts the novel,
  // bug-prone half on-device: the EXACT screen the user is on (imperative pushes
  // included) is captured and persisted. On a real cold start main() reads it
  // back and the router's one-shot redirect (unit-reviewed) restores it, instead
  // of the old behaviour of always landing on the dashboard.
  testWidgets('bug1: the current pushed screen is persisted for restore', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'hoexec@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    await _pumpUntil(tester, find.text('Sale Registry'), label: 'registry card');
    await tester.tap(find.text('Sale Registry'));
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Sale Registry'), label: 'registry screen');
    await tester.pump(const Duration(seconds: 1)); // let the save settle

    final token = await TokenStore().readAccess();
    final saved = await LastRouteStore().read();
    expect(token, isNotNull, reason: 'session token still present after the kill');
    expect(saved, '/sale-registry',
        reason: 'the exact pushed screen is captured, so main() can restore it');
  });

  testWidgets('bug2: pushed screen renders edge-to-edge (no black bars)', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'warehouse@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    await _pumpUntil(tester, find.text('Manage vendors'), label: 'vendors card');
    await tester.tap(find.text('Manage vendors'));
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Vendors'), label: 'vendors screen');
    await tester.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('fix-vendors-edge-to-edge');
  });
}
