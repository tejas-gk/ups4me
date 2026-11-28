/// User roles — mirrors `backend/app/core/permissions.py` and
/// `apps/web/lib/types.ts`.
///
/// FINAL MOBILE ROSTER (roles that get a functional mobile app): salesExecutive,
/// serviceManager, technician, customerSupport, warehouseExecutive,
/// franchiseExecutive, shopExecutive, logisticsExecutive. The remaining roles are WEB-ONLY —
/// if they sign in on mobile they get a minimal [dashboard, alerts, profile]
/// shell that points them at the web app.
enum Role {
  admin('admin', 'Admin'),
  hoExecutive('ho_executive', 'HO Executive'),
  finance('finance', 'Finance'),
  warehouseManager('warehouse_manager', 'Warehouse Manager'),
  warehouseExecutive('warehouse_executive', 'Warehouse Executive'),
  franchiseManager('franchise_manager', 'Franchise Manager'),
  franchiseExecutive('franchise_executive', 'Franchise Executive'),
  shopExecutive('shop_executive', 'Shop Executive'),
  logisticsExecutive('logistics_executive', 'Logistics Executive'),
  salesExecutive('sales_executive', 'Sales Executive'),
  serviceManager('service_manager', 'Service Manager'),
  customerSupport('customer_support', 'Customer Support'),
  technician('technician', 'Technician');

  const Role(this.wire, this.label);

  /// Backend/JSON value, e.g. `ho_executive`.
  final String wire;

  /// Human label for display, e.g. `HO Executive`.
  final String label;

  static Role fromWire(String? value) {
    return Role.values.firstWhere(
      (r) => r.wire == value,
      // Truly-unknown values fall back to the least-privileged mobile role.
      orElse: () => Role.technician,
    );
  }

  /// Head-office roles have no franchise (franchise_id == null).
  bool get isHeadOffice =>
      this == Role.admin ||
      this == Role.hoExecutive ||
      this == Role.finance ||
      this == Role.warehouseManager ||
      this == Role.warehouseExecutive;

  /// The field technician — sees the installation + service-visit workflows.
  bool get isTechnician => this == Role.technician;

  /// Customer support — owns the post-sale service loop (SOW §22).
  bool get isSupport => this == Role.customerSupport;

  /// Service manager — branch head of technicians (installs + service jobs, SOW §5/§7).
  bool get isServiceManager => this == Role.serviceManager;

  /// Warehouse manager — the HO supply desk (web app only).
  bool get isWarehouseManager => this == Role.warehouseManager;

  /// Warehouse executive — the mobile supply operator (procurement obtain + dispatch ship).
  bool get isWarehouseExecutive => this == Role.warehouseExecutive;

  /// Franchise manager — the branch head / franchise admin (web app only).
  bool get isFranchiseManager => this == Role.franchiseManager;

  /// Franchise executive — the mobile franchise operator (inventory tagging + dispatch receive).
  bool get isFranchiseExecutive => this == Role.franchiseExecutive;

  /// Shop executive — brand-shop counterpart of the franchise executive.
  bool get isShopExecutive => this == Role.shopExecutive;

  /// Either branch-side field operator — both share the same mobile surface.
  bool get isBranchExecutive => isFranchiseExecutive || isShopExecutive;

  /// Logistics executive — the mobile delivery operator (orders → deliver).
  bool get isLogisticsExecutive => this == Role.logisticsExecutive;

  /// Backward-compat: any warehouse-side role (HO desk or mobile executive).
  /// Existing supply screens gate on this so they cover both.
  bool get isWarehouse => isWarehouseManager || isWarehouseExecutive;

  /// Backward-compat: any franchise-side role (branch head or mobile executive).
  bool get isFranchisee => isFranchiseManager || isBranchExecutive;

  /// Mirrors the backend `_assert_order_mutable` exemptions: after an order is
  /// transferred to a service manager, these roles keep control (the assigned SM is
  /// handled separately). Deliberately admin/ho_executive/franchise_manager only.
  bool get keepsControlAfterTransfer =>
      this == Role.admin ||
      this == Role.hoExecutive ||
      this == Role.franchiseManager;

  /// Roles that operate the sales funnel (hold `lead:read`) — they get the CRM
  /// tabs (Leads / Customers). Mirrors the LEAD_READ grants in the backend.
  /// Customer support is excluded here so it gets its own Service tab set.
  bool get isSalesFunnel =>
      this == Role.admin ||
      this == Role.hoExecutive ||
      this == Role.salesExecutive ||
      this == Role.franchiseManager;

  // --- Batch12: order logistics + escalation + support cases + warranty ext ---

  /// `order:escalate` — customer support flags an in-process order for the
  /// handler's attention.
  /// Schedules installations / picks the technician (install:schedule). Franchise
  /// roles hand the order to a service manager instead (UAT E4).
  bool get canScheduleInstallations =>
      this == Role.admin || this == Role.hoExecutive || this == Role.serviceManager;

  bool get canEscalateOrders => this == Role.admin || this == Role.customerSupport;

  /// `order:assign` — assign a logistics executive / transfer to a service
  /// manager. Mirrors the ORDER_ASSIGN grants (mobile handler roles).
  bool get canAssignOrders =>
      this == Role.admin ||
      this == Role.hoExecutive ||
      this == Role.salesExecutive ||
      this == Role.serviceManager ||
      this == Role.franchiseManager;

  /// `order:deliver` — run the delivery flow (set delivery → dispatch → deliver).
  bool get canDeliverOrders => this == Role.admin || this == Role.logisticsExecutive;

  /// `warranty_ext:sell` — sell extended warranty against a customer's products.
  bool get canSellWarrantyExtension =>
      this == Role.admin ||
      this == Role.salesExecutive ||
      this == Role.customerSupport;

  /// `support_case:manage` — create / assign / update support cases.
  bool get canManageSupportCases => this == Role.admin || this == Role.customerSupport;

  /// Mirrors `MANAGEABLE_ROLES` in backend/app/core/permissions.py, which is now
  /// EMPTY: provisioning users (technicians included) is superadmin-only, so a
  /// service manager sees their bench read-only and cannot register anyone.
  bool get canManageTechnicians => this == Role.admin;

  /// Who may VIEW the technician bench (read stays with the roles that run
  /// it; only provisioning moved to superadmin).
  bool get canViewTechnicians =>
      this == Role.admin ||
      this == Role.franchiseManager ||
      this == Role.serviceManager;
}
