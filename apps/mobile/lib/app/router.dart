import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../common/ui.dart';
import '../data/models/role.dart';
import '../features/amc/amc_detail_screen.dart';
import '../features/amc/amc_form_screen.dart';
import '../features/amc/amc_screen.dart';
import '../features/auth/forgot_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/set_password_screen.dart';
import '../features/auth/verify_email_screen.dart';
import '../features/customers/customer_detail_screen.dart';
import '../features/customers/customers_screen.dart';
import '../features/dispatch/dispatch_screen.dart';
import '../features/jobs/checklist_screen.dart';
import '../features/jobs/job_detail_screen.dart';
import '../features/jobs/jobs_screen.dart';
import '../features/jobs/report_screen.dart';
import '../features/leads/lead_detail_screen.dart';
import '../features/leads/leads_screen.dart';
import '../features/inventory/demand_screen.dart';
import '../features/inventory/inventory_items_screen.dart';
import '../features/inventory/inventory_screen.dart';
import '../features/inventory/untagged_inventory_screen.dart';
import '../features/invoices/invoice_detail_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/procurement/po_detail_screen.dart';
import '../features/procurement/procurement_screen.dart';
import '../features/procurement/product_ledger_screen.dart';
import '../features/sale_registry/sale_registry_screen.dart';
import '../features/procurement/vendors_screen.dart';
import '../features/orders/order_detail_screen.dart';
import '../features/orders/orders_screen.dart';
import '../features/quotations/quotation_detail_screen.dart';
import '../features/overview/overview_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/service/faulty_inventory_screen.dart';
import '../features/service/service_detail_screen.dart';
import '../features/service/service_manager_inbox_screen.dart';
import '../features/service/service_report_screen.dart';
import '../features/service/service_screen.dart';
import '../features/support/support_cases_screen.dart';
import '../features/team/technicians_screen.dart';
import '../features/warranties/warranties_screen.dart';
import '../features/warranties/warranty_approvals_screen.dart';
import '../features/shell/app_shell.dart';
import '../core/storage/last_route_store.dart';
import 'nav.dart';
import 'providers.dart';

/// Locations reachable while signed out.
const _authLocations = {
  '/login',
  '/forgot',
  '/reset',
  '/set-password',
  '/verify-email',
};

bool _isAuthLocation(String loc) => _authLocations.any(loc.startsWith);

/// The bottom-nav locations for a role (used to avoid declaring a top-level
/// route for a path that is already a shell branch).
Set<String> _navLocations(Role role) =>
    {for (final d in destinationsFor(role)) d.location};

/// The screen for a bottom-nav location (branch roots).
Widget _screenForLocation(String location) {
  switch (location) {
    case '/jobs':
      return const JobsScreen();
    case '/warranty':
      return const WarrantiesScreen();
    case '/leads':
      return const LeadsScreen();
    case '/service':
      return const ServiceScreen();
    case '/support-cases':
      return const SupportCasesScreen();
    case '/technicians':
      return const TechniciansScreen();
    case '/customers':
      return const CustomersScreen();
    case '/procurement':
      return const ProcurementScreen();
    case '/inventory':
      return const InventoryScreen();
    case '/dispatch':
      return const DispatchScreen(embedded: true);
    case '/orders':
      return const OrdersScreen(embedded: true);
    case '/notifications':
      return const NotificationsScreen();
    case '/profile':
      return const ProfileScreen();
    case '/':
    default:
      return const OverviewScreen();
  }
}

