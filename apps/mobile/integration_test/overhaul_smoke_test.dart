import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// On-device runtime smoke for the Sales overhaul screens: a sales exec logs in,
/// opens the lead form, and reaches the new searchable product-type requirement
/// picker (Phase 1 — the most complex new UI). Proves the new models/providers/
/// screens render at runtime against the live local backend.
///
/// Run (Android emulator):
///   flutter test integration_test/overhaul_smoke_test.dart -d emulator-5554 \
///     --dart-define=API_BASE_URL=http://10.0.2.2:8100/api/v1
/// Run (iOS simulator): API_BASE_URL=http://127.0.0.1:8100/api/v1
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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Each scenario logs in as a different role; clear any persisted session so a
  // prior test's login doesn't leak into the next (secure storage persists on-device).
  setUp(() async => TokenStore().clear());

  testWidgets('sales → lead form → dynamic requirement picker renders',
      (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));

    // 1) Login as a sales executive.
    await _pumpUntil(tester, find.text('Sign in'), label: 'login screen');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'sales@ups4me.dev');
    await tester.enterText(fields.at(1), 'Test@12345');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Sign in'));

    // 2) Dashboard loads.
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');

    // 3) Go to the Leads tab.
    await tester.tap(find.text('Leads').first);
    await _pumpUntil(tester, find.text('New lead'), label: 'leads list + FAB');

    // 4) Open the new-lead form.
    await tester.tap(find.widgetWithText(FloatingActionButton, 'New lead'));
    await _pumpUntil(tester, find.text('Add requirement'), label: 'lead form');
    expect(find.text('Customer name'), findsOneWidget);

    // 5) Open the searchable product-type requirement picker (Phase 1).
    await tester.tap(find.text('Add requirement'));
    // The seeded "UPS" product type appears in the searchable picker list.
    await _pumpUntil(tester, find.text('UPS'), label: 'product-type picker');

    // 6) Pick UPS → the dynamic requirement form renders its configured fields.
    await tester.tap(find.text('UPS').first);
    await _pumpUntil(tester, find.text('Specification'), label: 'requirement field form');
    expect(find.text('Add requirement'), findsWidgets); // the submit CTA
  });

  testWidgets('service manager → order screen renders the 3 panes + SM header',
      (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));

    await _pumpUntil(tester, find.text('Sign in'), label: 'login screen');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'svcmgr@ups4me.dev');
    await tester.enterText(fields.at(1), 'Test@12345');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Sign in'));

    // Service-manager dashboard loads; scroll to its Orders quick-link card.
    await _pumpUntil(tester, find.text('Dashboard'), label: 'SM dashboard');
    await tester.scrollUntilVisible(
      find.text('Orders'),
      250,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    await tester.tap(find.text('Orders').first);

    // Orders list → open the first assigned order (rows show ORD-xxxxx).
    await _pumpUntil(tester, find.textContaining('ORD-'), label: 'orders list');
    await tester.tap(find.textContaining('ORD-').first);

    // Order detail renders the assigned-SM header + the Payments pane (top).
    await _pumpUntil(tester, find.text('Payments'), label: 'order detail');
    // An order a service manager can see is by definition already transferred to
    // them, so the handling card reads "Handled by" (not the pre-transfer label).
    expect(find.text('Handled by'), findsOneWidget);

    // Scroll to confirm the Delivery + Installation panes also build.
    await tester.scrollUntilVisible(
      find.text('Installation'),
      250,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    expect(find.text('Installation'), findsOneWidget);
  });
}
