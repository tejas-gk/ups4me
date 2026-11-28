import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';

/// On-device smoke: the real app runs on Android and logs in against the live
/// backend, and the dashboard loads (incl. the admin "Total users" card, which
/// exercises the page_size<=100 fix). Deeper navigation is covered by the
/// screenshot runs + the hermetic widget tests.
/// Run: flutter test integration_test/app_test.dart -d emulator-5554 \
///        --dart-define=API_BASE_URL=http://10.0.2.2:8100/api/v1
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

  testWidgets('login → dashboard on device against live backend',
      (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));

    await _pumpUntil(tester, find.text('Sign in'), label: 'login screen');
    expect(find.text('Welcome back'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'admin@example.com');
    await tester.enterText(fields.at(1), 'AdminPass123!');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Sign in'));

    await _pumpUntil(tester, find.text('Access level'), label: 'dashboard');
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Total users'), findsOneWidget); // page_size<=100 fix
    expect(find.text('Franchises'), findsOneWidget);
  });
}
