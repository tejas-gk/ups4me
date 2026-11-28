import {
  LayoutDashboard, Users, Building2, Bell, Boxes, CalendarCheck, Package, Percent,
  Settings, Contact, FileText, ShoppingCart, Receipt, Wrench, ClipboardList,
  ShieldCheck, Truck, Warehouse, PackageSearch, Store, TrendingUp, Headset,
  BookMarked, type LucideIcon,
} from "lucide-react";

import type { Role } from "@/lib/types";

export interface NavItem {
  label: string;
  href: string;
  icon: LucideIcon;
  roles: Role[] | "*";
}
export interface NavSection {
  title: string;
  items: NavItem[];
}

// NOTE: `admin` is locked to the Administration section only (users, franchises,
// master data, notifications, settings) — it appears in NO operational/analytics item.
export const NAV: NavSection[] = [
  {
    title: "Overview",
    items: [
      { label: "Dashboard", href: "/", icon: LayoutDashboard, roles: "*" },
      // Finance Analytics is the single analytics page (Reports folded in, batch12).
      { label: "Analytics", href: "/finance", icon: TrendingUp, roles: ["ho_executive", "finance", "franchise_manager"] },
    ],
  },
  {
    title: "Sales",
    items: [
      { label: "Leads", href: "/leads", icon: Contact, roles: ["ho_executive", "franchise_manager", "sales_executive"] },
      { label: "Quotations", href: "/quotations", icon: FileText, roles: ["ho_executive", "franchise_manager", "sales_executive"] },
      { label: "Customers", href: "/customers", icon: Users, roles: ["ho_executive", "finance", "franchise_manager", "sales_executive", "customer_support"] },
      { label: "Orders", href: "/orders", icon: ShoppingCart, roles: ["ho_executive", "finance", "franchise_manager", "sales_executive", "service_manager", "customer_support", "logistics_executive"] },
      { label: "Invoices", href: "/invoices", icon: Receipt, roles: ["ho_executive", "finance", "franchise_manager", "sales_executive", "service_manager", "customer_support"] },
      { label: "Sale Registry", href: "/sale-registry", icon: BookMarked, roles: ["ho_executive", "warehouse_manager", "finance", "sales_executive", "customer_support", "service_manager", "franchise_manager"] },
    ],
  },
  {
    title: "Service",
    items: [
      { label: "Service Requests", href: "/service", icon: Wrench, roles: ["ho_executive", "franchise_manager", "service_manager", "customer_support"] },
      { label: "Support Cases", href: "/support-cases", icon: Headset, roles: ["ho_executive", "franchise_manager", "customer_support"] },
      { label: "Installations", href: "/installations", icon: ClipboardList, roles: ["ho_executive", "franchise_manager", "service_manager"] },
      { label: "Warranties", href: "/warranty", icon: ShieldCheck, roles: ["ho_executive", "finance", "franchise_manager", "service_manager", "customer_support"] },
      { label: "AMC", href: "/amc", icon: CalendarCheck, roles: ["ho_executive", "finance", "franchise_manager", "sales_executive", "customer_support"] },
    ],
  },
  {
    title: "Supply chain",
    items: [
      { label: "Procurement", href: "/procurement", icon: PackageSearch, roles: ["ho_executive", "finance", "warehouse_manager"] },
      { label: "Inventory", href: "/inventory", icon: Warehouse, roles: ["ho_executive", "warehouse_manager", "franchise_manager"] },
      { label: "Dispatch", href: "/dispatch", icon: Truck, roles: ["ho_executive", "warehouse_manager", "franchise_manager"] },
      { label: "Vendors", href: "/vendors", icon: Store, roles: ["admin", "ho_executive", "warehouse_manager"] },
      // Superadmin only — everyone else just picks a warehouse on a PO/dispatch.
      { label: "Warehouses", href: "/warehouses", icon: Warehouse, roles: ["admin"] },
    ],
  },
  {
    title: "Administration",
    items: [
      // Superadmin only — provisioning users is an admin-level job.
      { label: "Users", href: "/admin/users", icon: Users, roles: ["admin"] },
      { label: "Franchises", href: "/admin/franchises", icon: Building2, roles: ["admin", "ho_executive", "finance", "warehouse_manager"] },
      { label: "Product Types", href: "/admin/product-types", icon: Boxes, roles: ["admin", "ho_executive"] },
      { label: "Products", href: "/admin/products", icon: Package, roles: ["admin", "ho_executive", "warehouse_manager"] },
      { label: "AMC Plans", href: "/admin/amc-plans", icon: CalendarCheck, roles: ["admin", "ho_executive"] },
      { label: "Notifications", href: "/admin/notifications", icon: Bell, roles: ["admin"] },
      { label: "Settings", href: "/admin/settings", icon: Percent, roles: ["admin", "ho_executive"] },
    ],
  },
  {
    title: "Account",
    items: [{ label: "Profile & Settings", href: "/profile", icon: Settings, roles: "*" }],
  },
];

export function navForRole(role: Role): NavSection[] {
  return NAV.map((section) => ({
    ...section,
    items: section.items.filter((item) => item.roles === "*" || item.roles.includes(role)),
  })).filter((section) => section.items.length > 0);
}
