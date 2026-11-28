import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/dio_client.dart';
import '../core/storage/token_store.dart';
import '../core/theme/tokens.dart';
import '../core/util/hex_color.dart';
import '../data/amc_repository.dart';
import '../data/models/amc.dart';
import '../data/audit_repository.dart';
import '../data/models/audit_entry.dart';
import '../data/auth_repository.dart';
import '../data/customers_repository.dart';
import '../data/franchise_repository.dart';
import '../data/installations_repository.dart';
import '../data/leads_repository.dart';
import '../data/sale_registry_repository.dart';
import '../data/models/customer.dart';
import '../data/models/followup.dart';
import '../data/models/franchise.dart';
import '../data/models/installation_job.dart';
import '../data/models/installation_media.dart';
import '../data/models/lead.dart';
import '../data/models/notification.dart';
import '../data/models/invoice.dart';
import '../data/models/order.dart';
import '../data/models/amc_plan.dart';
import '../data/models/product.dart';
import '../data/models/product_type.dart';
import '../data/models/purchase_order.dart';
import '../data/models/warranty_extension.dart';
import '../data/models/quotation.dart';
import '../data/models/service_request.dart';
import '../data/models/stock_level.dart';
import '../data/models/role.dart';
import '../data/models/user.dart';
import '../data/models/vendor.dart';
import '../data/models/warranty.dart';
import '../data/notifications_repository.dart';
import '../data/dispatch_repository.dart';
import '../data/inventory_repository.dart';
import '../data/models/dispatch_order.dart';
import '../data/models/inventory_item.dart';
import '../data/invoices_repository.dart';
import '../data/orders_repository.dart';
import '../data/procurement_repository.dart';
import '../data/products_repository.dart';
import '../data/product_types_repository.dart';
import '../data/profile_repository.dart';
import '../data/quotations_repository.dart';
import '../data/service_repository.dart';
import '../data/spare_parts_repository.dart';
import '../data/support_cases_repository.dart';
import '../data/models/spare_part.dart';
import '../data/models/support_case.dart';
import '../data/models/service_report.dart';
import '../data/users_repository.dart';
import '../data/vendors_repository.dart';
import '../data/warranties_repository.dart';

// ---------------------------------------------------------------------------
// Infrastructure
// ---------------------------------------------------------------------------
final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore());

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    tokens: ref.watch(tokenStoreProvider),
    onSessionExpired: () => ref.read(sessionProvider.notifier).onExpired(),
  );
});

final _dioProvider = Provider((ref) => ref.watch(apiClientProvider).dio);

/// The deep route to restore on a cold start after the app was killed while
/// logged in (e.g. by the device camera). Overridden in `main()`; null = none.
final restoreRouteProvider = Provider<String?>((ref) => null);

// ---------------------------------------------------------------------------
// Repositories
// ---------------------------------------------------------------------------
final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(
      dio: ref.watch(_dioProvider),
      tokens: ref.watch(tokenStoreProvider),
    ));
final profileRepositoryProvider =
    Provider<ProfileRepository>((ref) => ProfileRepository(ref.watch(_dioProvider)));
final notificationsRepositoryProvider = Provider<NotificationsRepository>(
    (ref) => NotificationsRepository(ref.watch(_dioProvider)));
final franchiseRepositoryProvider =
    Provider<FranchiseRepository>((ref) => FranchiseRepository(ref.watch(_dioProvider)));
final usersRepositoryProvider =
    Provider<UsersRepository>((ref) => UsersRepository(ref.watch(_dioProvider)));
final installationsRepositoryProvider = Provider<InstallationsRepository>(
    (ref) => InstallationsRepository(ref.watch(_dioProvider)));
final warrantiesRepositoryProvider = Provider<WarrantiesRepository>(
    (ref) => WarrantiesRepository(ref.watch(_dioProvider)));
final leadsRepositoryProvider =
    Provider<LeadsRepository>((ref) => LeadsRepository(ref.watch(_dioProvider)));
final customersRepositoryProvider = Provider<CustomersRepository>(
    (ref) => CustomersRepository(ref.watch(_dioProvider)));
