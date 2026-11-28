import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/common/ui.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// On-device smoke for the GST/codes/finance/sale-registry overhaul against the
/// live local backend.
///
/// Run (Android emulator):
///   flutter test integration_test/gst_finance_shots_test.dart -d emulator-5554 \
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

  testWidgets('ho exec: dashboard → Sale Registry → customer drill-down', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'hoexec@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    await _pumpUntil(tester, find.text('Sale Registry'), label: 'sale registry card');
    await binding.takeScreenshot('g01-dashboard');

    await tester.tap(find.text('Sale Registry'));
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Sale Registry'), label: 'registry screen');
    await _pumpUntil(tester, find.text('units sold'), label: 'product rows');
    await tester.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('g02-sale-registry');

    // Drill into the first sold product.
    await tester.tap(find.text('units sold').first);
    await _pumpUntil(
      tester,
      find.byWidgetPredicate((w) => w is Text && (w.data == 'In warranty' || w.data == 'Not in warranty')),
      label: 'customer rows',
    );
    await tester.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('g03-registry-customers');
  });

  testWidgets('franchisee: new lead has an Inquiry date field', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'franchisee@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');

    await tester.tap(find.text('Leads').first);
    await _pumpUntil(tester, find.byType(FloatingActionButton), label: 'leads FAB');
    await tester.tap(find.byType(FloatingActionButton).first);
    await _pumpUntil(tester, find.text('Inquiry date'), label: 'inquiry date field');
    await tester.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('g04-lead-inquiry-date');
  });

  testWidgets('hoexec: reports show corrected KPIs', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'hoexec@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');

    await tester.tap(find.text('Reports').first);
    await _pumpUntil(tester, find.text('Revenue (net)'), label: 'net revenue KPI');
    await _pumpUntil(tester, find.text('Outstanding'), label: 'outstanding KPI');
    await tester.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('g05-reports');
  });

  testWidgets('warehouse: product form uses Price excl. GST + no code input', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'warehouse@ups4me.dev');
    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');

    await _pumpUntil(tester, find.text('Product ledger'), label: 'ledger card');
    await tester.tap(find.text('Product ledger'));
    await _pumpUntil(tester, find.text('New product'), label: 'ledger FAB');
    await tester.tap(find.text('New product'));
    await _pumpUntil(tester, find.text('Price excl. GST (₹)'), label: 'price label');
    await tester.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('g06-product-form');
    // On create there is no manual Code field.
    expect(find.widgetWithText(LabeledField, 'Code'), findsNothing);
  });
}
