import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ups4me_mobile/app/app.dart';
import 'package:ups4me_mobile/common/ui.dart';
import 'package:ups4me_mobile/core/network/retry_policy.dart';
import 'package:ups4me_mobile/core/storage/token_store.dart';

import 'support/fake_image_picker.dart';

/// End-to-end ACTION tests: every role drives its real flows through the UI
/// and submits them against a LOCAL backend (it creates and changes data —
/// never point it at production). The roles run in pipeline order so each
/// one works on what the previous one produced:
///
///   warehouse obtains a PO + ships a dispatch → franchise receives it →
///   sales creates a lead, walks the funnel, quotes, converts, defines serials,
///   records a payment, assigns logistics, adds a customer → support raises a
///   service request + a support case, escalates the new order → logistics
///   delivers it → service manager assigns the new request → technician runs
///   an installation and the service visit end to end → profile actions.
///
/// Photos come from [FakeImagePicker] (real PNG bytes, uploaded for real);
/// signatures are drawn on the real signature pad.
///
///   flutter drive --driver=test_driver/integration_test.dart \
///     --target=integration_test/qa_actions_test.dart -d emulator-5554 \
///     --dart-define=API_BASE_URL=http://10.0.2.2:8100/api/v1

void _log(String m) => debugPrint('ACT> $m');

/// Unique per run so reruns never collide with earlier data.
/// Pass `--dart-define=QA_RUN=<id>` to resume on an earlier run's data.
const _runDefine = String.fromEnvironment('QA_RUN');

/// Which dispatch / PO card to open (`--dart-define=QA_DSP=DEMO-DSP-00002`), when
/// older ones are still listed.
const _dsp = String.fromEnvironment('QA_DSP', defaultValue: 'DEMO-DSP-');
const _po = String.fromEnvironment('QA_PO', defaultValue: 'HO-PO-');
final _run = _runDefine.isNotEmpty
    ? _runDefine
    : (DateTime.now().millisecondsSinceEpoch ~/ 1000 % 100000).toString();
final _buyer = 'QA Buyer $_run';
final _phone = '98${_run.padLeft(8, '0')}';
final _caseSubject = 'QA case $_run';
const _techName = 'Ravi Technician';

final _tappable =
    find.byWidgetPredicate((w) => (w is AppCard && w.onTap != null) || w is NavCard);

class _Act {
  _Act(this.tester, this.binding, this.role);
  final WidgetTester tester;
  final IntegrationTestWidgetsFlutterBinding binding;
  final String role;
  int _n = 0;
  final List<String> passed = [];