final saleRegistryRepositoryProvider = Provider<SaleRegistryRepository>(
    (ref) => SaleRegistryRepository(ref.watch(_dioProvider)));
final productsRepositoryProvider =
    Provider<ProductsRepository>((ref) => ProductsRepository(ref.watch(_dioProvider)));
final productTypesRepositoryProvider = Provider<ProductTypesRepository>(
    (ref) => ProductTypesRepository(ref.watch(_dioProvider)));
final quotationsRepositoryProvider = Provider<QuotationsRepository>(
    (ref) => QuotationsRepository(ref.watch(_dioProvider)));
final ordersRepositoryProvider =
    Provider<OrdersRepository>((ref) => OrdersRepository(ref.watch(_dioProvider)));
final invoicesRepositoryProvider =
    Provider<InvoicesRepository>((ref) => InvoicesRepository(ref.watch(_dioProvider)));
final procurementRepositoryProvider =
    Provider<ProcurementRepository>((ref) => ProcurementRepository(ref.watch(_dioProvider)));
final vendorsRepositoryProvider =
    Provider<VendorsRepository>((ref) => VendorsRepository(ref.watch(_dioProvider)));
final inventoryRepositoryProvider =
    Provider<InventoryRepository>((ref) => InventoryRepository(ref.watch(_dioProvider)));
final dispatchRepositoryProvider =
    Provider<DispatchRepository>((ref) => DispatchRepository(ref.watch(_dioProvider)));
final serviceRepositoryProvider =
    Provider<ServiceRepository>((ref) => ServiceRepository(ref.watch(_dioProvider)));
final sparePartsRepositoryProvider =
    Provider<SparePartsRepository>((ref) => SparePartsRepository(ref.watch(_dioProvider)));
final amcRepositoryProvider =
    Provider<AmcRepository>((ref) => AmcRepository(ref.watch(_dioProvider)));
final auditRepositoryProvider =
    Provider<AuditRepository>((ref) => AuditRepository(ref.watch(_dioProvider)));
final supportCasesRepositoryProvider = Provider<SupportCasesRepository>(
    (ref) => SupportCasesRepository(ref.watch(_dioProvider)));

// ---------------------------------------------------------------------------
// Session (null = signed out, data(user) = signed in, loading = bootstrapping)
// ---------------------------------------------------------------------------
final sessionProvider =
    AsyncNotifierProvider<SessionNotifier, User?>(SessionNotifier.new);

class SessionNotifier extends AsyncNotifier<User?> {
  @override
  Future<User?> build() async {
    final repo = ref.read(authRepositoryProvider);
    if (!await repo.hasSession()) return null;
    try {
      return await repo.me();
    } catch (_) {
      return null;
    }
  }

  Future<void> login(String email, String password) async {
    final repo = ref.read(authRepositoryProvider);
    state = const AsyncValue.loading();
    try {
      state = AsyncValue.data(await repo.login(email, password));
    } catch (e, st) {
      state = const AsyncValue.data(null);
      Error.throwWithStackTrace(e, st); // let the login screen surface it
    }
  }

  /// Called after `/auth/set-password` auto-login returns a user.
  void completeLogin(User user) => state = AsyncValue.data(user);

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AsyncValue.data(null);
  }

  /// Invoked by the Dio interceptor when refresh fails.
  void onExpired() => state = const AsyncValue.data(null);

  /// Replace the cached user after a profile edit (keeps theme/accent in sync).
  void setUser(User user) => state = AsyncValue.data(user);

  Future<void> reload() async {
    try {
      state = AsyncValue.data(await ref.read(profileRepositoryProvider).get());
    } catch (_) {/* keep previous */}
  }
}

// ---------------------------------------------------------------------------
// Theme derived from the signed-in user (accent + light/dark)
// ---------------------------------------------------------------------------
final accentColorProvider = Provider<Color>((ref) {
  final user = ref.watch(sessionProvider).value;
  return resolveAccent(hexToColor(user?.accentColor));
});

final themeModeProvider = Provider<ThemeMode>((ref) {
  switch (ref.watch(sessionProvider).value?.theme) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
});

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------
final unreadCountProvider = FutureProvider<int>((ref) async {
  if (ref.watch(sessionProvider).value == null) return 0;
  return ref.read(notificationsRepositoryProvider).unreadCount();
});

