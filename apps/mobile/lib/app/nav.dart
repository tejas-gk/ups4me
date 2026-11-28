import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/models/role.dart';

/// A bottom-navigation destination. `title` is the AppBar title for the tab
/// (sourced here so the bar, the router branches, and the title stay aligned).
class BottomDestination {
  const BottomDestination({
    required this.label,
    required this.title,
    required this.location,
    required this.icon,
  });

  final String label;
  final String title;
  final String location;
  final IconData icon;
}

const _dashboard = BottomDestination(
    label: 'Dashboard', title: 'Dashboard', location: '/', icon: LucideIcons.layoutDashboard);
const _jobs = BottomDestination(
    label: 'Jobs', title: 'Jobs', location: '/jobs', icon: LucideIcons.hardHat);
const _service = BottomDestination(
    label: 'Service', title: 'Service', location: '/service', icon: LucideIcons.wrench);
const _supportCases = BottomDestination(
    label: 'Cases', title: 'Support cases', location: '/support-cases', icon: LucideIcons.lifeBuoy);
const _leads = BottomDestination(
    label: 'Leads', title: 'Leads', location: '/leads', icon: LucideIcons.target);
const _customers = BottomDestination(
    label: 'Customers', title: 'Customers', location: '/customers', icon: LucideIcons.users);
const _inventory = BottomDestination(
    label: 'Inventory', title: 'Inventory', location: '/inventory', icon: LucideIcons.boxes);
const _procurement = BottomDestination(
    label: 'Procurement', title: 'Procurement', location: '/procurement', icon: LucideIcons.shoppingCart);
const _technicians = BottomDestination(
    label: 'Team', title: 'Technicians', location: '/technicians', icon: LucideIcons.usersRound);
const _dispatch = BottomDestination(
    label: 'Dispatch', title: 'Dispatch', location: '/dispatch', icon: LucideIcons.truck);
const _orders = BottomDestination(
    label: 'Orders', title: 'Orders', location: '/orders', icon: LucideIcons.packageCheck);
const _alerts = BottomDestination(
    label: 'Alerts', title: 'Notifications', location: '/notifications', icon: LucideIcons.bell);
const _profile = BottomDestination(
    label: 'Profile', title: 'Profile & Settings', location: '/profile', icon: LucideIcons.user);

/// The bottom-nav destinations for a role (order = shell branch order). One
/// source of truth consumed by both `router.dart` and `app_shell.dart`.
///
/// Only the MOBILE ROSTER gets functional tabs; every other (web-only) role
/// falls through to the minimal shell whose dashboard points at the web app.
List<BottomDestination> destinationsFor(Role role) {
  if (role.isTechnician) {
    // Technician runs both installs (Jobs) and service visits (Service).
    return const [_dashboard, _jobs, _service, _alerts, _profile];
  }
  if (role.isServiceManager) {
    // Service manager — head of technicians: installation jobs + service, plus the
    // technician bench they administer (batch12b).
    return const [_dashboard, _jobs, _service, _technicians, _alerts, _profile];
  }
  if (role.isSupport) {
    // Customer support owns the service loop (SOW §22) + cases + the customer book.
    return const [_dashboard, _service, _supportCases, _customers, _alerts, _profile];
  }
  if (role == Role.salesExecutive) {
    // Sales executive runs the CRM funnel (leads → customers).
    return const [_dashboard, _leads, _customers, _alerts, _profile];
  }
  if (role.isWarehouseExecutive) {
    // Warehouse executive runs the HO supply side: procurement obtain + dispatch ship.
    return const [_dashboard, _procurement, _dispatch, _alerts, _profile];
  }
  if (role.isBranchExecutive) {
    // Franchise/shop executive runs the branch: inventory tagging + dispatch receive.
    return const [_dashboard, _inventory, _dispatch, _alerts, _profile];
  }
  if (role.isLogisticsExecutive) {
    // Logistics executive runs deliveries off the order pipeline.
    return const [_dashboard, _orders, _alerts, _profile];
  }
  // Web-only roles (admin / ho_executive / finance / warehouse_manager /
  // franchise_manager) + any unknown: minimal shell → "use the web app".
  return const [_dashboard, _alerts, _profile];
}
