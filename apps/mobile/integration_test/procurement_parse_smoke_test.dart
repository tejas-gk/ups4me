import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// Regression smoke: the warehouse executive's Procurement tab used to crash with
/// "type 'String' is not a subtype of type 'num?'" because the API sends Decimal
/// fields (gst_percent, unit_cost, line_total, total_amount) as JSON STRINGS.
///
/// Requires an `ordered` PO assigned to whexec that has a GST% on its line.
///
///   flutter test integration_test/procurement_parse_smoke_test.dart -d emulator-5554 \
///     --dart-define=API_BASE_URL=http://10.0.2.2:8100/api/v1
Future<void> _pumpUntil(WidgetTester tester, Finder f,
    {Duration timeout = const Duration(seconds: 40), String? label}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for ${label ?? f.toString()}');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async => TokenStore().clear());

  testWidgets('warehouse executive: Procurement lists a PO with a GST% line', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _pumpUntil(tester, find.text('Sign in'), label: 'login');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'whexec@ups4me.dev');
    await tester.enterText(fields.at(1), 'Test@12345');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Sign in'));

    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');
    await tester.tap(find.text('Procurement').last);
    await _pumpUntil(tester, find.widgetWithText(AppBar, 'Procurement'), label: 'procurement screen');

    // The list actually parsed and rendered the assigned PO (previously: red error).
    await _pumpUntil(tester, find.textContaining('PO-'), label: 'a purchase order row');
    expect(find.textContaining('not a subtype'), findsNothing);
  });
}