final notificationsProvider = AsyncNotifierProvider<NotificationsNotifier,
    List<AppNotification>>(NotificationsNotifier.new);

class NotificationsNotifier extends AsyncNotifier<List<AppNotification>> {
  @override
  Future<List<AppNotification>> build() async {
    if (ref.watch(sessionProvider).value == null) return const [];
    final page = await ref.read(notificationsRepositoryProvider).list();
    return page.items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(notificationsRepositoryProvider).list()).items,
    );
    ref.invalidate(unreadCountProvider);
  }

  /// Background poll (shell timer): refetch the first page without touching
  /// the unread count, and return it so the shell can pop new arrivals. Errors
  /// keep the previous list (a flaky network shouldn't blank the screen).
  Future<List<AppNotification>?> sync() async {
    if (ref.read(sessionProvider).value == null) return null;
    try {
      final items = (await ref.read(notificationsRepositoryProvider).list()).items;
      state = AsyncValue.data(items);
      return items;
    } catch (_) {
      return null;
    }
  }

  Future<void> markRead(String id) async {
    await ref.read(notificationsRepositoryProvider).markRead(id);
    final current = state.value ?? const [];
    state = AsyncValue.data([
      for (final n in current)
        n.id == id ? n.copyWith(isRead: true, readAt: DateTime.now()) : n,
    ]);
    ref.invalidate(unreadCountProvider);
  }

  Future<void> markAllRead() async {
    await ref.read(notificationsRepositoryProvider).markAllRead();
    final current = state.value ?? const [];
    state = AsyncValue.data([for (final n in current) n.copyWith(isRead: true)]);
    ref.invalidate(unreadCountProvider);
  }
}

// ---------------------------------------------------------------------------
// Installation jobs (technician)
// ---------------------------------------------------------------------------
final jobsProvider =
    AsyncNotifierProvider<JobsNotifier, List<InstallationJob>>(JobsNotifier.new);

class JobsNotifier extends AsyncNotifier<List<InstallationJob>> {
  @override
  Future<List<InstallationJob>> build() async {
    if (ref.watch(sessionProvider).value == null) return const [];
    return (await ref.read(installationsRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(installationsRepositoryProvider).list()).items,
    );
  }
}

/// Detail for one job (auto-refreshed by invalidating on transitions).
final jobProvider = FutureProvider.family<InstallationJob, String>((ref, id) async {
  return ref.read(installationsRepositoryProvider).get(id);
});

/// Site photos + customer signature attached to a job (SOW §7/§19).
final jobMediaProvider =
    FutureProvider.family<List<InstallationMedia>, String>((ref, jobId) async {
  return ref.read(installationsRepositoryProvider).listMedia(jobId);
});

/// Extended-warranty requests raised on a job.
final jobExtensionsProvider =
    FutureProvider.family<List<WarrantyExtensionRequest>, String>((ref, jobId) async {
  return ref.read(installationsRepositoryProvider).listExtensions(jobId);
});

/// Admin-configured AMC plans a technician can sell.
final amcPlansProvider = FutureProvider.autoDispose<List<AmcPlanConfig>>((ref) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return ref.read(amcRepositoryProvider).listPlans();
});

/// Assignable technicians (for the dispatch picker).
final techniciansProvider =
    FutureProvider.autoDispose<List<({String id, String name})>>((ref) async {
  return ref.read(installationsRepositoryProvider).listTechnicians();
});

// ---------------------------------------------------------------------------
// Registered warranties (technician sees warranties from jobs they installed)
// ---------------------------------------------------------------------------
final warrantiesProvider =
    AsyncNotifierProvider<WarrantiesNotifier, List<Warranty>>(WarrantiesNotifier.new);

class WarrantiesNotifier extends AsyncNotifier<List<Warranty>> {
  @override
  Future<List<Warranty>> build() async {
    final user = ref.watch(sessionProvider).value;
    // Warranty endpoints require install:read — finance is the only operational
    // role without it, so skip the call there to avoid a guaranteed 403.
    if (user == null || user.role == Role.finance) return const [];
    return (await ref.read(warrantiesRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(warrantiesRepositoryProvider).list()).items,
    );
  }
}

