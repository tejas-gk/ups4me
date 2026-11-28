import type { Role } from "@/lib/types";

/**
 * Client-side mirror of the backend RBAC (`backend/app/core/permissions.py`).
 * The backend remains the enforcement truth; this only drives nav visibility and
 * action gating so the UI never offers something the API will reject. Keep this
 * in exact sync with `ROLE_PERMISSIONS` there.
 */
export type Perm =
  | "user:create" | "user:read" | "user:update" | "user:deactivate" | "user:delete"
  | "franchise:manage" | "franchise:read"
  | "notification_config:manage"
  | "customer:read" | "customer:manage"
  | "install:read" | "install:update" | "install:assign" | "install:schedule"
  | "lead:read" | "lead:manage" | "lead:assign"
  | "product:read" | "product:manage" | "product_type:manage"
  | "settings:manage"
  | "quote:read" | "quote:manage" | "quote:approve"
  | "order:read" | "order:manage" | "order:payment" | "order:serialize"
  | "order:assign" | "order:deliver" | "order:escalate"
  | "service:read" | "service:update" | "service:assign"
  | "support_case:read" | "support_case:manage"
  | "invoice:read" | "invoice:manage"
  | "amc:read" | "amc:manage" | "amc_plan:manage" | "amc:sell"
  | "warranty:manage" | "warranty:approve" | "warranty_ext:sell"
  | "report:read" | "sale_registry:read"
  | "procurement:read" | "procurement:raise" | "procurement:approve"
  | "procurement:fulfill" | "procurement:obtain"
  | "inventory:read" | "inventory:manage"
  | "vendor:read" | "vendor:manage"
  | "warehouse:read" | "warehouse:manage"
  | "dispatch:read" | "dispatch:manage" | "dispatch:receive" | "dispatch:request"
  | "spare_part:request" | "spare_part:approve"
  | "faulty:manage";

// Admin is locked to the Administration surface only (users, franchises, master data,
// notification config, settings) — no operational or analytics access.
const ADMIN: Perm[] = [
  "user:create", "user:read", "user:update", "user:deactivate", "user:delete",
  "franchise:manage", "franchise:read",
  "notification_config:manage",
  "product:read", "product:manage", "product_type:manage",
  "amc:read", "amc_plan:manage",
  "vendor:read", "vendor:manage",
  "warehouse:read", "warehouse:manage",
  "settings:manage",
];

const HO_EXECUTIVE: Perm[] = [
  "user:read", "franchise:read",
  "customer:read", "customer:manage",
  "install:read", "install:assign", "install:schedule",
  "lead:read", "lead:manage", "lead:assign",
  "product:read", "product:manage", "product_type:manage", "settings:manage",
  "quote:read", "quote:manage", "quote:approve",
  "order:read", "order:manage", "order:payment", "order:serialize", "order:assign",
  "service:read", "service:assign", "support_case:read",
  "invoice:read", "invoice:manage",
  "amc:read", "amc:manage", "amc_plan:manage", "amc:sell",
  "warranty:manage", "warranty:approve",
  "report:read", "sale_registry:read", "procurement:read", "procurement:approve",
  "vendor:read", "vendor:manage",
  "warehouse:read",
  "inventory:read", "dispatch:read",
];

const FINANCE: Perm[] = [
  "franchise:read",
  "customer:read",
  "quote:read", "quote:approve",
  "order:read", "order:payment",
  "invoice:read", "invoice:manage",
  "warranty:approve", "amc:read", "report:read", "sale_registry:read",
  "procurement:read", "procurement:approve",
];

const WAREHOUSE_MANAGER: Perm[] = [
  "user:read", 
  "franchise:read", "install:read",
  "product:read", "product:manage", "order:read",
  "procurement:read", "procurement:raise", "procurement:fulfill",
  "inventory:read", "inventory:manage",
  "vendor:read", "vendor:manage",
  "warehouse:read",
  "dispatch:read", "dispatch:manage", "warranty:manage", "faulty:manage",
  "sale_registry:read",
];

const WAREHOUSE_EXECUTIVE: Perm[] = [
  "franchise:read", "product:read", "order:read",
  "procurement:read", "procurement:obtain",
  "inventory:read", "inventory:manage",
  "dispatch:read", "dispatch:manage", "sale_registry:read",
];

const FRANCHISE_MANAGER: Perm[] = [
  "user:read", 
  "franchise:read",
  "customer:read", "customer:manage",
  "install:read",
  "lead:read", "lead:manage", "lead:assign",
  "product:read",
  "quote:read", "quote:manage", "quote:approve",
  "order:read", "order:manage", "order:payment", "order:serialize", "order:assign",
  "service:read", "service:assign", "support_case:read",
  "invoice:read", "invoice:manage",
  "amc:read", "amc:manage", "amc:sell",
  "warranty:manage", "warranty:approve",
  "report:read",
  "inventory:read", "dispatch:read", "dispatch:request", "dispatch:receive", "faulty:manage",
  "sale_registry:read",
];

const FRANCHISE_EXECUTIVE: Perm[] = [
  "franchise:read", "product:read",
  "inventory:read", "inventory:manage",
  "dispatch:read", "dispatch:receive", "sale_registry:read",
];

const SHOP_EXECUTIVE: Perm[] = [
  "franchise:read", "product:read",
  "inventory:read", "inventory:manage",
  "dispatch:read", "dispatch:receive", "sale_registry:read",
];

