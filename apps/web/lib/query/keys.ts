import type { UserFilters } from "@/lib/api/endpoints";

type F = Record<string, unknown>;

export const qk = {
  me: ["me"] as const,
  users: (f?: UserFilters) => ["users", f ?? {}] as const,
  franchises: ["franchises"] as const,
  franchiseScope: ["franchise-scope"] as const,
  notifications: (page?: number) => ["notifications", page ?? 1] as const,
  unread: ["notifications", "unread"] as const,
  smtp: ["admin", "smtp"] as const,
  whatsapp: ["admin", "whatsapp"] as const,
  events: ["admin", "events"] as const,
  routes: ["admin", "routes"] as const,
  templates: ["admin", "templates"] as const,
  gst: ["admin", "gst"] as const,
  serviceCharge: ["admin", "service-charge"] as const,
  productTypes: ["admin", "product-types"] as const,
  products: (search?: string) => ["admin", "products", search ?? ""] as const,
  productsFull: (f?: F) => ["products", f ?? {}] as const,
  amcPlans: ["admin", "amc-plans"] as const,

  // Domains
  leads: (f?: F) => ["leads", f ?? {}] as const,
  lead: (id: string) => ["lead", id] as const,
  leadAssignees: (fid?: string) => ["lead-assignees", fid ?? ""] as const,
  leadFollowups: (id: string) => ["lead-followups", id] as const,
  leadQuotations: (id: string) => ["lead-quotations", id] as const,

  quotations: (f?: F) => ["quotations", f ?? {}] as const,
  quotation: (id: string) => ["quotation", id] as const,
  quotationRevisions: (id: string) => ["quotation-revisions", id] as const,
  quoteStock: (fid: string) => ["quote-stock", fid] as const,

  customers: (f?: F) => ["customers", f ?? {}] as const,
  customer: (id: string) => ["customer", id] as const,
  customerSerials: (id: string) => ["customer-serials", id] as const,
  customerProducts: (id: string) => ["customer-products", id] as const,

  orders: (f?: F) => ["orders", f ?? {}] as const,
  order: (id: string) => ["order", id] as const,
  orderSerials: (id: string) => ["order-serials", id] as const,
  orderPayments: (id: string) => ["order-payments", id] as const,
  orderMedia: (id: string) => ["order-media", id] as const,

  invoices: (f?: F) => ["invoices", f ?? {}] as const,
  invoice: (id: string) => ["invoice", id] as const,

  procurement: (f?: F) => ["procurement", f ?? {}] as const,
  purchaseOrder: (id: string) => ["purchase-order", id] as const,

  warehouses: (f: Record<string, unknown> = {}) => ["warehouses", f] as const,
  vendors: (f?: F) => ["vendors", f ?? {}] as const,
  vendor: (id: string) => ["vendor", id] as const,

  inventoryItems: (f?: F) => ["inventory-items", f ?? {}] as const,
  untagged: ["inventory-untagged"] as const,
  stock: (f?: F) => ["stock", f ?? {}] as const,
  demand: ["inventory-demand"] as const,

  dispatches: (f?: F) => ["dispatches", f ?? {}] as const,
  dispatch: (id: string) => ["dispatch", id] as const,
  dispatchItems: (id: string) => ["dispatch-items", id] as const,

  services: (f?: F) => ["services", f ?? {}] as const,
  service: (id: string) => ["service", id] as const,
  serviceInvoicePreview: (id: string) => ["service-invoice-preview", id] as const,
  serviceChargeConfig: ["service-charge-config"] as const,
  sparePartRequests: (f?: F) => ["spare-part-requests", f ?? {}] as const,
  sparePartReturns: (f?: F) => ["spare-part-returns", f ?? {}] as const,
  faulty: ["faulty"] as const,

  warranties: (f?: F) => ["warranties", f ?? {}] as const,
  warranty: (id: string) => ["warranty", id] as const,
  warrantyExtensions: (status?: string) => ["warranty-extensions", status ?? ""] as const,

  supportCases: (f?: F) => ["support-cases", f ?? {}] as const,
  supportCase: (id: string) => ["support-case", id] as const,

  amc: (f?: F) => ["amc", f ?? {}] as const,
  amcContract: (id: string) => ["amc-contract", id] as const,
  amcSummary: ["amc-summary"] as const,

  installations: (f?: F) => ["installations", f ?? {}] as const,
  installation: (id: string) => ["installation", id] as const,

  report: (f?: F) => ["report-overview", f ?? {}] as const,
  financeAnalytics: (f?: F) => ["finance-analytics", f ?? {}] as const,

  saleRegistry: (f?: F) => ["sale-registry", f ?? {}] as const,
  saleRegistryCustomers: (pid: string, f?: F) => ["sale-registry-customers", pid, f ?? {}] as const,

  audit: (type: string, id: string) => ["audit", type, id] as const,
};
