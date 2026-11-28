import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// On-device runtime smoke for the batch12 mobile role split against the live
/// local backend: the three new mobile-only executive roles, customer support's
/// Cases tab, and the "web-only" shell for the desk roles.
///
/// Run (Android emulator):
///   flutter test integration_test/batch12_smoke_test.dart -d emulator-5554 \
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

  testWidgets('warehouse executive: procurement + dispatch tabs', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'whexec@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    // Mobile-only supply executive nav.
    await _pumpUntil(tester, find.text('Procurement'), label: 'procurement tab');
    await _pumpUntil(tester, find.text('Dispatch'), label: 'dispatch tab');
    await tester.tap(find.text('Procurement').last);
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Procurement'),
        label: 'procurement screen');
    await tester.tap(find.text('Dispatch').last);
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Dispatch'), label: 'dispatch screen');
  });

  testWidgets('franchise executive: inventory + dispatch tabs', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'franexec@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    await _pumpUntil(tester, find.text('Inventory'), label: 'inventory tab');
    await _pumpUntil(tester, find.text('Dispatch'), label: 'dispatch tab');
    await tester.tap(find.text('Inventory').last);
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Inventory'), label: 'inventory screen');
  });

  testWidgets('logistics executive: orders tab', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'logexec@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    await _pumpUntil(tester, find.text('Orders'), label: 'orders tab');
    await tester.tap(find.text('Orders').last);
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Orders'), label: 'orders screen');
  });

  testWidgets('customer support: support cases tab renders', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'support@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    await _pumpUntil(tester, find.text('Cases'), label: 'cases tab');
    await tester.tap(find.text('Cases').last);
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Support cases'),
        label: 'support cases screen');
  });

  testWidgets('service manager: technician bench tab → register form', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'svcmgr@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    // The delegated technician bench (batch12b).
    await _pumpUntil(tester, find.text('Team'), label: 'team tab');
    await tester.tap(find.text('Team').last);
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Technicians'), label: 'technicians screen');
    // ...and they can register a new one from here.
    await _pumpUntil(tester, find.text('New technician'), label: 'register FAB');
    await tester.tap(find.text('New technician'));
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'New technician'), label: 'register form');
    await _pumpUntil(tester, find.text('Register technician'), label: 'submit button');
  });

  testWidgets('finance (web-only role): minimal shell, no ops tabs', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'finance@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    // The desk roles were cleaned off mobile — no Invoices/Procurement/Reports tabs.
    expect(find.text('Invoices'), findsNothing);
    expect(find.text('Procurement'), findsNothing);
    expect(find.text('Reports'), findsNothing);
  });
}