const LOGISTICS_EXECUTIVE: Perm[] = [
  "franchise:read", "customer:read", "product:read",
  "order:read", "order:deliver", "invoice:read", "sale_registry:read",
];

const SALES_EXECUTIVE: Perm[] = [
  "customer:read", "customer:manage", "install:read",
  "lead:read", "lead:manage",
  "product:read", "quote:read", "quote:manage",
  "order:read", "order:serialize", "order:payment", "order:assign",
  "service:read", "invoice:read",
  "amc:read", "amc:manage", "warranty_ext:sell", "sale_registry:read",
];

const SERVICE_MANAGER: Perm[] = [
  "user:read", 
  "customer:read", "product:read",
  "install:read", "install:assign", "install:schedule",
  "service:read", "service:assign", "service:update",
  "order:read", "order:manage", "order:payment", "order:serialize", "order:assign",
  "invoice:read", "spare_part:approve", "sale_registry:read",
];

const CUSTOMER_SUPPORT: Perm[] = [
  "customer:read",
  "install:read",
  "product:read",
  "order:read", "order:escalate",
  "service:read", "service:assign", "service:update",
  "support_case:read", "support_case:manage",
  "invoice:read",
  "amc:read", "amc:manage", "amc:sell",
  "warranty:manage", "warranty_ext:sell",
  "sale_registry:read",
];

const TECHNICIAN: Perm[] = [
  "customer:read", "product:read",
  "install:read", "install:update",
  "service:read", "service:update", "spare_part:request",
  "invoice:read", "amc:read", "amc:sell",
];

const ROLE_PERMS: Record<Role, ReadonlySet<Perm>> = {
  admin: new Set(ADMIN),
  ho_executive: new Set(HO_EXECUTIVE),
  finance: new Set(FINANCE),
  warehouse_manager: new Set(WAREHOUSE_MANAGER),
  warehouse_executive: new Set(WAREHOUSE_EXECUTIVE),
  franchise_manager: new Set(FRANCHISE_MANAGER),
  franchise_executive: new Set(FRANCHISE_EXECUTIVE),
  shop_executive: new Set(SHOP_EXECUTIVE),
  logistics_executive: new Set(LOGISTICS_EXECUTIVE),
  sales_executive: new Set(SALES_EXECUTIVE),
  service_manager: new Set(SERVICE_MANAGER),
  customer_support: new Set(CUSTOMER_SUPPORT),
  technician: new Set(TECHNICIAN),
};

/** Picking the technician for a service request is the service team's call —
 *  franchise managers hand work to a service manager instead (UAT E4). Mirrors
 *  the backend check in service_request_service.assign_request. */
export function canAssignServiceTechnician(role: Role | undefined): boolean {
  return can(role, "service:assign") && role !== "franchise_manager";
}

/** True when the role holds the permission. Mirrors backend `has_permission`. */
export function can(role: Role | undefined, perm: Perm): boolean {
  if (!role) return false;
  return ROLE_PERMS[role]?.has(perm) ?? false;
}

/** True when the role holds ANY of the permissions. */
export function canAny(role: Role | undefined, perms: Perm[]): boolean {
  return perms.some((p) => can(role, p));
}

/** Head-office roles have no franchise and see across all franchises. */
export const HO_ROLE_SET: ReadonlySet<Role> = new Set<Role>([
  "admin", "ho_executive", "finance", "warehouse_manager", "warehouse_executive",
]);

export function isHoRole(role: Role | undefined): boolean {
  return role ? HO_ROLE_SET.has(role) : false;
}

// Mirrors the backend `_assert_order_mutable` exemptions: after an order is transferred
// to a service manager, these roles keep control (the assigned SM is handled separately).
// Deliberately admin/ho_executive/franchise_manager only — NOT finance/warehouse.
const TRANSFER_EXEMPT_ROLES: ReadonlySet<Role> = new Set<Role>([
  "admin", "ho_executive", "franchise_manager",
]);
export function keepsControlAfterTransfer(role: Role | undefined): boolean {
  return role ? TRANSFER_EXEMPT_ROLES.has(role) : false;
}

// --- Delegated user management -------------------------------------------------
// Mirrors backend `MANAGEABLE_ROLES` (app/core/permissions.py). Which roles each
// role may CRUD in the user admin — the backend is still the enforcement truth;
// this drives the role dropdown and the per-row action gating.
// Mirrors backend `MANAGEABLE_ROLES` (now empty). User provisioning is a
// SUPERADMIN-only job, so no other role manages anyone.
const MANAGEABLE_ROLES: Partial<Record<Role, readonly Role[]>> = {};


const ALL_ROLES = Object.keys(ROLE_PERMS) as Role[];

/** Roles this role may create/update/deactivate/delete. Admin manages every role. */
export function manageableRoles(role: Role | undefined): Role[] {
  if (!role) return [];
  if (role === "admin") return ALL_ROLES;
  return [...(MANAGEABLE_ROLES[role] ?? [])];
}

export function canManageRole(actor: Role | undefined, target: Role | undefined): boolean {
  if (!actor || !target) return false;
  return manageableRoles(actor).includes(target);
}

/** A non-admin role with a restricted user-management slice. */
export function isDelegatedUserManager(role: Role | undefined): boolean {
  return !!role && role !== "admin" && role in MANAGEABLE_ROLES;
}

/** True when this role can reach the user admin at all. */
export function canManageUsers(role: Role | undefined): boolean {
  return manageableRoles(role).length > 0;
}
