import 'package:flutter_test/flutter_test.dart';
import 'package:ups4me_mobile/app/nav.dart';
import 'package:ups4me_mobile/data/models/role.dart';

void main() {
  List<String> locs(Role r) => destinationsFor(r).map((d) => d.location).toList();

  test('technician sees Jobs + Service, not Leads', () {
    final l = locs(Role.technician);
    expect(l, contains('/jobs'));
    expect(l, contains('/service'));
    expect(l, isNot(contains('/leads')));
  });

  test('sales executive sees Leads + Customers, not Jobs', () {
    final l = locs(Role.salesExecutive);
    expect(l, contains('/leads'));
    expect(l, contains('/customers'));
    expect(l, isNot(contains('/jobs')));
  });

  test('service manager sees Jobs + Service + their technician bench', () {
    final l = locs(Role.serviceManager);
    expect(l, contains('/jobs'));
    expect(l, contains('/service'));
    expect(l, contains('/technicians'));
    // The bench is theirs alone — no other role gets the Team tab on mobile.
    for (final r in Role.values.where((r) => r != Role.serviceManager)) {
      expect(locs(r), isNot(contains('/technicians')), reason: '${r.wire} must not see /technicians');
    }
  });

  test('warehouse executive sees Procurement + Dispatch', () {
    final l = locs(Role.warehouseExecutive);
    expect(l, contains('/procurement'));
    expect(l, contains('/dispatch'));
  });

  test('franchise executive sees Inventory + Dispatch', () {
    final l = locs(Role.franchiseExecutive);
    expect(l, contains('/inventory'));
    expect(l, contains('/dispatch'));
  });

  test('shop executive sees the same tabs as a franchise executive', () {
    expect(locs(Role.shopExecutive), locs(Role.franchiseExecutive));
  });

  test('logistics executive sees Orders', () {
    expect(locs(Role.logisticsExecutive), contains('/orders'));
  });

  test('customer support sees Service + Cases + Customers', () {
    final l = locs(Role.customerSupport);
    expect(l, contains('/service'));
    expect(l, contains('/support-cases'));
    expect(l, contains('/customers'));
  });

  test('web-only roles get the minimal shell only', () {
    for (final r in [
      Role.admin,
      Role.hoExecutive,
      Role.finance,
      Role.warehouseManager,
      Role.franchiseManager,
    ]) {
      expect(locs(r), ['/', '/notifications', '/profile']);
    }
  });

  test('every role has Dashboard, Alerts and Profile', () {
    for (final r in Role.values) {
      final l = locs(r);
      expect(l, containsAll(['/', '/notifications', '/profile']));
      expect(l.length, lessThanOrEqualTo(6)); // nav cap (phone bar / tablet drawer)
    }
  });
}
