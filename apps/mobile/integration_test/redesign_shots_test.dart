import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/common/ui.dart';

/// Screenshots the "Brand Hero" redesign's main pages (login, dashboard, jobs,
/// job detail, profile) as the seeded technician against the live backend.
/// Run via `flutter drive` with the screenshot driver.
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

Future<void> _settle(WidgetTester tester, [int ms = 1200]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('redesign: login → dashboard → jobs → detail → profile', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: UpsApp()));
    await _until(tester, find.text('Welcome back'), label: 'login');
    await binding.convertFlutterSurfaceToImage();
    await _settle(tester);
    await binding.takeScreenshot('r01-login');

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'tech@example.com');
    await tester.enterText(fields.at(1), 'TechPass123');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Sign in').last);

    await _until(tester, find.text('Up next'), label: 'dashboard');
    await _settle(tester, 1500);
    await binding.takeScreenshot('r02-dashboard');

    await tester.tap(find.byTooltip('Jobs'));
    await _until(tester, find.byType(TimeTile), label: 'jobs list');
    await _settle(tester);
    await binding.takeScreenshot('r03-jobs');

    await tester.tap(find.byType(TimeTile).first);
    await _until(tester, find.text('Steps'), label: 'job detail');
    await _settle(tester, 1500);
    await binding.takeScreenshot('r04-job-detail');

    await tester.pageBack();
    await _settle(tester);
    await tester.tap(find.byTooltip('Profile'));
    await _until(tester, find.text('Appearance'), label: 'profile');
    await _settle(tester);
    await binding.takeScreenshot('r05-profile');
  });
}