/// Pending extended-warranty requests awaiting finance/HO approval.
final warrantyExtensionQueueProvider =
    FutureProvider.autoDispose<List<WarrantyExtensionRequest>>((ref) async {
  final user = ref.watch(sessionProvider).value;
  if (user == null) return const [];
  return ref.read(warrantiesRepositoryProvider).extensionQueue(status: 'pending');
});

// ---------------------------------------------------------------------------
// Leads (sales funnel — only sales-funnel roles fetch them)
// ---------------------------------------------------------------------------
final leadsProvider =
    AsyncNotifierProvider<LeadsNotifier, List<Lead>>(LeadsNotifier.new);

class LeadsNotifier extends AsyncNotifier<List<Lead>> {
  @override
  Future<List<Lead>> build() async {
    final user = ref.watch(sessionProvider).value;
    if (user == null || !user.role.isSalesFunnel) return const [];
    return (await ref.read(leadsRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(leadsRepositoryProvider).list()).items,
    );
  }
}

/// Detail for one lead (invalidate on transitions/convert).
final leadProvider = FutureProvider.family<Lead, String>((ref, id) async {
  return ref.read(leadsRepositoryProvider).get(id);
});

/// Executives who can own a lead (+ their active-lead count) — Assign picker.
final leadAssigneesProvider = FutureProvider.autoDispose<
    List<({String id, String name, String role, int activeLeadCount})>>(
  (ref) async => ref.read(leadsRepositoryProvider).listAssignees(),
);

/// Franchises the caller can see (head-office roles pick one when creating CRM
/// records; franchise users' franchise is resolved server-side).
final franchisesProvider = FutureProvider.autoDispose<List<Franchise>>((ref) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return (await ref.read(franchiseRepositoryProvider).list()).items;
});

// ---------------------------------------------------------------------------
// Products + Quotations
// ---------------------------------------------------------------------------
/// Active products for the quote line picker.
final productsProvider = FutureProvider.autoDispose<List<Product>>((ref) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return (await ref.read(productsRepositoryProvider).list()).items;
});

/// Active, admin-configured product types for the lead requirement picker.
final productTypesProvider = FutureProvider.autoDispose<List<ProductType>>((ref) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return ref.read(productTypesRepositoryProvider).list(activeOnly: true);
});

/// Quotations for a given lead (shown on the lead detail).
final leadQuotationsProvider =
    FutureProvider.family<List<Quotation>, String>((ref, leadId) async {
  return (await ref.read(quotationsRepositoryProvider).list(leadId: leadId)).items;
});

/// Follow-ups for a given lead (shown on the lead detail).
final leadFollowupsProvider =
    FutureProvider.family<List<Followup>, String>((ref, leadId) async {
  return ref.read(leadsRepositoryProvider).listFollowups(leadId);
});

/// Detail for one quotation (invalidate on funnel transitions).
final quotationProvider = FutureProvider.family<Quotation, String>((ref, id) async {
  return ref.read(quotationsRepositoryProvider).get(id);
});

/// Revision chain for a quotation (#12) — every revision, newest first.
final quotationRevisionsProvider =
    FutureProvider.family<List<Quotation>, String>((ref, id) async {
  return ref.read(quotationsRepositoryProvider).revisions(id);
});

/// Live per-franchise stock map keyed by product_id, for the quote line editor (#9).
final quoteStockProvider =
    FutureProvider.family.autoDispose<Map<String, int>, String>((ref, franchiseId) async {
  if (franchiseId.isEmpty) return const {};
  return ref.read(quotationsRepositoryProvider).stockMap(franchiseId: franchiseId);
});

/// All orders visible to the user (franchise-scoped server-side). The Orders
/// list screen filters client-side. Gated to roles that hold order:read.
final ordersProvider =
    AsyncNotifierProvider<OrdersNotifier, List<Order>>(OrdersNotifier.new);

