import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ups4me_mobile/app/nav.dart';
import 'package:ups4me_mobile/app/router.dart';
import 'package:ups4me_mobile/data/models/role.dart';

/// Guards the "navigation trap" class of bug.
///
/// A full-screen page that lives OUTSIDE the bottom-nav shell (e.g. /sale-registry)
/// has no back arrow when it is the first route in the stack. If such a location is
/// ever persisted and restored on launch, the app reopens already trapped and the
/// only escape is reinstalling. Only bottom-nav roots may be restored.
///
/// These tests read the real route table out of router.dart, so a route added later
/// is covered automatically — the guard cannot silently fail open again.
void main() {
  /// Every `path: '...'` literal declared in the router.
  List<String> declaredRoutePaths() {
    final src = File('lib/app/router.dart').readAsStringSync();
    return RegExp(r"""path:\s*'([^']+)'""")
        .allMatches(src)
        .map((m) => m.group(1)!)
        .where((p) => p.startsWith('/'))
        .toSet()
        .toList();
  }

  test('every bottom-nav root IS restorable, for every role', () {
    for (final role in Role.values) {
      for (final d in destinationsFor(role)) {
        expect(isRestorableLocation(d.location, role), isTrue,
            reason: '${role.wire}: ${d.location} is a tab and must be restorable');
      }
    }
  });

  test('no route outside the bottom nav is restorable, for any role', () {
    final paths = declaredRoutePaths();
    expect(paths, isNotEmpty, reason: 'route table should not be empty');
    for (final role in Role.values) {
      final tabs = {for (final d in destinationsFor(role)) d.location};
      for (final p in paths) {
        if (tabs.contains(p)) continue;
        expect(isRestorableLocation(p, role), isFalse,
            reason: '${role.wire}: $p is not a tab — restoring it would trap the user');
      }
    }
  });

  test('the reported trap: /sale-registry is never restorable', () {
    for (final role in Role.values) {
      expect(isRestorableLocation('/sale-registry', role), isFalse);
    }
  });

  test('other full-screen pages of the same shape are never restorable', () {
    const pages = [
      '/vendors',
      '/products-ledger',
      '/inventory/units',
      '/inventory/untagged',
      '/inventory/demand',
      '/inventory/faulty',
      '/amc',
      '/amc/new',
      '/warranty-approvals',
      '/services/inbox',
    ];
    for (final role in Role.values) {
      for (final p in pages) {
        expect(isRestorableLocation(p, role), isFalse, reason: '${role.wire}: $p');
      }
    }
  });

  test('detail pages are never restorable', () {
    const id = 'cd14d4ae-0de0-45bf-8a76-235703749c0a';
    for (final role in Role.values) {
      for (final p in ['/orders/$id', '/jobs/$id', '/customers/$id', '/services/$id']) {
        expect(isRestorableLocation(p, role), isFalse, reason: '${role.wire}: $p');
      }
    }
  });

  test('a query string cannot smuggle a trapped page past the check', () {
    for (final role in Role.values) {
      expect(isRestorableLocation('/sale-registry?tab=1', role), isFalse);
      // ...and it does not break a legitimate tab either.
      expect(isRestorableLocation('/?x=1', role), isTrue);
    }
  });

  test('the router does not let Android restore a bare location', () {
    // GoRouter restoration re-matches a single URI, which rebuilds a one-page stack
    // for a flat top-level route — a trap the whitelist cannot undo. It must stay off.
    final src = File('lib/app/router.dart').readAsStringSync();
    final inGoRouter = src.substring(src.indexOf('GoRouter('));
    expect(inGoRouter.contains("restorationScopeId: 'router'"), isFalse,
        reason: 'GoRouter must not restore locations; LastRouteStore handles it safely');
  });
}
