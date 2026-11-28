import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';

/// Screenshots the technician flow (bottom nav, Jobs list, job detail, Profile)
/// against the live backend, logged in as the seeded technician.
/// Run via flutter drive with the screenshot driver.
Future<void> _until(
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

  testWidgets('technician: dashboard → jobs → detail → profile', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _until(tester, find.text('Sign in'), label: 'login');
    await binding.convertFlutterSurfaceToImage();

    // Sign in as the seeded technician.
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'tech@example.com');
    await tester.enterText(fields.at(1), 'TechPass123');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Sign in'));

    // Dashboard (bottom nav visible).
    await _until(tester, find.text('Access level'), label: 'dashboard');
    await tester.pump(const Duration(milliseconds: 800));
    await binding.takeScreenshot('t01-dashboard');

    // Jobs tab.
    await tester.tap(find.text('Jobs'));
    await _until(tester, find.textContaining('UPS4ME'), label: 'jobs list');
    await tester.pump(const Duration(milliseconds: 600));
    await binding.takeScreenshot('t02-jobs');

    // Open the first job.
    await tester.tap(find.textContaining('UPS4ME').first);
    await _until(tester, find.text('On-site steps'), label: 'job detail');
    await tester.pump(const Duration(milliseconds: 600));
    await binding.takeScreenshot('t03-job-detail');

    // Back to Jobs, then Profile tab.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await _until(tester, find.text('Appearance'), label: 'profile');
    await tester.pump(const Duration(milliseconds: 500));
    await binding.takeScreenshot('t04-profile');
  });
}