class OrdersNotifier extends AsyncNotifier<List<Order>> {
  @override
  Future<List<Order>> build() async {
    final user = ref.watch(sessionProvider).value;
    if (user == null ||
        !(user.role.isSalesFunnel ||
            user.role.isSupport ||
            user.role.isServiceManager ||
            user.role.isWarehouse ||
            user.role.isLogisticsExecutive ||
            user.role == Role.finance)) {
      return const [];
    }
    return (await ref.read(ordersRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(ordersRepositoryProvider).list()).items,
    );
  }
}

/// Detail for one order (invalidate on stage updates).
final orderProvider = FutureProvider.family<Order, String>((ref, id) async {
  return ref.read(ordersRepositoryProvider).get(id);
});

/// Per-unit serial sheet for an order (drives invoice generation).
final orderSerialsProvider =
    FutureProvider.family<OrderSerialSheet, String>((ref, id) async {
  return ref.read(ordersRepositoryProvider).getSerials(id);
});

/// Payment ledger for an order (SOW §6).
final orderPaymentsProvider =
    FutureProvider.family<List<OrderPayment>, String>((ref, id) async {
  return ref.read(ordersRepositoryProvider).listPayments(id);
});

/// Delivery media (cargo/POD photos + acknowledger signature) for an order.
final orderMediaProvider =
    FutureProvider.family<List<OrderMedia>, String>((ref, id) async {
  return ref.read(ordersRepositoryProvider).listMedia(id);
});

// ---------------------------------------------------------------------------
// Invoices (GST billing — finance + the funnel roles, SOW §10/§11)
// ---------------------------------------------------------------------------
final invoicesProvider =
    AsyncNotifierProvider<InvoicesNotifier, List<Invoice>>(InvoicesNotifier.new);

class InvoicesNotifier extends AsyncNotifier<List<Invoice>> {
  @override
  Future<List<Invoice>> build() async {
    final user = ref.watch(sessionProvider).value;
    if (user == null ||
        !(user.role == Role.finance || user.role.isHeadOffice || user.role.isSalesFunnel)) {
      return const [];
    }
    return (await ref.read(invoicesRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(invoicesRepositoryProvider).list()).items,
    );
  }
}

/// Detail for one invoice (invalidate on status change).
final invoiceProvider = FutureProvider.family<Invoice, String>((ref, id) async {
  return ref.read(invoicesRepositoryProvider).get(id);
});

/// Invoices raised against a given order (shown on the order detail).
final invoicesForOrderProvider =
    FutureProvider.family<List<Invoice>, String>((ref, orderId) async {
  return (await ref.read(invoicesRepositoryProvider).list(orderId: orderId)).items;
});

// ---------------------------------------------------------------------------
// Procurement + inventory (warehouse + finance + franchise, SOW §12/§13)
// ---------------------------------------------------------------------------
final purchaseOrdersProvider =
    AsyncNotifierProvider<PurchaseOrdersNotifier, List<PurchaseOrder>>(PurchaseOrdersNotifier.new);

class PurchaseOrdersNotifier extends AsyncNotifier<List<PurchaseOrder>> {
  @override
  Future<List<PurchaseOrder>> build() async {
    final user = ref.watch(sessionProvider).value;
    if (user == null ||
        !(user.role.isWarehouse ||
            user.role == Role.finance ||
            user.role.isHeadOffice ||
            user.role.isSalesFunnel)) {
      return const [];
    }
    return (await ref.read(procurementRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(procurementRepositoryProvider).list()).items,
    );
  }
}

/// Detail for one purchase order (invalidate on transitions).
final purchaseOrderProvider = FutureProvider.family<PurchaseOrder, String>((ref, id) async {
  return ref.read(procurementRepositoryProvider).get(id);
});

/// Active vendors (for the order vendor picker + the vendors list).
final vendorsProvider = FutureProvider.autoDispose<List<Vendor>>((ref) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return (await ref.read(vendorsRepositoryProvider).list()).items;
});

/// Per-franchise stock levels (the Inventory tab).
final stockProvider =
    AsyncNotifierProvider<StockNotifier, List<StockLevel>>(StockNotifier.new);

