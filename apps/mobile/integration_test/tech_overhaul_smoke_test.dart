import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// On-device runtime smoke for the Technician overhaul screens against the live
/// local backend: a technician opens a completed job and reaches the post-report
/// Warranty + AMC sections (register/extend + Sell an AMC), and a finance user
/// reaches the extended-warranty approval inbox from the dashboard.
///
/// Run (Android emulator):
///   flutter test integration_test/tech_overhaul_smoke_test.dart -d emulator-5554 \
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

  testWidgets('technician: completed job → Warranty + AMC sections → AMC purchase',
      (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _login(tester, 'tech@ups4me.dev');

    await _pumpUntil(tester, find.text('Dashboard'), label: 'dashboard');

    // Jobs tab → the seeded completed job ("TechFlow", from tech_e2e.sh).
    await tester.tap(find.text('Jobs').first);
    await _pumpUntil(tester, find.text('TechFlow'), label: 'jobs list');
    await tester.tap(find.text('TechFlow').first);

    // The overhauled job detail: post-report Warranty + AMC sections. They sit
    // lower on the scrollable detail page, so scroll them into view (off-screen
    // ListView children aren't built).
    await _pumpUntil(tester, find.text('Installation progress'), label: 'job detail');
    await tester.pump(const Duration(milliseconds: 600)); // let live warranty/AMC data settle
    await tester.dragUntilVisible(
      find.text('Sell an AMC'),
      find.byType(Scrollable).first,
      const Offset(0, -320),
      duration: const Duration(milliseconds: 80),
    );
    expect(find.text('Sell an AMC'), findsOneWidget);
    expect(find.text('Warranty'), findsWidgets);

    // Sell-AMC opens the plan picker (admin-configured plans are seeded).
    await tester.tap(find.text('Sell an AMC'));
    await _pumpUntil(tester, find.text('Select a plan'), label: 'AMC purchase screen');
    expect(find.text('Purchase AMC'), findsOneWidget);
  });

  // REMOVED (batch12): finance is now a WEB-ONLY role — it no longer has a mobile
  // app surface, so the warranty-extension approval inbox lives on the web only.
  // Finance's minimal mobile shell is covered by batch12_smoke_test.dart
  // ("finance (web-only role): minimal shell, no ops tabs").
}
