"use client";

import { apiBlob, apiFetch, authFetch } from "@/lib/api/client";
import type {
  AmcPlan,
  AppNotification,
  Franchise,
  GstConfig,
  NotificationEvent,
  Page,
  Product,
  ProductType,
  RoutingRule,
  SmtpConfig,
  Template,
  User,
  WhatsAppConfig,
} from "@/lib/types";
import type {
  AmcContract, AmcSummary, AuditEntry, AuditResourceType, Customer, CustomerProduct, CustomerSerial, Demand, DispatchItem,
  DispatchOrder, DispatchSerialSheet, Followup, InstallationJob, InventoryItem, Invoice, Lead,
  FinanceAnalytics, LeadAssignee, MediaItem, Order, OrderMedia, OrderPayment, OrderSerialSheet, PurchaseOrder,
  Quotation, ReportOverview, SaleRegistryCustomerRow, SaleRegistryRow, ServiceCoveragePreview, ServiceInvoicePreview,
  ServiceRequest, ShareResult, SparePartRequest,
  SparePartReturn, StockLevel, StockOverviewRow, UntaggedGroup, Vendor, Warehouse, Warranty,
  SupportCase, WarrantyExtensionRequest, WorkloadBrief,
} from "@/lib/domain";

export interface UserFilters {
  page?: number;
  page_size?: number;
  search?: string;
  role?: string;
  franchise_id?: string;
  is_active?: boolean;
}

function qs(params: object): string {
  const sp = new URLSearchParams();
  for (const [k, v] of Object.entries(params)) {
    if (v !== undefined && v !== null && v !== "") sp.set(k, String(v));
  }
  const s = sp.toString();
  return s ? `?${s}` : "";
}

