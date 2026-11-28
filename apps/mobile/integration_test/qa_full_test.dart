import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/common/ui.dart';
import 'package:ups4me_mobile/core/network/retry_policy.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

/// Full QA walkthrough of the mobile app, role by role, NAVIGATION ONLY (it
/// never submits a form or presses a state-changing action):
///   dashboard → every dashboard quick-link card → back
///   every tab → every filter chip → the "+" form → the first record →
///     inside it: every inner tab + whitelisted navigation buttons → back
///   profile sub-tabs
/// Any build/layout exception (incl. overflow) fails that role's test.
/// Screenshots of every screen are saved for visual review.
///
///   flutter drive --driver=test_driver/integration_test.dart \
///     --target=integration_test/qa_full_test.dart -d emulator-5554 \
///     --dart-define=API_BASE_URL=http://10.0.2.2:8100/api/v1

/// Buttons that only navigate (verified against their onPressed handlers).
const _navLabels = [
  'Open site checklist',
  'Review checklist',
  'Fill commissioning report',
  'Edit report',
  'Reschedule',
  'Obtain stock',
  'Define serial numbers',
  'Sell extended warranty',
  'Sell an AMC',
  'New order',
  'New service request',
  'View lead',
  'View customer',
  'View activity',
];

void _log(String m) => debugPrint('QA> $m');

Future<void> _pumpUntil(WidgetTester tester, Finder finder,
    {Duration timeout = const Duration(seconds: 40), String? label}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for ${label ?? finder.toString()}');
}

