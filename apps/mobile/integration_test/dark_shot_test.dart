import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';

/// Captures a dark-mode dashboard screenshot. The account is pre-set to
/// theme=dark server-side, so the app renders dark on login — no theme-toggle
/// tap needed (which would collide with the screenshot surface overlay).
/// Run via flutter drive with the screenshot driver.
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
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('dark dashboard screenshot', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));

    // Auto-login if a session persisted, else sign in.
    await _pumpUntil(
      tester,
      find.byWidgetPredicate(
        (w) => w is Text && (w.data == 'Sign in' || w.data == 'Access level'),
      ),
      label: 'login or dashboard',
    );
    if (find.text('Sign in').evaluate().isNotEmpty) {
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'admin@example.com');
      await tester.enterText(fields.at(1), 'AdminPass123!');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Sign in'));
    }

    await _pumpUntil(tester, find.text('Access level'), label: 'dashboard');
    await tester.pump(const Duration(milliseconds: 1500));
    await binding.convertFlutterSurfaceToImage();
    await tester.pump();
    await binding.takeScreenshot('07-dashboard-dark');
  });
}
