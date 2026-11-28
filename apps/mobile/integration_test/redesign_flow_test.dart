import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/common/ui.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// Flow regression for the "Brand Hero" UI revamp: for each mobile role with
/// local data, sign in, visit EVERY bottom-nav tab, open the first record on
/// each list, and come back. Any build/layout exception (incl. overflow) fails
/// the run. Screenshots are captured for visual review.
///
/// Run: flutter drive --driver=test_driver/integration_test.dart \
///   --target=integration_test/redesign_flow_test.dart -d emulator-5554 \
///   --dart-define=API_BASE_URL=http://10.0.2.2:8100/api/v1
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

Future<void> _settle(WidgetTester tester, [int ms = 2000]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final _tappableCard = find.byWidgetPredicate((w) => w is AppCard && w.onTap != null);

Future<void> _login(WidgetTester tester, String email, String password,
    {IntegrationTestWidgetsFlutterBinding? convert}) async {
  await tester.pumpWidget(const ProviderScope(child: UpsApp()));
  await _pumpUntil(tester, find.text('Welcome back'), label: 'login');
  if (convert != null) await convert.convertFlutterSurfaceToImage();
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), email);
  await tester.enterText(fields.at(1), password);
  await tester.pump(const Duration(milliseconds: 200));
  _log('login $email');
  await tester.tap(find.text('Sign in').last);
  await _pumpUntil(tester, find.byTooltip('Profile'), label: 'shell');
  await _settle(tester);
}

/// Open the first tappable card on the current screen (if any), screenshot the
/// detail it leads to, then go back.
void _log(String m) => debugPrint('FLOW> $m');

Future<void> _openFirstAndBack(
  WidgetTester tester,
  IntegrationTestWidgetsFlutterBinding binding,
  String shot,
) async {
  _log('open first card for $shot (${_tappableCard.evaluate().length} found)');
  if (_tappableCard.evaluate().isEmpty) return;
  await tester.tap(_tappableCard.first, warnIfMissed: false);
  await _settle(tester, 3000);
  await binding.takeScreenshot(shot);
  final back = find.byType(BackButton);
  if (back.evaluate().isNotEmpty) {
    await tester.tap(back.first);
  } else {
    await tester.pageBack();
  }
  await _settle(tester, 1500);
}

Future<void> _walkRole(
  WidgetTester tester,
  IntegrationTestWidgetsFlutterBinding binding,
  String prefix,
  List<String> tabs,
) async {
  await binding.takeScreenshot('$prefix-00-dashboard');
  await _openFirstAndBack(tester, binding, '$prefix-01-dashboard-detail');
  var i = 2;
  for (final tab in tabs) {
    _log('tab $tab');
    await tester.tap(find.byTooltip(tab));
    await _settle(tester, 2500);
    final n = (i++).toString().padLeft(2, '0');
    await binding.takeScreenshot('$prefix-$n-${tab.toLowerCase()}');
    if (tab != 'Profile' && tab != 'Alerts') {
      await _openFirstAndBack(tester, binding, '$prefix-$n-${tab.toLowerCase()}-detail');
    }
  }
  // Profile sub-tabs render.
  await tester.tap(find.text('Security'));
  await _settle(tester, 1200);
  await tester.tap(find.text('Appearance'));
  await _settle(tester, 1200);
  await binding.takeScreenshot('$prefix-99-appearance');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async => TokenStore().clear());

  testWidgets('technician: every tab + a record from each list', (tester) async {
    await _login(tester, 'tech@example.com', 'TechPass123', convert: binding);
    await _walkRole(tester, binding, 'tech', ['Jobs', 'Service', 'Alerts', 'Profile']);
  });

  testWidgets('sales executive: every tab + a record from each list', (tester) async {
    await _login(tester, 'sales@example.com', 'Demo1234!', convert: binding);
    await _walkRole(tester, binding, 'sales', ['Leads', 'Customers', 'Alerts', 'Profile']);
  });

  testWidgets('customer support (dark): every tab + a record from each list', (tester) async {
    await _login(tester, 'support@example.com', 'Demo1234!', convert: binding);
    await _walkRole(tester, binding, 'support', ['Service', 'Cases', 'Customers', 'Alerts', 'Profile']);
  });
}