class StockNotifier extends AsyncNotifier<List<StockLevel>> {
  @override
  Future<List<StockLevel>> build() async {
    final user = ref.watch(sessionProvider).value;
    // isFranchisee covers the franchise executive (the manager is already in
    // isSalesFunnel) so the mobile branch Inventory tab loads its stock.
    if (user == null ||
        !(user.role.isWarehouse ||
            user.role.isHeadOffice ||
            user.role.isSalesFunnel ||
            user.role.isFranchisee)) {
      return const [];
    }
    return (await ref.read(inventoryRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(inventoryRepositoryProvider).list()).items,
    );
  }
}

/// Warehouse fulfilment/demand view (central low + franchise low stock).
final stockDemandProvider = FutureProvider.autoDispose<StockDemand>((ref) async {
  if (ref.watch(sessionProvider).value == null) {
    return const StockDemand(centralLow: [], franchiseLow: []);
  }
  return ref.read(inventoryRepositoryProvider).demand();
});

/// Serial-tracked units (owner-scoped by the backend). `status` '' = all.
final inventoryItemsProvider =
    FutureProvider.family.autoDispose<List<InventoryItem>, String>((ref, status) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return (await ref.read(inventoryRepositoryProvider).items(
    status: status.isEmpty ? null : status,
  )).items;
});

/// Dispatch orders, optionally filtered by status ('' = all).
final dispatchListProvider =
    FutureProvider.family.autoDispose<List<DispatchOrder>, String>((ref, status) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return (await ref.read(dispatchRepositoryProvider).list(
    status: status.isEmpty ? null : status,
  )).items;
});

final dispatchProvider =
    FutureProvider.family.autoDispose<DispatchOrder, String>((ref, id) async {
  return ref.read(dispatchRepositoryProvider).get(id);
});

/// The serial-tracked units attached to a dispatch (for the products summary).
final dispatchItemsProvider =
    FutureProvider.family.autoDispose<List<InventoryItem>, String>((ref, id) async {
  return ref.read(dispatchRepositoryProvider).items(id);
});

// ---------------------------------------------------------------------------
// Support cases (customer support, batch12)
// ---------------------------------------------------------------------------
/// The technician bench a service manager administers (batch12b). The API scopes
/// it to their franchise and to the roles they may manage.
final techniciansAdminProvider =
    AsyncNotifierProvider<TechniciansAdminNotifier, List<User>>(TechniciansAdminNotifier.new);

class TechniciansAdminNotifier extends AsyncNotifier<List<User>> {
  @override
  Future<List<User>> build() async {
    final user = ref.watch(sessionProvider).value;
    if (user == null || !user.role.canViewTechnicians) return const [];
    return ref.read(usersRepositoryProvider).listTechnicians();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => ref.read(usersRepositoryProvider).listTechnicians(),
    );
  }
}

final supportCasesProvider =
    AsyncNotifierProvider<SupportCasesNotifier, List<SupportCase>>(SupportCasesNotifier.new);

class SupportCasesNotifier extends AsyncNotifier<List<SupportCase>> {
  @override
  Future<List<SupportCase>> build() async {
    final user = ref.watch(sessionProvider).value;
    if (user == null || !user.role.isSupport) return const [];
    return (await ref.read(supportCasesRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(supportCasesRepositoryProvider).list()).items,
    );
  }
}

/// Detail for one support case (invalidate on assign/status/update).
final supportCaseProvider = FutureProvider.family<SupportCase, String>((ref, id) async {
  return ref.read(supportCasesRepositoryProvider).get(id);
});

// ---------------------------------------------------------------------------
// Service / support tickets (customer support + technician, SOW §22)
// ---------------------------------------------------------------------------
final servicesProvider =
    AsyncNotifierProvider<ServicesNotifier, List<ServiceRequest>>(ServicesNotifier.new);

class ServicesNotifier extends AsyncNotifier<List<ServiceRequest>> {
  @override
  Future<List<ServiceRequest>> build() async {
    final user = ref.watch(sessionProvider).value;
    if (user == null ||
        !(user.role.isSupport || user.role.isTechnician || user.role.isServiceManager)) {
      return const [];
    }
    return (await ref.read(serviceRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(serviceRepositoryProvider).list()).items,
    );
  }
}

/// Detail for one service request (invalidate on transitions/stage updates).
final serviceProvider = FutureProvider.family<ServiceRequest, String>((ref, id) async {
  return ref.read(serviceRepositoryProvider).get(id);
});