  Future<void> pump([int ms = 1500]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> until(Finder f, {int seconds = 40, String? what}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 250));
      if (f.evaluate().isNotEmpty) return;
    }
    await shot('FAIL');
    throw TestFailure('[$role] timed out waiting for ${what ?? f}'
        '${_snacks().isEmpty ? '' : ' — on screen: ${_snacks()}'}');
  }

  Future<void> shot(String what) async {
    final name = 'act-$role-${(_n++).toString().padLeft(2, '0')}-$what'
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    await binding.takeScreenshot(name);
  }

  /// The app's own notification popups (they carry a "View" action) — not a
  /// step's result, and they can sit over the bottom action button.
  final _notifSnack = find.ancestor(of: find.text('View'), matching: find.byType(SnackBar));

  /// Dismiss any new-notification popups before interacting.
  Future<void> clearNotifications() async {
    for (var i = 0; i < 5 && _notifSnack.evaluate().isNotEmpty; i++) {
      ScaffoldMessenger.of(tester.element(_notifSnack.first)).removeCurrentSnackBar();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  List<String> _snacks() => find
      .descendant(
          of: find.byWidgetPredicate((w) =>
              w is SnackBar && !(w.action is SnackBarAction && (w.action as SnackBarAction).label == 'View')),
          matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data ?? '')
      .toList();

  /// Wait for the SnackBar confirming a step; fail with the actual message
  /// (e.g. a backend validation error) if a different one shows instead.
  Future<void> expectToast(String contains, {int seconds = 40}) async {
    final ok = find.descendant(of: find.byType(SnackBar), matching: find.textContaining(contains));
    final end = DateTime.now().add(Duration(seconds: seconds));
    final seen = <String>{};
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
      await clearNotifications();
      final now = _snacks().where((s) => s.isNotEmpty);
      // A different toast (e.g. a backend error) means this step failed —
      // report it right away instead of timing out after it has vanished.
      final other = now.where((s) => !s.contains(contains) && !seen.contains(s));
      if (other.isNotEmpty && ok.evaluate().isEmpty) {
        seen.addAll(other);
        await pump(600);
        if (ok.evaluate().isEmpty) {
          await shot('FAIL');
          throw TestFailure('[$role] expected toast "$contains" but got "${other.join(' | ')}"');
        }
      }
      seen.addAll(now);
      if (ok.evaluate().isNotEmpty) {
        _log('[$role] ✓ $contains');
        passed.add(contains);
        // Dismiss it so it can't sit over (and swallow) the next tap.
        final ctx = tester.element(ok.first);
        ScaffoldMessenger.of(ctx).removeCurrentSnackBar();
        await pump(800);
        return;
      }
    }
    await shot('FAIL');
    throw TestFailure('[$role] expected toast "$contains"; toasts seen: $seen');
  }

  /// Scroll the current screen until [f] is built, then bring it into view.
  Future<void> reveal(Finder f, {int tries = 14, bool up = false}) async {
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    for (var i = 0; i < tries && f.evaluate().isEmpty; i++) {
      await tester.dragFrom(Offset(size.width / 2, size.height * (up ? 0.3 : 0.65)),
          Offset(0, up ? 320 : -320));
      await pump(500);
    }
    if (f.evaluate().isEmpty) throw TestFailure('[$role] not found on screen: $f');
    await tester.ensureVisible(f.first);
    await pump(400);
  }

  Future<void> tap(Finder f, {int settle = 1800}) async {
    await clearNotifications();
    await reveal(f);
    await tester.tap(f.first, warnIfMissed: false);
    await pump(settle);
  }

  Future<void> tapText(String text, {int settle = 1800}) => tap(find.text(text), settle: settle);

  Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label), matching: find.byType(EditableText));

  Future<void> type(Finder f, String text) async {
    await reveal(f);
    await tester.enterText(f.first, text);
    await pump(300);
  }

  Future<void> hideKeyboard() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await pump(600);
  }

  /// Open a dropdown (by its visible hint/value) and choose [option].
  Future<void> choose(Finder dropdown, String option) async {
    await tap(dropdown, settle: 1200);
    await tester.tap(find.text(option).last, warnIfMissed: false);
    await pump(1200);
  }

  /// Pop pushed screens until the shell's bottom nav ([label]) is back.
  Future<void> tab(String label) async {
    for (var i = 0; i < 6 && find.byTooltip(label).evaluate().isEmpty; i++) {
      await back();
    }
    await tester.tap(find.byTooltip(label));
    await pump(3500);
  }

  /// A button of kind [T] (incl. its `.icon` subclasses) labelled [text].
  Finder btn<T>(String text) =>
      find.ancestor(of: find.text(text), matching: find.byWidgetPredicate((w) => w is T));

  Future<void> back() async {
    final b = find.byType(BackButton);
    if (b.evaluate().isNotEmpty) {
      await tester.tap(b.last, warnIfMissed: false);
    } else {
      await tester.binding.handlePopRoute();
    }
    await pump(2000);
  }

  /// Open the first tappable card that shows [text].
  Future<void> openCard(String text) async {
    final card = find.ancestor(of: find.textContaining(text), matching: _tappable);
    await reveal(card);
    await tester.tap(card.first, warnIfMissed: false);
    await pump(3000);
  }

  /// The evidence counter shown beside [rowLabel] reads [n].
  Finder count(String rowLabel, int n) => find.descendant(
      of: find.ancestor(of: find.text(rowLabel), matching: find.byType(Row)).first,
      matching: find.text('$n'));

  /// Confirm an upload: by its toast, or (screens without one) by [then].
  Future<void> _confirm(String? toast, Finder? then, String what) async {
    if (then != null) {
      await until(then, what: what);
      _log('[$role] ✓ $what');
      passed.add(what);
      await pump(600);
    } else {
      await expectToast(toast!);
    }
  }

  /// Photo via the real "Add" → source sheet → (fake) gallery → upload path.
  Future<void> addPhoto(Finder addButton, {String? toast = 'Photo added', Finder? then}) async {
    await tap(addButton, settle: 1200);
    await tester.tap(find.text('Choose from gallery'));
    await _confirm(toast, then, 'photo uploaded');
  }

  /// Draw a signature on the real pad and save it.
  Future<void> sign(Finder captureButton, {String? toast, Finder? then}) async {
    await tap(captureButton, settle: 2000);
    await until(find.text('Save signature'), what: 'signature pad');
    // The pad is the only full-size (Size.infinite) CustomPaint on screen.
    final pad = find.byWidgetPredicate((w) => w is CustomPaint && w.size == Size.infinite);
    final c = tester.getCenter(pad);
    final g = await tester.startGesture(c - const Offset(120, 20));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(Offset(20, i.isEven ? 25 : -25));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await pump(500);
    await tester.tap(find.text('Save signature'));
    await _confirm(toast, then, 'signature uploaded');
  }

  /// Tick every unchecked checkbox on the screen.
  Future<void> checkAll() async {
    for (var round = 0; round < 6; round++) {
      final open = find.byWidgetPredicate((w) => w is Checkbox && w.value == false);
      if (open.evaluate().isEmpty) {
        final size = tester.view.physicalSize / tester.view.devicePixelRatio;
        await tester.dragFrom(Offset(size.width / 2, size.height * 0.65), const Offset(0, -320));
        await pump(500);
        if (find.byWidgetPredicate((w) => w is Checkbox && w.value == false).evaluate().isEmpty) {
          return;
        }
        continue;
      }
      await tester.ensureVisible(open.first);
      await tester.tap(open.first, warnIfMissed: false);
      await pump(300);
    }
  }
}