Future<void> _settle(WidgetTester tester, [int ms = 2200]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _Qa {
  _Qa(this.tester, this.binding, this.role);
  final WidgetTester tester;
  final IntegrationTestWidgetsFlutterBinding binding;
  final String role;
  int _n = 0;

  Future<void> shot(String what) async {
    final name = '$role-${(_n++).toString().padLeft(2, '0')}-$what'
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    _log('screen $name');
    await binding.takeScreenshot(name);
  }

  bool _rootCanPop() {
    final scaffolds = find.byType(Scaffold);
    if (scaffolds.evaluate().isEmpty) return false;
    final ctx = tester.element(scaffolds.last);
    return Navigator.of(ctx, rootNavigator: true).canPop();
  }

  Future<void> back() async {
    final backBtn = find.byType(BackButton);
    if (backBtn.evaluate().isNotEmpty) {
      await tester.tap(backBtn.last, warnIfMissed: false);
    } else if (_rootCanPop()) {
      await tester.binding.handlePopRoute();
    }
    await _settle(tester, 1500);
  }

  /// Tap [target] (if present), screenshot what it opens, run [inside], go back.
  Future<bool> visit(String what, Finder target, {Future<void> Function()? inside}) async {
    if (target.evaluate().isEmpty) {
      _log('skip $what (not on screen)');
      return false;
    }
    final before = find.byType(BackButton).evaluate().length;
    await tester.ensureVisible(target.first);
    await _settle(tester, 400);
    await tester.tap(target.first, warnIfMissed: false);
    await _settle(tester, 2800);
    await shot(what);
    if (inside != null) await inside();
    final opened = find.byType(BackButton).evaluate().length > before || _rootCanPop();
    if (opened) await back();
    return opened;
  }

  /// Inside a detail/record screen: every inner tab + every nav-only button.
  /// Open the first record card on the current screen (one level deeper).
  Future<void> openFirst(String what, {required int depth}) async {
    if (depth > 1) return;
    await visit('$what-item', tappableCard,
        inside: () => exploreRecord('$what-item', depth: depth + 1));
  }

  Future<void> exploreRecord(String what, {int depth = 0}) async {
    final tabs = find.descendant(of: find.byType(TabBar), matching: find.byType(Tab));
    final tabCount = tabs.evaluate().length;
    for (var i = 1; i < tabCount; i++) {
      await tester.tap(tabs.at(i), warnIfMissed: false);
      await _settle(tester, 1800);
      await shot('$what-tab$i');
      if (depth == 0) await openFirst('$what-tab$i', depth: 1);
    }
    if (tabCount > 1) {
      await tester.tap(tabs.at(0), warnIfMissed: false);
      await _settle(tester, 1000);
    }
    for (final label in _navLabels) {
      final f = find.text(label);
      if (f.evaluate().isNotEmpty) {
        await visit('$what-${label.split(' ').first}', f);
      }
    }
  }

  static final tappableCard =
      find.byWidgetPredicate((w) => (w is AppCard && w.onTap != null) || w is NavCard);

  Future<void> dashboard() async {
    await shot('dashboard');
    final count = tappableCard.evaluate().length;
    for (var i = 0; i < count && i < 8; i++) {
      final cards = tappableCard;
      if (cards.evaluate().length <= i) break;
      await visit('dash-card$i', cards.at(i),
          inside: () async {
            await exploreRecord('dash-card$i');
            await openFirst('dash-card$i', depth: 1);
          });
    }
  }

  Future<void> tab(String label) async {
    await tester.tap(find.byTooltip(label));
    await _settle(tester, 1500);
    await _settle(tester, 2600);
    await shot(label);

    // Every filter tab, then back to the first.
    final chips = find.byType(FilterTab);
    final chipCount = chips.evaluate().length;
    for (var i = 1; i < chipCount; i++) {
      if (chips.evaluate().length <= i) break;
      await tester.ensureVisible(chips.at(i));
      await tester.tap(chips.at(i), warnIfMissed: false);
      await _settle(tester, 1200);
    }
    if (chipCount > 1 && chips.evaluate().isNotEmpty) {
      await tester.ensureVisible(chips.first);
      await tester.tap(chips.first, warnIfMissed: false);
      await _settle(tester, 1200);
    }
    if (chipCount > 1) await shot('$label-filters-cycled');

    // The "+" create form (opened, never submitted).
    await visit('$label-new-form', find.byType(FloatingActionButton));

    // First record, explored.
    if (label != 'Alerts' && label != 'Profile') {
      await visit('$label-record', tappableCard,
          inside: () => exploreRecord('$label-record'));
    }
  }

  Future<void> profile() async {
    await tester.tap(find.byTooltip('Profile'));
    await _settle(tester, 2000);
    await shot('profile');
    for (final t in ['Security', 'Appearance']) {
      await tester.tap(find.text(t));
      await _settle(tester, 1200);
      await shot('profile-$t');
    }
  }
}

Future<_Qa> _login(WidgetTester tester, IntegrationTestWidgetsFlutterBinding binding,
    String role, String email, String password) async {
  await tester.pumpWidget(const ProviderScope(retry: providerRetry, child: UpsApp()));
  await _pumpUntil(tester, find.text('Welcome back'), label: 'login');
  await binding.convertFlutterSurfaceToImage();
  await _settle(tester, 1200);
  final qa = _Qa(tester, binding, role);
  await qa.shot('login');
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), email);
  await tester.enterText(fields.at(1), password);
  await tester.pump(const Duration(milliseconds: 200));
  _log('login $email');
  await tester.tap(find.text('Sign in').last);
  await _pumpUntil(tester, find.byTooltip('Profile'), label: 'shell');
  await _settle(tester, 2500);
  return qa;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async => TokenStore().clear());
  const t = Timeout(Duration(minutes: 20));

  final roles = <({String role, String email, String pw, List<String> tabs})>[
    (role: 'tech', email: 'tech@example.com', pw: 'TechPass123', tabs: ['Jobs', 'Service', 'Alerts']),
    (role: 'svcmgr', email: 'svcmgr@example.com', pw: 'Demo1234!', tabs: ['Jobs', 'Service', 'Team', 'Alerts']),
    (role: 'sales', email: 'sales@example.com', pw: 'Demo1234!', tabs: ['Leads', 'Customers', 'Alerts']),
    (role: 'support', email: 'support@example.com', pw: 'Demo1234!', tabs: ['Service', 'Cases', 'Customers', 'Alerts']),
    (role: 'whexec', email: 'whexec@example.com', pw: 'Demo1234!', tabs: ['Procurement', 'Dispatch', 'Alerts']),
    (role: 'franexec', email: 'franexec@example.com', pw: 'Demo1234!', tabs: ['Inventory', 'Dispatch', 'Alerts']),
    (role: 'logistics', email: 'logistics@example.com', pw: 'Demo1234!', tabs: ['Orders', 'Alerts']),
    (role: 'admin', email: 'admin@example.com', pw: 'AdminPass123!', tabs: ['Alerts']),
  ];

  // Optional subset: --dart-define=QA_ROLES=whexec,franexec
  const only = String.fromEnvironment('QA_ROLES');
  final wanted = only.isEmpty ? null : only.split(',').toSet();

  for (final r in roles.where((r) => wanted == null || wanted.contains(r.role))) {
    testWidgets('QA ${r.role}: dashboard, every tab, forms, records', (tester) async {
      final qa = await _login(tester, binding, r.role, r.email, r.pw);
      await qa.dashboard();
      for (final tab in r.tabs) {
        await qa.tab(tab);
      }
      await qa.profile();
    }, timeout: t);
  }
}