/// Assignable technicians for the service dispatch picker.
final serviceTechniciansProvider =
    FutureProvider.autoDispose<List<({String id, String name})>>((ref) async {
  return ref.read(serviceRepositoryProvider).listTechnicians();
});

/// Untagged (un-serialised) in-stock units the actor owns, grouped by product.
final untaggedSummaryProvider = FutureProvider.autoDispose<
    List<({String? productId, String productName, int count})>>((ref) async {
  return ref.read(inventoryRepositoryProvider).untaggedSummary();
});

/// The configured normal service charge (₹) — for the support create preview.
/// Server-resolved coverage for the service create screen, keyed by
/// (customerId, comma-joined sorted product ids).
final serviceCoveragePreviewProvider = FutureProvider.autoDispose
    .family<({String type, String? warrantyCoverage, double charge}), (String, String)>(
        (ref, key) {
  final ids = key.$2.isEmpty ? <String>[] : key.$2.split(',');
  return ref.read(serviceRepositoryProvider).coveragePreview(key.$1, ids);
});

final serviceChargeConfigProvider = FutureProvider.autoDispose<double>((ref) async {
  return ref.read(serviceRepositoryProvider).serviceChargeConfig();
});

/// Service checklist / report / media / invoice-preview (technician workflow).
final serviceChecklistProvider =
    FutureProvider.family.autoDispose<List<ServiceChecklistItem>, String>((ref, id) async {
  return ref.read(serviceRepositoryProvider).getChecklist(id);
});
final serviceReportProvider =
    FutureProvider.family.autoDispose<ServiceReport?, String>((ref, id) async {
  return ref.read(serviceRepositoryProvider).getReport(id);
});
final serviceMediaProvider = FutureProvider.family
    .autoDispose<List<({String id, String kind, String? caption})>, String>((ref, id) async {
  return ref.read(serviceRepositoryProvider).listMedia(id);
});
final serviceInvoicePreviewProvider =
    FutureProvider.family.autoDispose<ServiceInvoicePreview, String>((ref, id) async {
  return ref.read(serviceRepositoryProvider).invoicePreview(id);
});

/// Catalog products whose product type is "Spare Part" — the only items a
/// technician may request as spare parts (SOW §22).
final sparePartProductsProvider = FutureProvider.autoDispose<List<Product>>((ref) async {
  final products = await ref.read(productsProvider.future);
  final types = await ref.read(productTypesProvider.future);
  final spareTypeIds = {
    for (final t in types)
      if (t.name.toLowerCase() == 'spare part') t.id,
  };
  return products.where((p) => spareTypeIds.contains(p.productTypeId)).toList();
});

// ---------------------------------------------------------------------------
// Spare parts (technician request / SM approval / franchisee faulty)
// ---------------------------------------------------------------------------
/// Spare-part requests for one service request (technician + SM detail view).
final sparePartRequestsProvider =
    FutureProvider.family.autoDispose<List<SparePartRequest>, String>((ref, serviceId) async {
  return ref.read(sparePartsRepositoryProvider).listRequests(serviceRequestId: serviceId);
});

/// Open spare-part requests across the franchise (service-manager inbox):
/// pending (awaiting a decision) + approved (awaiting fulfilment).
final sparePartInboxProvider =
    FutureProvider.autoDispose<List<SparePartRequest>>((ref) async {
  final all = await ref.read(sparePartsRepositoryProvider).listRequests();
  return all
      .where((r) => r.status == SparePartStatus.pending || r.status == SparePartStatus.approved)
      .toList();
});

/// Pending faulty returns awaiting the service manager's acceptance.
final sparePartReturnInboxProvider =
    FutureProvider.autoDispose<List<SparePartReturn>>((ref) async {
  return ref.read(sparePartsRepositoryProvider).listReturns(status: 'pending');
});

/// Faulty inventory items awaiting the franchisee's Fixed/Discard call.
final faultyItemsProvider = FutureProvider.autoDispose<List<InventoryItem>>((ref) async {
  return ref.read(sparePartsRepositoryProvider).listFaulty();
});

