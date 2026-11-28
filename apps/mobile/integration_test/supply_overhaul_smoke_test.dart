import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// On-device runtime smoke for the warehouse/supply overhaul screens against the
/// live local backend: the HO Executive franchise-scope selector, and the
/// warehouse dispatch hub + product ledger.
///
/// Run (Android emulator):
///   flutter test integration_test/supply_overhaul_smoke_test.dart -d emulator-5554 \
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
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async => TokenStore().clear());

  testWidgets('HO exec: dashboard → franchise scope selector renders', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'hoexec@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    await _pumpUntil(tester, find.text('Viewing scope'), label: 'scope card');
    await tester.tap(find.text('Viewing scope'));
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Franchise scope'), label: 'scope screen');
    // The seeded Demo franchise appears in the selectable list.
    await _pumpUntil(tester, find.textContaining('Demo'), label: 'franchise list');
  });

  testWidgets('warehouse: dashboard → dispatch hub + product ledger', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'warehouse@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');

    // Dispatch hub.
    await _pumpUntil(tester, find.text('Dispatch requests'), label: 'dispatch card');
    await tester.tap(find.text('Dispatch requests'));
    await _pumpUntil(tester, find.text('Send stock'), label: 'dispatch hub (FAB)');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Product ledger.
    await _pumpUntil(tester, find.text('Product ledger'), label: 'ledger card');
    await tester.tap(find.text('Product ledger'));
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Product ledger'), label: 'ledger screen');
    await _pumpUntil(tester, find.text('New product'), label: 'ledger FAB');
  });

  testWidgets('franchisee: dashboard → stock transfers → request stock', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'franchisee@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');

    // The franchisee supply card (localized HO mirror).
    await _pumpUntil(tester, find.text('Stock transfers'), label: 'transfers card');
    await tester.tap(find.text('Stock transfers'));
    await _pumpUntil(tester, find.text('Request stock'), label: 'transfers hub (FAB)');
    await tester.tap(find.text('Request stock'));
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Request stock'), label: 'request screen');
    await _pumpUntil(tester, find.text('Send request'), label: 'request submit CTA');
  });
}