export const api = {
  auth: {
    login: (email: string, password: string) => authFetch("login", { email, password }),
    logout: () => authFetch("logout"),
    setPassword: (token: string, new_password: string) =>
      authFetch("set-password", { token, new_password }),
    verifyEmail: (token: string) => authFetch<{ message: string }>("verify-email", { token }),
    forgot: (email: string) => authFetch<{ message: string }>("forgot", { email }),
    reset: (token: string, new_password: string) =>
      authFetch<{ message: string }>("reset", { token, new_password }),
  },
  me: {
    get: () => apiFetch<User>("/profile"),
    update: (body: Partial<User>) =>
      apiFetch<User>("/profile", { method: "PATCH", body: JSON.stringify(body) }),
    changePassword: (current_password: string, new_password: string) =>
      apiFetch<{ message: string }>("/profile/change-password", {
        method: "POST",
        body: JSON.stringify({ current_password, new_password }),
      }),
    changeEmail: (new_email: string, current_password: string) =>
      apiFetch<{ message: string }>("/profile/change-email", {
        method: "POST",
        body: JSON.stringify({ new_email, current_password }),
      }),
  },
  users: {
    list: (f: UserFilters = {}) => apiFetch<Page<User>>(`/users${qs(f)}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<User>("/users", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<User>(`/users/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    deactivate: (id: string) =>
      apiFetch<User>(`/users/${id}/deactivate`, { method: "POST" }),
    remove: (id: string) =>
      apiFetch<{ message: string }>(`/users/${id}`, { method: "DELETE" }),
    resendVerification: (id: string) =>
      apiFetch<{ message: string }>(`/users/${id}/resend-verification`, { method: "POST" }),
  },
  franchises: {
    list: () => apiFetch<Page<Franchise>>("/franchises?page_size=200"),
    create: (body: Record<string, unknown>) =>
      apiFetch<Franchise>("/franchises", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<Franchise>(`/franchises/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    remove: (id: string) =>
      apiFetch<{ message: string; wiped: Record<string, number> }>(`/franchises/${id}`, {
        method: "DELETE",
      }),
  },
  notifications: {
    list: (page = 1) => apiFetch<Page<AppNotification>>(`/notifications?page=${page}`),
    unreadCount: () => apiFetch<{ count: number }>("/notifications/unread-count"),
    markRead: (id: string) =>
      apiFetch<{ message: string }>(`/notifications/${id}/read`, { method: "POST" }),
    markAllRead: () =>
      apiFetch<{ message: string }>("/notifications/read-all", { method: "POST" }),
  },
  admin: {
    getGst: () => apiFetch<GstConfig>("/admin/settings/gst"),
    putGst: (body: Record<string, unknown>) =>
      apiFetch<GstConfig>("/admin/settings/gst", {
        method: "PUT",
        body: JSON.stringify(body),
      }),
    getServiceCharge: () =>
      apiFetch<{ service_charge: number }>("/admin/settings/service-charge"),
    putServiceCharge: (body: Record<string, unknown>) =>
      apiFetch<{ service_charge: number }>("/admin/settings/service-charge", {
        method: "PUT",
        body: JSON.stringify(body),
      }),
    getSmtp: () => apiFetch<SmtpConfig>("/admin/settings/smtp"),
    putSmtp: (body: Record<string, unknown>) =>
      apiFetch<SmtpConfig>("/admin/settings/smtp", {
        method: "PUT",
        body: JSON.stringify(body),
      }),
    testSmtp: (to: string) =>
      apiFetch<{ message: string }>("/admin/settings/smtp/test", {
        method: "POST",
        body: JSON.stringify({ to }),
      }),
    getWhatsapp: () => apiFetch<WhatsAppConfig>("/admin/settings/whatsapp"),
    putWhatsapp: (body: Record<string, unknown>) =>
      apiFetch<WhatsAppConfig>("/admin/settings/whatsapp", {
        method: "PUT",
        body: JSON.stringify(body),
      }),
    events: () => apiFetch<NotificationEvent[]>("/admin/notification-events"),
    routes: () => apiFetch<RoutingRule[]>("/admin/notification-routing"),
    restoreRoutes: () =>
      apiFetch<RoutingRule[]>("/admin/notification-routing/restore-defaults", { method: "POST" }),
    restoreConsumerRoutes: () =>
      apiFetch<RoutingRule[]>("/admin/notification-routing/restore-defaults/consumer", { method: "POST" }),
    createRoute: (body: Record<string, unknown>) =>
      apiFetch<RoutingRule>("/admin/notification-routing", {
        method: "POST",
        body: JSON.stringify(body),
      }),
    updateRoute: (id: string, body: Record<string, unknown>) =>
      apiFetch<RoutingRule>(`/admin/notification-routing/${id}`, {
        method: "PATCH",
        body: JSON.stringify(body),
      }),
    deleteRoute: (id: string) =>
      apiFetch<{ message: string }>(`/admin/notification-routing/${id}`, {
        method: "DELETE",
      }),
    templates: () => apiFetch<Template[]>("/admin/notification-templates"),
    createTemplate: (body: Record<string, unknown>) =>
      apiFetch<Template>("/admin/notification-templates", {
        method: "POST",
        body: JSON.stringify(body),
      }),
    updateTemplate: (id: string, body: Record<string, unknown>) =>
      apiFetch<Template>(`/admin/notification-templates/${id}`, {
        method: "PATCH",
        body: JSON.stringify(body),
      }),
    deleteTemplate: (id: string) =>
      apiFetch<{ message: string }>(`/admin/notification-templates/${id}`, {
        method: "DELETE",
      }),
    restoreTemplates: () =>
      apiFetch<Template[]>("/admin/notification-templates/restore-defaults", { method: "POST" }),
    restoreTemplate: (event_key: string, connector: string) =>
      apiFetch<{ message: string }>(
        `/admin/notification-templates/${event_key}/${connector}/restore-default`,
        { method: "POST" },
      ),
  },
  productTypes: {
    list: () => apiFetch<ProductType[]>("/product-types"),
    create: (body: Record<string, unknown>) =>
      apiFetch<ProductType>("/product-types", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<ProductType>(`/product-types/${id}`, {
        method: "PUT",
        body: JSON.stringify(body),
      }),
    remove: (id: string) =>
      apiFetch<{ message: string }>(`/product-types/${id}`, { method: "DELETE" }),
  },
  products: {
    list: (search?: string) =>
      apiFetch<Page<Product>>(
        `/products?page=1&page_size=100${search ? `&search=${encodeURIComponent(search)}` : ""}`,
      ),
    archived: () =>
      apiFetch<Page<Product>>(`/products?page=1&page_size=100&archived_only=true`),
    create: (body: Record<string, unknown>) =>
      apiFetch<Product>("/products", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<Product>(`/products/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    archive: (id: string) =>
      apiFetch<Product>(`/products/${id}/archive`, { method: "POST" }),
  },
  amcPlans: {
    list: () => apiFetch<AmcPlan[]>("/amc-plans"),
    listActive: () => apiFetch<AmcPlan[]>("/amc-plans?active_only=true"),
    create: (body: Record<string, unknown>) =>
      apiFetch<AmcPlan>("/amc-plans", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<AmcPlan>(`/amc-plans/${id}`, { method: "PUT", body: JSON.stringify(body) }),
    remove: (id: string) =>
      apiFetch<{ message: string }>(`/amc-plans/${id}`, { method: "DELETE" }),
  },

  productsFull: {
    list: (f: { page?: number; page_size?: number; search?: string; active_only?: boolean; product_type_id?: string } = {}) =>
      apiFetch<Page<Product>>(`/products${qs(f)}`),
    get: (id: string) => apiFetch<Product>(`/products/${id}`),
  },

  franchiseScope: {
    get: () => apiFetch<{ franchise_ids: string[] }>("/profile/franchise-scope"),
    put: (franchise_ids: string[]) =>
      apiFetch<{ franchise_ids: string[] }>("/profile/franchise-scope", {
        method: "PUT",
        body: JSON.stringify({ franchise_ids }),
      }),
  },

  leads: {
    list: (f: { page?: number; page_size?: number; status?: string; source?: string; search?: string } = {}) =>
      apiFetch<Page<Lead>>(`/leads${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<Lead>(`/leads/${id}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<Lead>("/leads", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<Lead>(`/leads/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    assignees: (franchise_id?: string) =>
      apiFetch<LeadAssignee[]>(`/leads/assignees${qs({ franchise_id })}`),
    assign: (id: string, assigned_to_id: string) =>
      apiFetch<Lead>(`/leads/${id}/assign`, { method: "POST", body: JSON.stringify({ assigned_to_id }) }),
    transition: (id: string, status: string) =>
      apiFetch<Lead>(`/leads/${id}/transition`, { method: "POST", body: JSON.stringify({ status }) }),
    convert: (id: string, body: { quotation_id: string; order_type?: string; billing_address?: string; delivery_address?: string }) =>
      apiFetch<{ order: Order }>(`/leads/${id}/convert`, { method: "POST", body: JSON.stringify(body) }),
    followups: (id: string) => apiFetch<Followup[]>(`/leads/${id}/followups`),
    addFollowup: (id: string, body: { due_on: string; note?: string }) =>
      apiFetch<Followup>(`/leads/${id}/followups`, { method: "POST", body: JSON.stringify(body) }),
    completeFollowup: (fid: string) =>
      apiFetch<Followup>(`/leads/followups/${fid}/complete`, { method: "POST" }),
    rescheduleFollowup: (fid: string, body: { due_on: string; note?: string }) =>
      apiFetch<Followup>(`/leads/followups/${fid}`, { method: "PATCH", body: JSON.stringify(body) }),
  },

  quotations: {
    list: (f: { page?: number; page_size?: number; status?: string; lead_id?: string; search?: string } = {}) =>
      apiFetch<Page<Quotation>>(`/quotations${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<Quotation>(`/quotations/${id}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<Quotation>("/quotations", { method: "POST", body: JSON.stringify(body) }),
    amend: (id: string, body: Record<string, unknown>) =>
      apiFetch<Quotation>(`/quotations/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    revisions: (id: string) => apiFetch<Quotation[]>(`/quotations/${id}/revisions`),
    revert: (id: string) => apiFetch<Quotation>(`/quotations/${id}/revert`, { method: "POST" }),
    transition: (id: string, status: string) =>
      apiFetch<Quotation>(`/quotations/${id}/transition`, { method: "POST", body: JSON.stringify({ status }) }),
    convert: (id: string, body: { order_type?: string; delivery_address?: string }) =>
      apiFetch<Order>(`/quotations/${id}/convert`, { method: "POST", body: JSON.stringify(body) }),
    stock: (franchise_id: string) =>
      apiFetch<Record<string, number>>(`/quotations/stock${qs({ franchise_id })}`),
    pdf: (id: string) => apiBlob(`/quotations/${id}/pdf`),
    link: (id: string) => apiFetch<{ url: string }>(`/quotations/${id}/link`, { method: "POST" }),
    share: (id: string, channels: string[]) =>
      apiFetch<ShareResult>(`/quotations/${id}/share`, { method: "POST", body: JSON.stringify({ channels }) }),
  },

  customers: {
    list: (f: { page?: number; page_size?: number; search?: string } = {}) =>
      apiFetch<Page<Customer>>(`/customers${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<Customer>(`/customers/${id}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<Customer>("/customers", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<Customer>(`/customers/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    serials: (id: string) => apiFetch<CustomerSerial[]>(`/customers/${id}/serials`),
    products: (id: string) => apiFetch<CustomerProduct[]>(`/customers/${id}/products`),
  },

  orders: {
    list: (f: { page?: number; page_size?: number; payment_status?: string; search?: string; customer_id?: string } = {}) =>
      apiFetch<Page<Order>>(`/orders${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<Order>(`/orders/${id}`),
    patch: (id: string, body: Record<string, unknown>) =>
      apiFetch<Order>(`/orders/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    serials: (id: string) => apiFetch<OrderSerialSheet>(`/orders/${id}/serials`),
    setSerials: (id: string, units: unknown[]) =>
      apiFetch<OrderSerialSheet>(`/orders/${id}/serials`, { method: "PUT", body: JSON.stringify({ units }) }),
    payments: (id: string) => apiFetch<OrderPayment[]>(`/orders/${id}/payments`),
    recordPayment: (id: string, body: { payment_type: string; amount: number; paid_on: string }) =>
      apiFetch<Order>(`/orders/${id}/payments`, { method: "POST", body: JSON.stringify(body) }),
    setPaymentStatus: (id: string, payment_status: "unpaid" | "credit") =>
      apiFetch<Order>(`/orders/${id}/payment-status`, { method: "POST", body: JSON.stringify({ payment_status }) }),
    setDelivery: (id: string, body: Record<string, unknown>) =>
      apiFetch<Order>(`/orders/${id}/delivery`, { method: "POST", body: JSON.stringify(body) }),
    dispatch: (id: string) => apiFetch<Order>(`/orders/${id}/dispatch`, { method: "POST" }),
    deliver: (id: string, body: Record<string, unknown>) =>
      apiFetch<Order>(`/orders/${id}/deliver`, { method: "POST", body: JSON.stringify(body) }),
    media: (id: string) => apiFetch<OrderMedia[]>(`/orders/${id}/media`),
    addMedia: (id: string, body: Record<string, unknown>) =>
      apiFetch<OrderMedia>(`/orders/${id}/media`, { method: "POST", body: JSON.stringify(body) }),
    mediaBlob: (id: string, mediaId: string) => apiBlob(`/orders/${id}/media/${mediaId}`),
    scheduleInstall: (id: string, body: Record<string, unknown>) =>
      apiFetch<Order>(`/orders/${id}/schedule-installation`, { method: "POST", body: JSON.stringify(body) }),
    technicians: (id: string) => apiFetch<WorkloadBrief[]>(`/orders/${id}/technicians`),
    serviceManagers: (id: string) => apiFetch<WorkloadBrief[]>(`/orders/${id}/service-managers`),
    assignServiceManager: (id: string, service_manager_id: string | null) =>
      apiFetch<Order>(`/orders/${id}/assign-service-manager`, { method: "POST", body: JSON.stringify({ service_manager_id }) }),
    logisticsExecutives: (id: string) => apiFetch<WorkloadBrief[]>(`/orders/${id}/logistics-executives`),
    assignLogisticsExecutive: (id: string, logistics_executive_id: string | null) =>
      apiFetch<Order>(`/orders/${id}/assign-logistics-executive`, { method: "POST", body: JSON.stringify({ logistics_executive_id }) }),
    escalate: (id: string, note: string) =>
      apiFetch<Order>(`/orders/${id}/escalate`, { method: "POST", body: JSON.stringify({ note }) }),
    resolveEscalation: (id: string) =>
      apiFetch<Order>(`/orders/${id}/resolve-escalation`, { method: "POST" }),
    receiptPdf: (id: string) => apiBlob(`/orders/${id}/delivery-receipt/pdf`),
    receiptLink: (id: string) => apiFetch<{ url: string }>(`/orders/${id}/delivery-receipt/link`, { method: "POST" }),
    receiptShare: (id: string, channels: string[]) =>
      apiFetch<ShareResult>(`/orders/${id}/delivery-receipt/share`, { method: "POST", body: JSON.stringify({ channels }) }),
  },

  invoices: {
    list: (f: { page?: number; page_size?: number; order_id?: string; status?: string; customer_id?: string } = {}) =>
      apiFetch<Page<Invoice>>(`/invoices${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<Invoice>(`/invoices/${id}`),
    setStatus: (id: string, status: string) =>
      apiFetch<Invoice>(`/invoices/${id}`, { method: "PATCH", body: JSON.stringify({ status }) }),
    pdf: (id: string) => apiBlob(`/invoices/${id}/pdf`),
    link: (id: string) => apiFetch<{ url: string }>(`/invoices/${id}/link`, { method: "POST" }),
    share: (id: string, channels: string[]) =>
      apiFetch<ShareResult>(`/invoices/${id}/share`, { method: "POST", body: JSON.stringify({ channels }) }),
  },

  warehouses: {
    list: (f: { page?: number; page_size?: number; search?: string; active_only?: boolean } = {}) =>
      apiFetch<Page<Warehouse>>(`/warehouses${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<Warehouse>(`/warehouses/${id}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<Warehouse>("/warehouses", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<Warehouse>(`/warehouses/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    remove: (id: string) => apiFetch<Warehouse>(`/warehouses/${id}`, { method: "DELETE" }),
  },

  procurement: {
    list: (f: { page?: number; page_size?: number; status?: string } = {}) =>
      apiFetch<Page<PurchaseOrder>>(`/procurement${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<PurchaseOrder>(`/procurement/${id}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<PurchaseOrder>("/procurement", { method: "POST", body: JSON.stringify(body) }),
    approve: (id: string) => apiFetch<PurchaseOrder>(`/procurement/${id}/approve`, { method: "POST" }),
    reject: (id: string) => apiFetch<PurchaseOrder>(`/procurement/${id}/reject`, { method: "POST" }),
    // The vendor is fixed at PO creation; the order step no longer changes it.
    // Optionally sets/adjusts the expected delivery date (YYYY-MM-DD) while ordering.
    order: (id: string, expected_delivery_on?: string | null) =>
      apiFetch<PurchaseOrder>(`/procurement/${id}/order`, {
        method: "POST", body: JSON.stringify(expected_delivery_on ? { expected_delivery_on } : {}),
      }),
    // Editable only while the PO is still awaiting approval (server-enforced).
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<PurchaseOrder>(`/procurement/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    cancel: (id: string) => apiFetch<PurchaseOrder>(`/procurement/${id}/cancel`, { method: "POST" }),
    obtain: (id: string, body: Record<string, unknown>) =>
      apiFetch<PurchaseOrder>(`/procurement/${id}/obtain`, { method: "POST", body: JSON.stringify(body) }),
    warehouseExecutives: () => apiFetch<WorkloadBrief[]>(`/procurement/warehouse-executives`),
    assignExecutive: (id: string, executive_id: string | null) =>
      apiFetch<PurchaseOrder>(`/procurement/${id}/assign-executive`, { method: "POST", body: JSON.stringify({ executive_id }) }),
    addMedia: (id: string, body: Record<string, unknown>) =>
      apiFetch<unknown>(`/procurement/${id}/media`, { method: "POST", body: JSON.stringify(body) }),
    media: (id: string) => apiFetch<MediaItem[]>(`/procurement/${id}/media`),
    mediaBlob: (id: string, mediaId: string) => apiBlob(`/procurement/${id}/media/${mediaId}`),
    pdf: (id: string) => apiBlob(`/procurement/${id}/pdf`),
    link: (id: string) => apiFetch<{ url: string }>(`/procurement/${id}/link`, { method: "POST" }),
  },

  vendors: {
    list: (f: { page?: number; page_size?: number; search?: string; active_only?: boolean; archived_only?: boolean } = {}) =>
      apiFetch<Page<Vendor>>(`/vendors${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<Vendor>(`/vendors/${id}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<Vendor>("/vendors", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<Vendor>(`/vendors/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    archive: (id: string) =>
      apiFetch<Vendor>(`/vendors/${id}/archive`, { method: "POST" }),
  },

  inventory: {
    items: (f: { page?: number; page_size?: number; product_id?: string; status?: string; search?: string; tagged?: boolean } = {}) =>
      apiFetch<Page<InventoryItem>>(`/inventory/items${qs({ page_size: 100, ...f })}`),
    untagged: () => apiFetch<UntaggedGroup[]>("/inventory/untagged"),
    tag: (itemId: string, body: { ups4me_serial: string; vendor_serial?: string }) =>
      apiFetch<InventoryItem>(`/inventory/items/${itemId}/tag`, { method: "POST", body: JSON.stringify(body) }),
    // Per-unit evidence: at most one label + one product photo, both optional.
    itemMedia: (itemId: string) => apiFetch<MediaItem[]>(`/inventory/items/${itemId}/media`),
    addItemMedia: (itemId: string, body: { kind: string; data_base64: string; content_type?: string }) =>
      apiFetch<MediaItem>(`/inventory/items/${itemId}/media`, { method: "POST", body: JSON.stringify(body) }),
    itemMediaBlob: (itemId: string, mediaId: string) =>
      apiBlob(`/inventory/items/${itemId}/media/${mediaId}`),
    markFaulty: (itemId: string, reason: string) =>
      apiFetch<InventoryItem>(`/inventory/items/${itemId}/faulty`, { method: "POST", body: JSON.stringify({ reason }) }),
    stock: (f: { page?: number; page_size?: number; search?: string; low_stock?: number } = {}) =>
      apiFetch<Page<StockLevel>>(`/inventory${qs({ page_size: 100, ...f })}`),
    overview: (search?: string) =>
      apiFetch<StockOverviewRow[]>(`/inventory/overview${search ? `?search=${encodeURIComponent(search)}` : ""}`),
    demand: (threshold?: number) =>
      apiFetch<Demand>(`/inventory/demand${threshold !== undefined ? `?threshold=${threshold}` : ""}`),
    dispatchStock: (franchise_id: string, items: { product_id: string; quantity: number }[]) =>
      apiFetch<StockLevel[]>("/inventory/dispatch", { method: "POST", body: JSON.stringify({ franchise_id, items }) }),
  },

  dispatch: {
    list: (f: { page?: number; page_size?: number; status?: string } = {}) =>
      apiFetch<Page<DispatchOrder>>(`/dispatch${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<DispatchOrder>(`/dispatch/${id}`),
    items: (id: string) => apiFetch<DispatchItem[]>(`/dispatch/${id}/items`),
    request: (body: Record<string, unknown>) =>
      apiFetch<DispatchOrder>("/dispatch/requests", { method: "POST", body: JSON.stringify(body) }),
    direct: (body: Record<string, unknown>) =>
      apiFetch<DispatchOrder>("/dispatch", { method: "POST", body: JSON.stringify(body) }),
    fulfill: (id: string, body: { item_ids?: string[]; auto?: boolean }) =>
      apiFetch<DispatchOrder>(`/dispatch/${id}/fulfill`, { method: "POST", body: JSON.stringify(body) }),
    serials: (id: string) => apiFetch<DispatchSerialSheet>(`/dispatch/${id}/serials`),
    setSerials: (id: string, units: { product_id: string; unit_index: number; ups4me_serial: string | null; vendor_serial: string | null }[]) =>
      apiFetch<DispatchSerialSheet>(`/dispatch/${id}/serials`, { method: "PUT", body: JSON.stringify({ units }) }),
    // Editable only while the request is still awaiting approval (server-enforced).
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<DispatchOrder>(`/dispatch/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    cancel: (id: string) => apiFetch<DispatchOrder>(`/dispatch/${id}/cancel`, { method: "POST" }),
    ship: (id: string, body: Record<string, unknown>) =>
      apiFetch<DispatchOrder>(`/dispatch/${id}/dispatch`, { method: "POST", body: JSON.stringify(body) }),
    receive: (id: string, body: Record<string, unknown>) =>
      apiFetch<DispatchOrder>(`/dispatch/${id}/receive`, { method: "POST", body: JSON.stringify(body) }),
    warehouseExecutives: () => apiFetch<WorkloadBrief[]>(`/dispatch/warehouse-executives`),
    assignExecutive: (id: string, executive_id: string | null) =>
      apiFetch<DispatchOrder>(`/dispatch/${id}/assign-executive`, { method: "POST", body: JSON.stringify({ executive_id }) }),
    franchiseExecutives: (id: string) => apiFetch<WorkloadBrief[]>(`/dispatch/${id}/franchise-executives`),
    assignReceiveExecutive: (id: string, executive_id: string | null) =>
      apiFetch<DispatchOrder>(`/dispatch/${id}/assign-receive-executive`, { method: "POST", body: JSON.stringify({ executive_id }) }),
    addMedia: (id: string, body: Record<string, unknown>) =>
      apiFetch<unknown>(`/dispatch/${id}/media`, { method: "POST", body: JSON.stringify(body) }),
    media: (id: string) => apiFetch<MediaItem[]>(`/dispatch/${id}/media`),
    mediaBlob: (id: string, mediaId: string) => apiBlob(`/dispatch/${id}/media/${mediaId}`),
    pdf: (id: string) => apiBlob(`/dispatch/${id}/pdf`),
    link: (id: string) => apiFetch<{ url: string }>(`/dispatch/${id}/link`, { method: "POST" }),
  },

  services: {
    list: (f: { page?: number; page_size?: number; status?: string; priority?: string; override_status?: string; customer_id?: string } = {}) =>
      apiFetch<Page<ServiceRequest>>(`/services${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<ServiceRequest>(`/services/${id}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<ServiceRequest>("/services", { method: "POST", body: JSON.stringify(body) }),
    serviceCharge: () => apiFetch<{ service_charge: number }>("/services/config/service-charge"),
    coveragePreview: (customerId: string, productIds: string[]) => {
      const sp = new URLSearchParams({ customer_id: customerId });
      for (const pid of productIds) sp.append("product_ids", pid);
      return apiFetch<ServiceCoveragePreview>(`/services/coverage-preview?${sp.toString()}`);
    },
    technicians: () => apiFetch<{ id: string; full_name: string }[]>("/services/technicians"),
    assign: (id: string, body: { technician_id: string; scheduled_at?: string }) =>
      apiFetch<ServiceRequest>(`/services/${id}/assign`, { method: "POST", body: JSON.stringify(body) }),
    transition: (id: string, verb: string) =>
      apiFetch<ServiceRequest>(`/services/${id}/${verb}`, { method: "POST" }),
    invoicePreview: (id: string) => apiFetch<ServiceInvoicePreview>(`/services/${id}/invoice-preview`),
    decideOverride: (id: string, body: { approve: boolean; note?: string }) =>
      apiFetch<ServiceRequest>(`/services/${id}/override-decision`, { method: "POST", body: JSON.stringify(body) }),
    summaryPdf: (id: string) => apiBlob(`/services/${id}/summary/pdf`),
    summaryLink: (id: string) => apiFetch<{ url: string }>(`/services/${id}/summary/link`, { method: "POST" }),
    summaryShare: (id: string, channels: string[]) =>
      apiFetch<ShareResult>(`/services/${id}/summary/share`, { method: "POST", body: JSON.stringify({ channels }) }),
    report: (id: string) => apiFetch<unknown>(`/services/${id}/report`),
    checklist: (id: string) => apiFetch<unknown[]>(`/services/${id}/checklist`),
    media: (id: string) => apiFetch<MediaItem[]>(`/services/${id}/media`),
    mediaBlob: (id: string, mediaId: string) => apiBlob(`/services/${id}/media/${mediaId}`),
  },

  spareParts: {
    requests: (f: { service_request_id?: string; status?: string } = {}) =>
      apiFetch<SparePartRequest[]>(`/spare-parts/requests${qs(f)}`),
    decide: (id: string, body: { approve: boolean; note?: string }) =>
      apiFetch<SparePartRequest>(`/spare-parts/requests/${id}/decision`, { method: "POST", body: JSON.stringify(body) }),
    fulfill: (id: string) => apiFetch<SparePartRequest>(`/spare-parts/requests/${id}/fulfill`, { method: "POST" }),
    returns: (f: { status?: string } = {}) => apiFetch<SparePartReturn[]>(`/spare-parts/returns${qs(f)}`),
    acceptReturn: (id: string) => apiFetch<SparePartReturn>(`/spare-parts/returns/${id}/accept`, { method: "POST" }),
    returnMedia: (returnId: string) => apiFetch<MediaItem[]>(`/spare-parts/returns/${returnId}/media`),
    returnMediaBlob: (returnId: string, mediaId: string) => apiBlob(`/spare-parts/returns/${returnId}/media/${mediaId}`),
    faulty: () => apiFetch<InventoryItem[]>("/spare-parts/faulty"),
    markFixed: (id: string) => apiFetch<InventoryItem>(`/spare-parts/faulty/${id}/fixed`, { method: "POST" }),
    discard: (id: string) => apiFetch<void>(`/spare-parts/faulty/${id}/discard`, { method: "POST" }),
  },

  warranties: {
    list: (f: { page?: number; page_size?: number; customer_id?: string } = {}) =>
      apiFetch<Page<Warranty>>(`/warranties${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<Warranty>(`/warranties/${id}`),
    setCoverage: (id: string, coverage_type: string) =>
      apiFetch<Warranty>(`/warranties/${id}`, { method: "PATCH", body: JSON.stringify({ coverage_type }) }),
    extend: (id: string, additional_months: number) =>
      apiFetch<Warranty>(`/warranties/${id}/extend`, { method: "POST", body: JSON.stringify({ additional_months }) }),
    certificatePdf: (id: string) => apiBlob(`/warranties/${id}/certificate`),
    certificateLink: (id: string) => apiFetch<{ url: string }>(`/warranties/${id}/certificate/link`, { method: "POST" }),
    certificateShare: (id: string, channels: string[]) =>
      apiFetch<ShareResult>(`/warranties/${id}/certificate/share`, { method: "POST", body: JSON.stringify({ channels }) }),
    extensions: (status?: string) =>
      apiFetch<WarrantyExtensionRequest[]>(`/warranties/extensions${qs({ status })}`),
    decideExtension: (id: string, body: { approve: boolean; amount?: number; note?: string }) =>
      apiFetch<WarrantyExtensionRequest>(`/warranties/extensions/${id}/decision`, { method: "POST", body: JSON.stringify(body) }),
    // Customer-scoped extended-warranty sale by customer support / sales.
    sellExtension: (body: { customer_id: string; lines: { warranty_id: string; extra_months: number; cost: number }[]; note?: string }) =>
      apiFetch<WarrantyExtensionRequest>(`/warranties/extensions/customer`, { method: "POST", body: JSON.stringify(body) }),
  },

  supportCases: {
    list: (f: { page?: number; page_size?: number; status?: string; franchise_id?: string; assigned_to_id?: string } = {}) =>
      apiFetch<Page<SupportCase>>(`/support-cases${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<SupportCase>(`/support-cases/${id}`),
    create: (body: Record<string, unknown>) =>
      apiFetch<SupportCase>("/support-cases", { method: "POST", body: JSON.stringify(body) }),
    update: (id: string, body: Record<string, unknown>) =>
      apiFetch<SupportCase>(`/support-cases/${id}`, { method: "PATCH", body: JSON.stringify(body) }),
    assign: (id: string, assigned_to_id: string | null) =>
      apiFetch<SupportCase>(`/support-cases/${id}/assign`, { method: "POST", body: JSON.stringify({ assigned_to_id }) }),
    customerSupport: (franchise_id: string) =>
      apiFetch<WorkloadBrief[]>(`/support-cases/customer-support${qs({ franchise_id })}`),
  },

  amc: {
    list: (f: { page?: number; page_size?: number; status?: string; customer_id?: string; expiring_soon?: boolean } = {}) =>
      apiFetch<Page<AmcContract>>(`/amc${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<AmcContract>(`/amc/${id}`),
    summary: () => apiFetch<AmcSummary>("/amc/summary"),
    create: (body: Record<string, unknown>) =>
      apiFetch<AmcContract>("/amc", { method: "POST", body: JSON.stringify(body) }),
    purchase: (body: Record<string, unknown>) =>
      apiFetch<AmcContract>("/amc/purchase", { method: "POST", body: JSON.stringify(body) }),
    renew: (id: string, body: Record<string, unknown>) =>
      apiFetch<AmcContract>(`/amc/${id}/renew`, { method: "POST", body: JSON.stringify(body) }),
    cancel: (id: string, body?: { reason?: string | null; refund?: "full" | "partial" | "none" | null; refund_amount?: number | null }) =>
      apiFetch<AmcContract>(`/amc/${id}/cancel`, { method: "POST", body: JSON.stringify(body ?? {}) }),
    markPaid: (id: string) => apiFetch<AmcContract>(`/amc/${id}/mark-paid`, { method: "POST" }),
    logVisit: (id: string, body: Record<string, unknown>) =>
      apiFetch<AmcContract>(`/amc/${id}/visits`, { method: "POST", body: JSON.stringify(body) }),
  },


  installations: {
    list: (f: { page?: number; page_size?: number; status?: string; customer_id?: string } = {}) =>
      apiFetch<Page<InstallationJob>>(`/installations${qs({ page_size: 100, ...f })}`),
    get: (id: string) => apiFetch<InstallationJob>(`/installations/${id}`),
    reschedule: (id: string, body: Record<string, unknown>) =>
      apiFetch<InstallationJob>(`/installations/${id}/reschedule`, { method: "POST", body: JSON.stringify(body) }),
    assign: (id: string, technician_id: string) =>
      apiFetch<InstallationJob>(`/installations/${id}/assign`, { method: "POST", body: JSON.stringify({ technician_id }) }),
    technicians: () => apiFetch<{ id: string; full_name: string }[]>("/installations/technicians"),
    report: (id: string) => apiFetch<unknown>(`/installations/${id}/report`),
    checklist: (id: string) => apiFetch<unknown[]>(`/installations/${id}/checklist`),
    media: (id: string) => apiFetch<MediaItem[]>(`/installations/${id}/media`),
    mediaBlob: (id: string, mediaId: string) => apiBlob(`/installations/${id}/media/${mediaId}`),
  },

  reports: {
    overview: (f: { franchise_id?: string; start?: string; end?: string } = {}) =>
      apiFetch<ReportOverview>(`/reports/overview${qs(f)}`),
  },

  finance: {
    analytics: (f: { franchise_id?: string; start?: string; end?: string; source?: string } = {}) =>
      apiFetch<FinanceAnalytics>(`/finance/analytics${qs(f)}`),
    exportAnalytics: (f: { franchise_id?: string; start?: string; end?: string; source?: string } = {}) =>
      apiBlob(`/finance/analytics/export.xlsx${qs(f)}`),
    exportInvoices: (f: { status?: string; kind?: string; franchise_id?: string } = {}) =>
      apiBlob(`/finance/invoices/export.xlsx${qs(f)}`),
    exportOrders: (f: { franchise_id?: string } = {}) =>
      apiBlob(`/finance/orders/export.xlsx${qs(f)}`),
    exportCustomers: (f: { franchise_id?: string } = {}) =>
      apiBlob(`/finance/customers/export.xlsx${qs(f)}`),
  },

  saleRegistry: {
    products: (f: { franchise_id?: string; search?: string } = {}) =>
      apiFetch<SaleRegistryRow[]>(`/sale-registry${qs(f)}`),
    customers: (productId: string, f: { franchise_id?: string; warranty?: string; amc?: string; search?: string } = {}) =>
      apiFetch<SaleRegistryCustomerRow[]>(`/sale-registry/products/${productId}/customers${qs(f)}`),
  },

  audit: {
    list: (f: { resource_type: AuditResourceType; resource_id: string }) =>
      apiFetch<AuditEntry[]>(`/audit${qs(f)}`),
  },
};