/// Service requests with a pending cost-override (service-manager approval inbox).
final serviceOverrideInboxProvider =
    FutureProvider.autoDispose<List<ServiceRequest>>((ref) async {
  final page = await ref.read(serviceRepositoryProvider).list(overrideStatus: 'pending');
  return page.items;
});

// ---------------------------------------------------------------------------
// Customers
// ---------------------------------------------------------------------------
final customersProvider =
    AsyncNotifierProvider<CustomersNotifier, List<Customer>>(CustomersNotifier.new);

class CustomersNotifier extends AsyncNotifier<List<Customer>> {
  @override
  Future<List<Customer>> build() async {
    final user = ref.watch(sessionProvider).value;
    if (user == null || !(user.role.isSalesFunnel || user.role.isSupport)) {
      return const [];
    }
    return (await ref.read(customersRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(customersRepositoryProvider).list()).items,
    );
  }
}

/// One customer's full record + the tabs of their detail page.
final customerProvider = FutureProvider.family.autoDispose<Customer, String>((ref, id) async {
  return ref.read(customersRepositoryProvider).get(id);
});
final customerSerialsProvider =
    FutureProvider.family.autoDispose<List<CustomerSerial>, String>((ref, id) async {
  return ref.read(customersRepositoryProvider).serials(id);
});
final customerProductsProvider =
    FutureProvider.family.autoDispose<List<CustomerProduct>, String>((ref, id) async {
  return ref.read(customersRepositoryProvider).products(id);
});
final customerOrdersProvider =
    FutureProvider.family.autoDispose<List<Order>, String>((ref, id) async {
  return (await ref.read(ordersRepositoryProvider).list(customerId: id)).items;
});
final customerInvoicesProvider =
    FutureProvider.family.autoDispose<List<Invoice>, String>((ref, id) async {
  return (await ref.read(invoicesRepositoryProvider).list(customerId: id)).items;
});
final customerWarrantiesProvider =
    FutureProvider.family.autoDispose<List<Warranty>, String>((ref, id) async {
  return (await ref.read(warrantiesRepositoryProvider).list(customerId: id)).items;
});
final customerAmcProvider =
    FutureProvider.family.autoDispose<List<AmcContract>, String>((ref, id) async {
  return (await ref.read(amcRepositoryProvider).list(customerId: id)).items;
});

// ---------------------------------------------------------------------------
// AMC — annual maintenance contracts (support/sales/franchise, SOW §9)
// ---------------------------------------------------------------------------
final amcContractsProvider =
    AsyncNotifierProvider<AmcContractsNotifier, List<AmcContract>>(AmcContractsNotifier.new);

class AmcContractsNotifier extends AsyncNotifier<List<AmcContract>> {
  @override
  Future<List<AmcContract>> build() async {
    final user = ref.watch(sessionProvider).value;
    // AMC_READ roles: support, sales-funnel (HO/sales/franchisee), finance, technician.
    if (user == null ||
        !(user.role.isSupport ||
            user.role.isSalesFunnel ||
            user.role == Role.finance ||
            user.role.isTechnician)) {
      return const [];
    }
    return (await ref.read(amcRepositoryProvider).list()).items;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () async => (await ref.read(amcRepositoryProvider).list()).items,
    );
  }
}

/// Detail for one AMC contract (invalidate on renew/cancel/visit).
final amcContractProvider = FutureProvider.family<AmcContract, String>((ref, id) async {
  return ref.read(amcRepositoryProvider).get(id);
});

/// AMC status summary for dashboards (active / expiring-soon / expired).
final amcSummaryProvider = FutureProvider.autoDispose<AmcSummary>((ref) async {
  if (ref.watch(sessionProvider).value == null) {
    return const AmcSummary(active: 0, expiringSoon: 0, expired: 0, total: 0);
  }
  return ref.read(amcRepositoryProvider).summary();
});

// ---------------------------------------------------------------------------
// Activity / audit trail (per-record) — key is (resourceType, resourceId)
// ---------------------------------------------------------------------------
final auditLogProvider =
    FutureProvider.family<List<AuditEntry>, (String, String)>((ref, key) async {
  return ref.read(auditRepositoryProvider).list(key.$1, key.$2);
});