Future<_Act> _login(WidgetTester tester, IntegrationTestWidgetsFlutterBinding binding,
    String role, String email, String password) async {
  await tester.pumpWidget(const ProviderScope(retry: providerRetry, child: UpsApp()));
  final a = _Act(tester, binding, role);
  await a.until(find.text('Welcome back'), what: 'login');
  await binding.convertFlutterSurfaceToImage();
  await a.pump(1200);
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), email);
  await tester.enterText(fields.at(1), password);
  await tester.tap(find.text('Sign in').last);
  await a.until(find.byTooltip('Profile'), what: 'shell');
  await a.pump(2500);
  _log('[$role] logged in');
  return a;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => FakeImagePicker.install());
  setUp(() async => TokenStore().clear());
  const t = Timeout(Duration(minutes: 20));
  const only = String.fromEnvironment('QA_ROLES');
  bool want(String r) => only.isEmpty || only.split(',').contains(r);

  if (want('whexec')) {
    testWidgets('warehouse: obtain PO with serials + evidence, ship dispatch', (tester) async {
      final a = await _login(tester, binding, 'whexec', 'whexec@example.com', 'Demo1234!');

      // Obtain the ordered PO assigned to this executive.
      await a.tab('Procurement');
      await a.openCard(_po);
      await a.tapText('Obtain stock', settle: 2500);
      await a.shot('obtain-empty');
      // Per-line receiving: pick the first line (its full remaining qty is
      // prefilled), register serials for those units, then confirm.
      await a.tap(find.textContaining('Received 0 of').first, settle: 1500);
      await a.tapText('Register serials', settle: 2500);
      await a.type(a.field('UPS4ME serial'), 'U4M-ACT-$_run-1');
      await a.type(a.field('Vendor serial (optional)'), 'VND-$_run-1');
      await a.hideKeyboard();
      final skip = find.text('Skip the rest — leave untagged');
      await a.tap(skip.evaluate().isNotEmpty ? skip : find.text('Done'), settle: 2000);
      await a.until(find.textContaining('serials registered'));
      await a.addPhoto(find.text('Add').at(0), then: a.count('Label photos (min 1, max 5)', 1));
      await a.addPhoto(find.text('Add').at(1), then: a.count('Product photos (min 2, max 10)', 1));
      await a.addPhoto(find.text('Add').at(1), then: a.count('Product photos (min 2, max 10)', 2));
      await a.sign(find.text('Capture'), then: find.text('Redo'));
      await a.type(a.field('Delivered by (optional)'), 'QA courier');
      await a.hideKeyboard();
      await a.shot('obtain-filled');
      await a.tapText('Confirm received', settle: 200);
      await a.expectToast('Stock obtained');
      await a.pump(2500);
      await a.shot('po-received');
      await a.back();

      // Ship the approved dispatch.
      await a.tab('Dispatch');
      await a.openCard(_dsp);
      await a.tapText('Mark dispatched', settle: 2500);
      await a.type(a.field('Courier'), 'QA Express');
      await a.type(a.field('Transport number'), 'TRK-$_run');
      await a.hideKeyboard();
      await a.addPhoto(find.text('Add'), then: a.count('Cargo photos (min 2)', 1));
      await a.addPhoto(find.text('Add'), then: a.count('Cargo photos (min 2)', 2));
      await a.shot('ship-filled');
      await a.tapText('Confirm dispatched', settle: 200);
      await a.expectToast('Marked dispatched');
      await a.until(find.text('Dispatched'));
      await a.shot('dispatch-dispatched');
      _log('[whexec] PASSED ${a.passed.length} steps');
    }, timeout: t);
  }

  if (want('franexec')) {
    testWidgets('franchise: receive the shipment', (tester) async {
      final a = await _login(tester, binding, 'franexec', 'franexec@example.com', 'Demo1234!');
      await a.tab('Dispatch');
      await a.openCard(_dsp);
      await a.tapText('Receive shipment', settle: 2500);
      // Client-side validation first: nothing entered.
      await a.tapText('Confirm received', settle: 200);
      await a.expectToast('Record who received the shipment');
      await a.type(a.field('Received by'), 'QA Receiver');
      await a.type(a.field('Notes (optional)'), 'All boxes intact');
      await a.hideKeyboard();
      const pod = 'Proof-of-delivery photos (min 2)';
      await a.addPhoto(find.text('Add'), then: a.count(pod, 1));
      await a.addPhoto(find.text('Add'), then: a.count(pod, 2));
      await a.sign(find.text('Capture'), then: find.text('Redo'));
      await a.shot('receive-filled');
      await a.tapText('Confirm received', settle: 200);
      await a.expectToast('Received — stock added');
      await a.until(find.text('Received'));
      await a.shot('dispatch-received');

      // Inventory now shows the received units.
      await a.back();
      await a.tab('Inventory');
      await a.shot('inventory');
      final untagged = find.textContaining('Untagged stock');
      if (untagged.evaluate().isNotEmpty) {
        await a.tap(untagged);
        await a.shot('untagged');
        await a.back();
      }
      _log('[franexec] PASSED ${a.passed.length} steps');
    }, timeout: t);
  }

  if (want('sales')) {
    testWidgets('sales: lead → funnel → quote → convert → serials → payment → logistics',
        (tester) async {
      final a = await _login(tester, binding, 'sales', 'sales@example.com', 'Demo1234!');

      // New lead (validation first).
      await a.tab('Leads');
      await a.tap(find.byTooltip('New lead'), settle: 2500);
      await a.tapText('Create lead', settle: 800);
      await a.until(find.text('Required'), what: 'required-field error');
      await a.type(a.field('Customer name'), _buyer);
      await a.type(a.field('Phone'), _phone);
      await a.type(a.field('City'), 'Chennai');
      await a.type(a.field('Address'), '12 Anna Salai');
      await a.type(a.field('Pincode'), '600002');
      await a.hideKeyboard();
      await a.choose(find.text('How did they reach us?'), 'Walk-in');
      await a.shot('lead-form');
      await a.tapText('Create lead', settle: 200);
      await a.expectToast('Lead created');

      // Funnel: New → Contacted → Qualified, with a follow-up.
      await a.openCard(_buyer);
      await a.shot('lead-new');
      await a.tapText('Move to Contacted', settle: 200);
      await a.expectToast('Lead updated');
      await a.tapText('Move to Qualified', settle: 200);
      await a.expectToast('Lead updated');
      await a.reveal(find.text('Follow-ups'));
      await a.tap(find.text('Add'), settle: 1500);
      await a.tapText('OK', settle: 200);
      await a.expectToast('Follow-up scheduled');
      await a.tap(find.byTooltip('Mark complete'), settle: 200);
      await a.expectToast('Follow-up completed');

      // Quotation with a product that has franchise stock (no discount → approved).
      await a.tap(find.text('New'), settle: 2500);
      await a.tapText('Create quotation', settle: 200);
      await a.expectToast('Add at least one product');
      await a.tap(a.btn<OutlinedButton>('Add product'), settle: 2500);
      final inStock = find.ancestor(
          of: find.byWidgetPredicate(
              (w) => w is Text && RegExp(r'^[1-9]\d* in stock').hasMatch(w.data ?? '')),
          matching: _tappable);
      await a.until(inStock, what: 'a product with stock');
      await tester.tap(inStock.first);
      await a.pump(2000);
      await a.shot('quote-form');
      await a.tapText('Create quotation', settle: 200);
      await a.expectToast('Quotation created');
      await a.pump(1500);

      // Open the quote and convert it.
      final quoteCard = find.ancestor(of: find.text('Approved'), matching: _tappable);
      await a.reveal(quoteCard);
      await tester.tap(quoteCard.first);
      await a.pump(3000);
      await a.shot('quote-detail');
      await a.tapText('Convert to order', settle: 2500);
      // Billing is prefilled (read-only) from the lead's address; only type one
      // when the convert screen opened in edit mode (no address on the lead).
      if (find.byType(EditableText).evaluate().isNotEmpty) {
        await a.tapText('Confirm & convert', settle: 200);
        await a.expectToast('Enter the billing address');
        await a.type(find.byType(EditableText).first, '12 Anna Salai, Chennai 600002');
        await a.hideKeyboard();
      }
      await a.tapText('Confirm & convert', settle: 200);
      await a.expectToast('define serials next', seconds: 60);
      await a.pump(3000);
      await a.shot('order-new');

      // Serials → invoice.
      await a.tapText('Define serial numbers', settle: 3000);
      final serials = find.byWidgetPredicate((w) =>
          w is TextField &&
          (w.decoration?.labelText ?? '').startsWith('UPS4ME serial') &&
          (w.controller?.text ?? '').isEmpty &&
          w.enabled != false);
      var k = 0;
      while (serials.evaluate().isNotEmpty && k < 10) {
        await a.type(serials, 'U4M-ORD-$_run-${k++}');
      }
      await a.hideKeyboard();
      await a.shot('serials');
      await a.tapText('Save serials', settle: 200);
      await a.expectToast('invoice generated', seconds: 60);
      await a.pump(3000);

      // Record a partial payment.
      await a.tapText('Record payment', settle: 2000);
      await a.tapText('Record', settle: 200);
      await a.expectToast('Enter an amount');
      await a.type(a.field('Amount'), '500');
      await a.hideKeyboard();
      await a.tapText('Record', settle: 200);
      await a.expectToast('Payment recorded');
      _log('[sales] PASSED ${a.passed.length} steps');
    }, timeout: t);
  }

  // Second half of sales, runnable on its own against an earlier run's order
  // (--dart-define=QA_ROLES=sales2 --dart-define=QA_RUN=<id>).
  if (want('sales') || want('sales2')) {
    testWidgets('sales: assign logistics on the order, new customer', (tester) async {
      final a = await _login(tester, binding, 'sales', 'sales@example.com', 'Demo1234!');

      // Reach the order through the customer (sales has no Orders tab).
      await a.tab('Customers');
      await a.type(find.byType(EditableText).first, _buyer);
      await a.hideKeyboard();
      await a.pump(2000);
      await a.openCard(_buyer);
      await a.tapText('Orders', settle: 2000);
      await a.openCard('ORD-');

      // Hand the delivery to logistics.
      await a.tapText('Assign logistics executive', settle: 2000);
      await a.until(find.text('Auto-assign the least-loaded executive'));
      await a.tapText('Auto-assign the least-loaded executive', settle: 200);
      await a.expectToast('ssigned');
      await a.shot('order-ready');

      // New customer (validation first).
      await a.tab('Customers');
      await a.tap(find.byTooltip('New customer'), settle: 2500);
      await a.tapText('Create customer', settle: 200);
      await a.expectToast('Name is required');
      final tf = find.byType(TextField);
      await a.type(tf.at(0), 'QA Walk-in $_run');
      await a.type(tf.at(1), '97${_run.padLeft(8, '0')}');
      await a.hideKeyboard();
      await a.tapText('Create customer', settle: 200);
      await a.expectToast('Customer created');
      _log('[sales] PASSED ${a.passed.length} steps');
    }, timeout: t);
  }

  if (want('support')) {
    testWidgets('support: service request, support case lifecycle, escalate order',
        (tester) async {
      final a = await _login(tester, binding, 'support', 'support@example.com', 'Demo1234!');

      // Service request for the new customer.
      await a.tab('Service');
      await a.tap(find.byTooltip('New request'), settle: 2500);
      await a.choose(find.text('Choose a customer'), _buyer);
      await a.pump(1500);
      await a.type(a.field('Complaint / issue *'), 'UPS beeps on battery — QA $_run');
      await a.hideKeyboard();
      await a.shot('service-form');
      await a.tapText('Create request', settle: 200);
      await a.expectToast('Service request created');

      // Support case: create → in progress → resolve.
      await a.tab('Cases');
      await a.tap(find.byTooltip('New case'), settle: 2500);
      final franchise = find.text('Select a franchise');
      if (franchise.evaluate().isNotEmpty) {
        await a.tap(franchise, settle: 1200);
        await tester.tap(find.byType(DropdownMenuItem<String>).last, warnIfMissed: false);
        await a.pump(1200);
      }
      await a.type(a.field('Subject'), _caseSubject);
      await a.type(a.field('Details'), 'Customer reports intermittent output');
      await a.type(a.field('Customer name'), _buyer);
      await a.hideKeyboard();
      await a.tapText('Create case', settle: 200);
      await a.expectToast('Case created');
      await a.openCard(_caseSubject);
      await a.tapText('Mark in progress', settle: 200);
      await a.expectToast('in progress');
      await a.tap(a.btn<OutlinedButton>('Resolve case'), settle: 1500);
      await tester.enterText(find.byType(TextField).last, 'Replaced fuse, tested OK');
      await a.hideKeyboard();
      await a.tap(a.btn<FilledButton>('Resolve'), settle: 200);
      await a.expectToast('Case resolved');
      await a.shot('case-resolved');
      await a.back();

      // Escalate the new (invoiced, undelivered) order.
      await a.tab('Customers');
      await a.type(find.byType(EditableText).first, _buyer);
      await a.hideKeyboard();
      await a.pump(2000);
      await a.openCard(_buyer);
      await a.tapText('Orders', settle: 2000);
      await a.openCard('ORD-');
      await a.tap(a.btn<OutlinedButton>('Escalate'), settle: 1500);
      await tester.enterText(find.byType(TextField).last, 'Customer wants delivery today');
      await a.hideKeyboard();
      await a.tap(a.btn<FilledButton>('Escalate'), settle: 200);
      await a.expectToast('Order escalated');
      await a.shot('order-escalated');
      _log('[support] PASSED ${a.passed.length} steps');
    }, timeout: t);
  }

  if (want('logistics')) {
    testWidgets('logistics: delivery details, dispatch with evidence, deliver', (tester) async {
      final a = await _login(tester, binding, 'logistics', 'logistics@example.com', 'Demo1234!');
      await a.tab('Orders');
      await a.openCard(_buyer);
      await a.tap(find.textContaining('delivery details'), settle: 1500);
      await a.choose(find.text('Self pickup').last, 'Third-party courier');
      await a.type(a.field('Courier name'), 'BlueDart');
      await a.type(a.field('Transport number'), 'BD-$_run');
      await a.hideKeyboard();
      await a.tap(a.btn<FilledButton>('Save'), settle: 200);
      await a.expectToast('Delivery details saved');
      await a.addPhoto(find.text('Add').first, toast: 'Added');
      await a.addPhoto(find.text('Add').first, toast: 'Added');
      await a.sign(find.text('Capture'), toast: 'Added');
      await a.tapText('Mark dispatched', settle: 200);
      await a.expectToast('Marked dispatched');
      await a.addPhoto(find.text('Add').first, toast: 'Added');
      await a.addPhoto(find.text('Add').first, toast: 'Added');
      // Customer/receiver signs before the delivery can be confirmed.
      await a.sign(find.text('Capture'), toast: 'Added');
      await a.tapText('Mark delivered', settle: 1500);
      await a.tapText('Confirm delivered', settle: 200);
      await a.expectToast('Enter who received it');
      await a.type(a.field('Received by'), 'Customer — QA $_run');
      await a.hideKeyboard();
      await a.tapText('Confirm delivered', settle: 200);
      await a.expectToast('Marked delivered');
      await a.shot('delivered');
      _log('[logistics] PASSED ${a.passed.length} steps');
    }, timeout: t);
  }

  if (want('svcmgr')) {
    testWidgets('service manager: assign the new request to a technician', (tester) async {
      final a = await _login(tester, binding, 'svcmgr', 'svcmgr@example.com', 'Demo1234!');
      await a.tab('Service');
      await a.openCard(_buyer);
      await a.tapText('Assign technician', settle: 2500);
      await a.tapText('Assign', settle: 800); // validation: nobody chosen
      await a.until(find.text('Assign a technician'));
      await a.choose(find.text('Choose a technician'), _techName);
      await a.tapText('Assign', settle: 200);
      await a.expectToast('Technician assigned');
      await a.shot('service-assigned');
      _log('[svcmgr] PASSED ${a.passed.length} steps');
    }, timeout: t);
  }

  if (want('tech')) {
    testWidgets('technician: installation job end to end + service visit', (tester) async {
      final a = await _login(tester, binding, 'tech', 'tech@example.com', 'TechPass123');

      // Installation: checklist → begin → report → warranty → complete.
      await a.tab('Jobs');
      await a.tap(find.textContaining('Assigned'), settle: 1500);
      await a.openCard(_buyer);
      await a.shot('job-assigned');
      await a.tapText('Open site checklist', settle: 2500);
      await a.checkAll();
      await a.tapText('Save — site verified', settle: 200);
      await a.expectToast('Site verified');
      await a.tapText('Begin installation', settle: 200);
      await a.expectToast('Installation started');
      await a.tapText('Fill commissioning report', settle: 3000);
      // Fill any reading fields the product type asks for.
      final readings = find.descendant(
          of: find.byWidgetPredicate((w) => w is LabeledField && w.label != 'Remarks (optional)'),
          matching: find.byType(EditableText));
      for (var i = 0; i < readings.evaluate().length; i++) {
        await tester.enterText(readings.at(i), '230');
      }
      await a.hideKeyboard();
      for (var i = 0; i < 4; i++) {
        await a.addPhoto(find.text('Add'));
      }
      await a.sign(find.text('Capture'), toast: 'Signature saved');
      await a.shot('report-filled');
      await a.tapText('Submit report', settle: 200);
      await a.expectToast('Report submitted');
      await a.pump(2000);
      await a.tapText('Register warranty', settle: 200);
      await a.expectToast('Warranties registered');
      await a.tapText('Complete installation', settle: 200);
      await a.expectToast('Installation completed');
      await a.shot('job-completed');
      await a.back();

      // Service visit on the request the manager just assigned.
      await a.tab('Service');
      await a.openCard(_buyer);
      await a.tapText('Service checklist', settle: 2500);
      await a.checkAll();
      await a.tapText('Save — start work', settle: 200);
      await a.expectToast('Checklist');
      await a.tapText('Commissioning report', settle: 3000);
      await a.type(a.field('Issue summary *'), 'Battery bank weak');
      await a.type(a.field('Fix summary *'), 'Re-torqued terminals, recalibrated');
      await a.hideKeyboard();
      await a.addPhoto(find.text('Add'));
      await a.addPhoto(find.text('Add'));
      await a.tapText('Submit report', settle: 200);
      await a.expectToast('Report submitted');
      await a.pump(2000);
      await a.tapText('Finalize & invoice', settle: 3000);
      await a.shot('finalize');
      await a.tapText('Accept & generate invoice', settle: 200);
      await a.expectToast('Invoice generated');
      await a.pump(2000);
      final close = find.text('Close ticket');
      if (close.evaluate().isEmpty) await a.back();
      await a.tapText('Close ticket', settle: 200);
      await a.expectToast('Ticket closed');
      await a.shot('service-closed');
      await a.back();

      // Profile: save, wrong-password guard, theme switch.
      await a.tab('Profile');
      await a.tapText('Save changes', settle: 200);
      await a.expectToast('Profile saved');
      await a.tapText('Security', settle: 1200);
      final pw = find.byType(TextField);
      await a.type(pw.at(0), 'definitely-wrong');
      await a.type(pw.at(1), 'NewPass12345');
      await a.type(pw.at(2), 'NewPass12345');
      await a.hideKeyboard();
      await a.tapText('Update password', settle: 200);
      await a.expectToast('Current password is incorrect');
      await a.tapText('Appearance', settle: 1200);
      await a.tapText('Light', settle: 2500);
      expect(Theme.of(tester.element(find.text('Accent color'))).brightness, Brightness.light);
      await a.shot('profile-light');
      await a.tapText('Dark', settle: 2500);
      expect(Theme.of(tester.element(find.text('Accent color'))).brightness, Brightness.dark);
      await a.tapText('System', settle: 2000);
      _log('[tech] PASSED ${a.passed.length} steps');
    }, timeout: t);
  }
}