/// The ONLY locations that may be persisted and restored on a cold start: this
/// role's bottom-nav destinations.
///
/// Those rebuild *inside* the shell, so the user always lands with the bottom bar
/// and can reach everything else. Every other screen — a detail page like
/// `/orders/<id>` **and** a full-screen page like `/sale-registry` — is a top-level
/// route: restoring one makes it the FIRST page in the stack, so there is nothing
/// to pop. No back arrow, and because the location was persisted the trap survives
/// restarts (the app had to be reinstalled to escape).
///
/// This is deliberately a WHITELIST. The previous guard blacklisted only detail
/// pages carrying an id, so every id-less full-screen route (/sale-registry,
/// /vendors, /products-ledger, /inventory/*, /amc, /warranty-approvals, ...) still
/// slipped through — and any route added later would have too. A whitelist fails
/// closed instead.
@visibleForTesting
bool isRestorableLocation(String loc, Role role) {
  final path = Uri.tryParse(loc)?.path ?? loc;
  return _navLocations(role).contains(path);
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  // Rebuild the router only when the ROLE changes (login/logout) — not on theme
  // or profile edits — so the role-derived branch set stays correct.
  final role = ref.watch(sessionProvider.select((s) => s.value?.role)) ?? Role.technician;

  // One-time deep-route restore after a cold start that already had a session
  // (the app was killed mid-use, e.g. by the device camera). Consumed once so it
  // never hijacks a normal navigation back to the dashboard.
  final restoreTarget = ref.read(restoreRouteProvider);
  final restoreSafe = restoreTarget != null &&
      restoreTarget != '/' &&
      !_isAuthLocation(restoreTarget) &&
      isRestorableLocation(restoreTarget, role);
  var restoreConsumed = !restoreSafe;
  if (restoreTarget != null && !restoreSafe) {
    // Drop a stale/unsafe value written by an older build. This is what unbricks
    // an install that is currently stuck re-opening a trapped screen: the bad
    // location is ignored AND erased, so the next launch starts clean.
    LastRouteStore().clear();
  }

  final router = GoRouter(
    initialLocation: '/',
    // NO restorationScopeId here, deliberately. GoRouter's restoration stores a single
    // URI and re-matches it on relaunch; for a flat top-level route such as
    // /sale-registry that rebuilds a ONE-PAGE stack with nothing to pop — the user
    // reopens the app already trapped, which no amount of guarding elsewhere can undo.
    // Cross-launch restore is handled instead by LastRouteStore, which only ever
    // stores a bottom-nav root (see isRestorableLocation). Widget-level state
    // (scroll offsets, text fields) is still restored via MaterialApp's own
    // restorationScopeId in app.dart.
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      if (session.isLoading) return null;
      final signedIn = session.value != null;
      final loc = state.matchedLocation;
      final onAuth = _isAuthLocation(loc);
      if (!signedIn && !onAuth) return '/login';
      if (signedIn && (loc == '/login' || loc == '/forgot')) return '/';
      // Restore the last screen once, on the cold-start landing at '/'.
      if (signedIn && !restoreConsumed && loc == '/') {
        restoreConsumed = true;
        return restoreTarget;
      }
      // Persist the current location for restore-after-kill — but ONLY a bottom-nav
      // root. Anything else is a top-level route that would come back with no back
      // stack, trapping the user (see isRestorableLocation). A kill on a detail or
      // full-screen page therefore restores to the last tab instead.
      if (signedIn && !onAuth) {
        final uri = state.uri.toString();
        if (isRestorableLocation(uri, role)) {
          LastRouteStore().save(uri);
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/forgot', builder: (_, _) => const ForgotScreen()),
      GoRoute(
        path: '/reset',
        builder: (_, s) => SetPasswordScreen(
          mode: SetPasswordMode.reset,
          token: s.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: '/set-password',
        builder: (_, s) => SetPasswordScreen(
          mode: SetPasswordMode.activate,
          token: s.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (_, s) =>
            VerifyEmailScreen(token: s.uri.queryParameters['token']),
      ),
      // Job detail + its on-site steps are full-screen (outside the shell).
      GoRoute(
        path: '/jobs/:id',
        builder: (_, s) => JobDetailScreen(jobId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'checklist',
            builder: (_, s) => ChecklistScreen(jobId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'report',
            builder: (_, s) => ReportScreen(jobId: s.pathParameters['id']!),
          ),
        ],
      ),
      // Lead detail is full-screen (outside the shell).
      GoRoute(
        path: '/leads/:id',
        builder: (_, s) => LeadDetailScreen(leadId: s.pathParameters['id']!),
      ),
      // Customer detail is full-screen (outside the shell). Reached from the
      // Customers list (MaterialPageRoute) and from notification deep-links.
      GoRoute(
        path: '/customers/:id',
        builder: (_, s) =>
            CustomerDetailScreen(customerId: s.pathParameters['id']!),
      ),
      // Service-manager review queue (spare-part approvals, returns, cost
      // overrides). Declared before /services/:id so it isn't parsed as an id.
      GoRoute(path: '/services/inbox', builder: (_, _) => const ServiceManagerInboxScreen()),
      // Faulty spare-part disposition (franchisee) — full-screen.
      GoRoute(path: '/inventory/faulty', builder: (_, _) => const FaultyInventoryScreen()),
      // Service-request detail + its visit report are full-screen (outside the shell).
      GoRoute(
        path: '/services/:id',
        builder: (_, s) => ServiceDetailScreen(requestId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'report',
            builder: (_, s) => ServiceReportScreen(requestId: s.pathParameters['id']!),
          ),
        ],
      ),
      // Quotation detail is full-screen (outside the shell).
      GoRoute(
        path: '/quotations/:id',
        builder: (_, s) => QuotationDetailScreen(quoteId: s.pathParameters['id']!),
      ),
      // Orders list is full-screen (outside the shell) — reached from the
      // dashboard "Orders" card. Roles that have Orders as a bottom tab (logistics
      // executive) reach it via the shell branch, so only add the top-level route
      // when it isn't already a nav branch.
      if (!_navLocations(role).contains('/orders'))
        GoRoute(path: '/orders', builder: (_, _) => const OrdersScreen()),
      GoRoute(
        path: '/orders/:id',
        builder: (_, s) => OrderDetailScreen(orderId: s.pathParameters['id']!),
      ),
      // AMC (SOW §9) — reached full-screen from the dashboard "AMC contracts"
      // card. `/amc/new` is declared before `/amc/:id` so it isn't parsed as an id.
      GoRoute(
          path: '/amc',
          builder: (_, _) =>
              const BranchScaffold(title: 'AMC contracts', child: AmcScreen())),
      GoRoute(path: '/amc/new', builder: (_, _) => const AmcFormScreen()),
      GoRoute(
        path: '/amc/:id',
        builder: (_, s) => AmcDetailScreen(amcId: s.pathParameters['id']!),
      ),
      // Warranty registry (SOW §8) — reached full-screen from the dashboard
      // "Warranties" card (its cards push the detail via MaterialPageRoute).
      if (!_navLocations(role).contains('/warranty'))
        GoRoute(
            path: '/warranty',
            builder: (_, _) => const BranchScaffold(
                title: 'Warranties', child: WarrantiesScreen())),
      // Extended-warranty approval inbox (finance primary + HO) — full-screen,
      // reached from the dashboard "Warranty approvals" card.
      GoRoute(
          path: '/warranty-approvals', builder: (_, _) => const WarrantyApprovalsScreen()),
      // Invoice detail is full-screen (outside the shell).
      GoRoute(
        path: '/invoices/:id',
        builder: (_, s) => InvoiceDetailScreen(invoiceId: s.pathParameters['id']!),
      ),
      // Purchase-order detail is full-screen (outside the shell).
      GoRoute(
        path: '/procurement/:id',
        builder: (_, s) => PoDetailScreen(poId: s.pathParameters['id']!),
      ),
      // Vendor master management (warehouse) — full-screen.
      GoRoute(path: '/vendors', builder: (_, _) => const VendorsScreen()),
      // Warehouse fulfilment: dispatch central→franchise stock + demand view.
      // Supply executives have Dispatch as a bottom tab (shell branch), so only
      // add the top-level route when it isn't already a nav branch.
      if (!_navLocations(role).contains('/dispatch'))
        GoRoute(path: '/dispatch', builder: (_, _) => const DispatchScreen()),
      GoRoute(path: '/products-ledger', builder: (_, _) => const ProductLedgerScreen()),
      GoRoute(path: '/sale-registry', builder: (_, _) => const SaleRegistryScreen()),
      // Roles without an Inventory bottom tab reach it full-screen (the dashboard
      // "My Inventory" card). Only add the top-level route when it isn't a nav branch.
      if (!_navLocations(role).contains('/inventory'))
        GoRoute(
            path: '/inventory',
            builder: (_, _) => const BranchScaffold(
                title: 'Inventory', child: InventoryScreen())),
      GoRoute(path: '/inventory/units', builder: (_, _) => const InventoryItemsScreen()),
      GoRoute(path: '/inventory/untagged', builder: (_, _) => const UntaggedInventoryScreen()),
      GoRoute(path: '/inventory/demand', builder: (_, _) => const DemandScreen()),
      // Bottom-nav shell: role-derived branches (state preserved per branch).
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          for (final d in destinationsFor(role))
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: d.location,
                  builder: (_, _) => _screenForLocation(d.location),
                ),
              ],
            ),
        ],
      ),
    ],
  );
  return router;
});
