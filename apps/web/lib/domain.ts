// Domain entity types for the full CRM/ERP surface. Field names mirror the
// FastAPI response schemas 1:1 (snake_case). Kept separate from lib/types.ts
// (core + admin masters) to stay organized.

export interface CustomerBrief {
  id: string;
  name: string;
  phone: string | null;
  email?: string | null;
}

// ---- Document sharing (send a document to the customer) ----
export interface ShareChannelResult {
  channel: string;
  ok: boolean;
  detail: string | null;
}
export interface ShareResult {
  results: ShareChannelResult[];
}

// ---- Leads ----
export type LeadStatus =
  | "new" | "contacted" | "requirement_collected" | "qualified"
  | "quotation_sent" | "negotiation" | "won" | "lost";
export type LeadSource =
  | "direct_call" | "reference" | "digital_ad" | "dealer" | "existing_customer"
  | "social_media" | "website_form" | "whatsapp" | "email" | "sms" | "walk_in";
export type ApplicationType = "home" | "industrial" | "commercial" | "office" | "amc" | "other";

export interface LeadRequirement {
  product_type_id: string;
  product_type_name?: string;
  quantity: number;
  values: Record<string, unknown>;
}

export interface Lead {
  id: string;
  lead_number: string;
  customer_name: string;
  status: LeadStatus;
  franchise_id: string;
  phone: string | null;
  city: string | null;
  taluk: string | null;
  address: string | null;
  pincode: string | null;
  email: string | null;
  source: LeadSource | null;
  application_type: ApplicationType | null;
  franchise_name: string | null;
  requirements: LeadRequirement[];
  assigned_to_id: string | null;
  assigned_to_name: string | null;
  next_follow_up: string | null;
  /** From the order this lead converted into. */
  expected_delivery_on: string | null;
  inquiry_date: string | null;
  notes: string | null;
  converted_customer_id: string | null;
  created_at: string;
}

export interface LeadAssignee {
  id: string;
  full_name: string;
  role: string;
  active_lead_count: number;
}

export interface Followup {
  id: string;
  lead_id: string;
  due_on: string;
  note: string | null;
  status: "open" | "done";
  completed_at: string | null;
}

// ---- Quotations ----
export type QuotationStatus =
  | "draft" | "submitted" | "approved" | "rejected" | "sent" | "converted" | "expired";

export interface QuotationLine {
  product_id: string | null;
  description: string;
  unit_price: number;
  quantity: number;
  discount_percent: number;
  gst_percent: number;
  line_total: number;
}

export interface Quotation {
  id: string;
  quote_number: string;
  customer_name: string;
  status: QuotationStatus;
  lead_id: string | null;
  order_id: string | null;
  order_number: string | null;
  customer_id: string | null;
  franchise_id: string;
  franchise_name: string | null;
  subtotal: number;
  discount_total: number;
  gst_total: number;
  total: number;
  notes: string | null;
  delivery_within_days: number | null;
  /** Derived: raised-on + delivery_within_days. */
  expected_delivery_on: string | null;
  revision_number: number;
  is_current: boolean;
  root_id: string | null;
  previous_id: string | null;
  lines: QuotationLine[];
  created_at: string;
}

// ---- Customers ----
export interface Customer {
  id: string;
  code: string | null;
  name: string;
  phone: string | null;
  email: string | null;
  site_address: string | null;
  billing_address: string | null;
  notes: string | null;
  gstin: string | null;
  state: string | null;
  state_code: string | null;
  franchise_name: string | null;
  created_at: string;
}

export interface CustomerSerial {
  order_id: string;
  product_id: string | null;
  product_name: string;
  unit_index: number;
  ups4me_serial: string | null;
  vendor_serial: string | null;
}

export interface CustomerProduct {
  product_id: string | null;
  product_name: string;
  quantity: number;
  ups4me_serials: string[];
  vendor_serials: string[];
  invoice_number: string | null;
  order_number: string | null;
  issued_at: string | null;
}

// ---- Orders ----
export type OrderType = "cash" | "credit";
export type PaymentStatus = "unpaid" | "credit" | "paid";
export type DispatchStatus = "pending" | "dispatched" | "in_transit" | "delivered";
export type InstallStatus = "not_required" | "pending" | "scheduled" | "completed";

export interface Order {
  id: string;
  order_number: string;
  customer_id: string;
  customer_name: string;
  order_type: OrderType;
  total_amount: number;
  amount_paid: number;
  payment_status: PaymentStatus;
  dispatch_status: DispatchStatus;
  installation_status: InstallStatus;
  installation_job_id: string | null;
  quotation_id: string | null;
  assigned_service_manager_id: string | null;
  assigned_service_manager_name: string | null;
  delivery_type: "self" | "third_party" | "company_dispatched" | null;
  courier_name: string | null;
  transporter_name: string | null;
  transport_number: string | null;
  shipping_address: string | null;
  expected_delivery_on: string | null;
  dispatched_on: string | null;
  delivered_on: string | null;
  delivery_committed_on: string | null;
  received_by: string | null;
  damage_shortage_report: string | null;
  customer_remarks: string | null;
  notes: string | null;
  // Ownership & transfer (backend hierarchy fields).
  owner_id: string | null;
  owner_name: string | null;
  transferred: boolean;
  handled_by: string | null;
  // Logistics-executive delivery assignee + escalation (batch12).
  assigned_logistics_executive_id: string | null;
  assigned_logistics_executive_name: string | null;
  escalated: boolean;
  escalated_at: string | null;
  escalation_note: string | null;
  franchise_name: string | null;
  last_action: string | null;
  last_action_by: string | null;
  last_action_at: string | null;
  created_at: string;
}

export interface OrderPayment {
  id: string;
  order_id: string;
  paid_on: string;
  payment_type: "partial" | "full";
  amount: number;
  created_at: string;
}

export interface OrderSerialUnit {
  unit_index: number;
  ups4me_serial: string | null;
  vendor_serial: string | null;
  auto: boolean;
}
export interface StockSerialOption {
  ups4me_serial: string | null;
  vendor_serial: string | null;
}
export interface OrderSerialLine {
  product_id: string | null;
  product_name: string;
  is_own_brand: boolean;
  quantity: number;
  // Prices come from the approved quotation (never the ledger).
  unit_price: number;
  discount_percent: number;
  gst_percent: number;
  line_total: number;
  available_tagged: StockSerialOption[];
  untagged_available: number;
  units: OrderSerialUnit[];
}
export interface OrderSerialSheet {
  invoiced: boolean;
  locked: boolean;
  complete: boolean;
  lines: OrderSerialLine[];
}

// Dispatch product/serial/lock sheet (mirrors the order Products box, HO-stock sourced).
export interface DispatchSerialUnit {
  unit_index: number;
  ups4me_serial: string | null;
  vendor_serial: string | null;
  auto: boolean;
}
export interface DispatchSerialLine {
  product_id: string | null;
  product_name: string;
  requested_qty: number;
  available_tagged: StockSerialOption[];
  untagged_available: number;
  units: DispatchSerialUnit[];
}
export interface DispatchSerialSheet {
  locked: boolean;
  complete: boolean;
  lines: DispatchSerialLine[];
}

export interface OrderMedia {
  id: string;
  kind: "cargo_photo" | "ack_signature" | "pod_photo" | "receiver_signature";
  content_type: string;
  caption: string | null;
  created_at: string;
}

export interface WorkloadBrief {
  id: string;
  full_name: string;
  role: string;
  workload: number;
}

// ---- Invoices ----
export type InvoiceStatus = "issued" | "paid" | "cancelled";
export interface InvoiceLine {
  product_id: string | null;
  description: string;
  hsn_code: string | null;
  ups4me_serials: string[];
  unit_price: number;
  quantity: number;
  discount_percent: number;
  gst_percent: number;
  line_total: number;
}
export interface Invoice {
  id: string;
  invoice_number: string;
  kind: "sale" | "warranty" | "amc" | "service";
  order_id: string | null;
  /** From the linked order. */
  expected_delivery_on: string | null;
  customer_name: string;
  franchise_name: string | null;
  customer_gstin: string | null;
  status: InvoiceStatus;
  subtotal: number;
  discount_total: number;
  gst_total: number;
  cgst: number;
  sgst: number;
  igst: number;
  total: number;
  customer_address: string | null;
  ship_to_address: string | null;
  customer_state: string | null;
  place_of_supply: string | null;
  reverse_charge: boolean;
  issued_at: string;
  lines: InvoiceLine[];
}

// ---- Procurement ----
export type PurchaseOrderStatus =
  | "requested" | "approved" | "ordered" | "partially_received" | "received" | "rejected" | "cancelled";
/** A money/percent value from a backend `Decimal` column — arrives as a JSON
 *  STRING. Use `money()` to render and `num()` before any arithmetic. */
export type ApiDecimal = number | string;

export interface PurchaseOrderLine {
  id: string;
  product_id: string | null;
  description: string;
  quantity: number;
  unit_cost: ApiDecimal;
  gst_percent: ApiDecimal | null;
  line_total: ApiDecimal;
  /** Units inwarded so far (partial receiving); complete at === quantity. */
  received_qty: number;
}
export interface PurchaseOrder {
  id: string;
  po_number: string;
  franchise_id: string | null;
  status: PurchaseOrderStatus;
  total_amount: ApiDecimal;
  source_address: string | null;
  delivery_address: string | null;
  notes: string | null;
  vendor: { id: string; name: string } | null;
  /** Destination warehouse (reference data only); its address is stamped on
   *  `delivery_address` at save time. */
  warehouse_id: string | null;
  warehouse: WarehouseBrief | null;
  lines: PurchaseOrderLine[];
  // Warehouse-executive assignee (obtain step, batch12).
  assigned_executive_id: string | null;
  assigned_executive_name: string | null;
  /** ISO date (YYYY-MM-DD) the vendor is expected to deliver. */
  expected_delivery_on: string | null;
  received_at: string | null;
  created_at: string;
}

// ---- Vendors ----
export interface Vendor {
  id: string;
  code: string;
  name: string;
  contact_person: string | null;
  phone: string | null;
  email: string | null;
  address: string | null;
  gstin: string | null;
  pan: string | null;
  is_active: boolean;
  archived_at: string | null;
}

// ---- Inventory ----
export type InventoryStatus =
  | "in_stock" | "reserved" | "in_transit" | "allocated" | "sold" | "returned" | "faulty";
export interface InventoryItem {
  id: string;
  product_id: string | null;
  product_name: string;
  ups4me_serial: string | null;
  vendor_serial: string | null;
  owner_franchise_id: string | null;
  status: InventoryStatus;
  vendor_warranty_months: number | null;
}
export interface StockLevel {
  id: string;
  franchise_id: string;
  product_id: string;
  quantity: number;
  product: { id: string; code: string; name: string };
}
export interface UntaggedGroup {
  product_id: string | null;
  product_name: string;
  count: number;
}
export interface Demand {
  central_low: { product_id: string; product_name: string; central_stock: number }[];
  franchise_low: {
    franchise_id: string; franchise_name: string;
    product_id: string; product_name: string; on_hand: number;
  }[];
}

export interface StockOverviewRow {
  product_id: string | null;
  product_name: string;
  product_code: string | null;
  tagged: number;
  untagged: number;
  faulty: number;
  total: number;
}

// ---- Dispatch ----
export type DispatchOrderStatus = "requested" | "approved" | "dispatched" | "received" | "cancelled";
export interface DispatchLine {
  product_id: string | null;
  product_name: string;
  requested_qty: number;
  fulfilled_qty: number;
}
export interface DispatchOrder {
  id: string;
  dispatch_number: string;
  franchise_id: string;
  status: DispatchOrderStatus;
  courier_name: string | null;
  transporter_name: string | null;
  transport_number: string | null;
  expected_delivery: string | null;
  dispatched_at: string | null;
  received_at: string | null;
  received_by: string | null;
  // Executive assignees: warehouse ships, franchise receives (batch12).
  assigned_executive_id: string | null;
  assigned_executive_name: string | null;
  receive_executive_id: string | null;
  receive_executive_name: string | null;
  franchise_name: string | null;
  /** Warehouse-initiated (direct) dispatch — born approved, no approval step. */
  direct: boolean;
  /** Source warehouse the goods ship from (reference data only). */
  warehouse_id: string | null;
  warehouse: WarehouseBrief | null;
  lines: DispatchLine[];
  created_at: string;
}
export interface DispatchItem {
  id: string;
  product_id: string | null;
  product_name: string;
  ups4me_serial: string | null;
  vendor_serial: string | null;
  status: string;
}

// ---- Service ----
export type ServiceStatus =
  | "open" | "assigned" | "inspection_pending" | "waiting_approval"
  | "parts_pending" | "in_progress" | "completed" | "closed" | "cancelled";
export type ServiceType = "repair" | "warranty_claim" | "spare_part" | "inspection" | "other";
export type ServicePriority = "low" | "medium" | "high" | "urgent";
export interface ServiceItem {
  product_id: string | null;
  description: string;
  quantity: number;
}
export interface ServiceRequest {
  id: string;
  service_number: string;
  status: ServiceStatus;
  service_type: ServiceType;
  request_source: string;
  priority: ServicePriority;
  customer: CustomerBrief;
  franchise_name: string | null;
  order_id: string | null;
  coverage_type: "none" | "warranty" | "amc";
  // onsite | offsite when warranty-covered (technician visit vs unit brought in).
  warranty_coverage?: "onsite" | "offsite" | null;
  items: ServiceItem[];
  service_address: string | null;
  contact_name: string | null;
  contact_phone: string | null;
  invoice_id: string | null;
  invoice_number: string | null;
  override_status: string;
  override_amount: number | null;
  service_category: string | null;
  complaint: string | null;
  technician: { id: string; full_name: string } | null;
  technician_id: string | null;
  scheduled_at: string | null;
  service_charge: number | null;
  parts_cost: number | null;
  rating: number | null;
  resolution: string | null;
  created_at: string;
}
export interface ServiceCoveragePreview {
  coverage_type: "none" | "warranty" | "amc";
  warranty_coverage: "onsite" | "offsite" | null;
  service_charge: number;
}
export interface ServiceInvoicePreview {
  coverage_type: string;
  service_charge: number;
  parts_cost: number;
  lines: { description: string; amount: number }[];
  subtotal: number;
  override_amount: number | null;
  override_status: string;
  invoice_id: string | null;
}

// ---- Spare parts ----
export type SparePartStatus = "pending" | "approved" | "fulfilled" | "rejected" | "cancelled";
export interface SparePartItem {
  id: string;
  product_id: string | null;
  product_name: string;
  quantity: number;
  unit_price: number;
}
export interface SparePartRequest {
  id: string;
  service_request_id: string;
  franchise_id: string;
  status: SparePartStatus;
  note: string | null;
  decision_note: string | null;
  items: SparePartItem[];
  created_at: string;
}
export interface SparePartReturn {
  id: string;
  service_request_id: string | null;
  franchise_id: string;
  product_id: string | null;
  name: string;
  description: string | null;
  serial: string | null;
  fault: string;
  status: "pending" | "accepted";
  created_at: string;
}

// ---- Warranties ----
export interface Warranty {
  id: string;
  months: number;
  extended_months: number;
  total_months: number;
  vendor_warranty_months: number | null;
  coverage_type: "onsite" | "offsite";
  product_name: string | null;
  ups4me_serial: string | null;
  customer_name: string | null;
  start_date: string | null;
  end_date: string | null;
  status: string;
  registered_at: string | null;
}
export interface WarrantyExtensionLine {
  warranty_id: string;
  extra_months: number;
  cost: number;
}
export interface WarrantyExtensionRequest {
  id: string;
  installation_job_id: string | null;
  customer_id: string | null;
  customer_name: string | null;
  warranty_ids: string[];
  product_names: string[];
  total_months: number | null;
  // Customer-scoped sale: per-line months + cost (batch12).
  lines: WarrantyExtensionLine[];
  proposed_amount: number | null;
  note: string | null;
  status: "pending" | "approved" | "rejected";
  amount: number | null;
  invoice_id: string | null;
  decision_note: string | null;
  created_at: string;
}

// ---- Support cases (customer-support tickets, HO → franchise transferable) ----
export type SupportCaseStatus = "open" | "in_progress" | "resolved";
export interface SupportCase {
  id: string;
  case_number: string;
  franchise_id: string;
  franchise_name: string | null;
  customer_id: string | null;
  customer_name: string | null;
  display_customer_name: string | null;
  customer_phone: string | null;
  subject: string;
  details: string;
  ref_order_id: string | null;
  ref_service_request_id: string | null;
  status: SupportCaseStatus;
  assigned_to_id: string | null;
  assigned_to_name: string | null;
  created_by_id: string | null;
  resolution_note: string | null;
  created_at: string;
}

// ---- AMC ----
export type AmcStatus = "active" | "expired" | "renewed" | "cancelled";
export interface AmcVisit {
  id: string;
  visited_on: string | null;
  summary: string | null;
  service_request_id: string | null;
  technician_id: string | null;
}
export interface AmcPlanBrief {
  id: string;
  name: string;
  months: number;
  visits_included: number;
  cost: number;
}

/** A stored proof/acknowledgement (photo or signature) — metadata only; fetch
 *  the bytes via the matching `*.mediaBlob` endpoint. */
export interface MediaItem {
  id: string;
  kind: string;
  content_type: string;
  caption: string | null;
  created_at: string;
}

export interface AmcContract {
  id: string;
  contract_number: string;
  customer_id: string;
  customer_name: string | null;
  customer_phone: string | null;
  plan_type: string; // legacy/vestigial — `plan` is authoritative
  amc_plan_id: string | null;
  plan: AmcPlanBrief | null;
  status: AmcStatus;
  months: number;
  visits_included: number;
  visits_used: number;
  visits_remaining: number;
  product_name: string | null;
  ups4me_serial: string | null;
  warranty_id: string | null;
  amount: number;
  payment_completed: boolean;
  /** Reason + refund decision, set once cancelled (paid contracts need both). */
  cancellation?: { reason: string | null; refund: "full" | "partial" | "none" | null; refund_amount: string | null; cancelled_by: string | null; cancelled_at: string | null } | null;
  invoice_id: string | null;
  start_date: string | null;
  end_date: string | null;
  visits: AmcVisit[];
}
export interface AmcSummary {
  by_status: { status: string; count: number }[];
  active: number;
  expiring_soon: number;
  expired: number;
  total: number;
}

// ---- Reports ----
export interface SeriesPoint { label: string; value: number }
export interface ReportKpis {
  total_revenue: number;   // = net_revenue (now correct)
  net_revenue: number;     // Σ (subtotal − discount), taxable
  gross_billed: number;    // Σ invoice.total (GST-inclusive)
  gst_billed: number;
  gst_collected: number;   // alias of gst_billed
  sales_net_revenue: number;
  collected: number;
  outstanding: number;
  orders: number;
  invoices: number;
  leads: number;
  conversion_rate: number;
  open_service: number;
  pending_installs: number;
  active_warranties: number;
  pending_quotations: number;
  avg_service_rating: number;
}
export interface ExecPerfRow { name: string; leads: number; won: number; conversion: number }
export interface FranchisePerfRow { name: string; leads: number; orders: number; revenue: number }
export interface ReportOverview {
  kpis: ReportKpis;
  revenue_by_month: SeriesPoint[];
  revenue_by_kind: SeriesPoint[];
  lead_funnel: SeriesPoint[];
  lead_sources: SeriesPoint[];
  payment_mix: SeriesPoint[];
  payment_amount_mix: SeriesPoint[];
  service_by_status: SeriesPoint[];
  installs_by_status: SeriesPoint[];
  quotations_by_status: SeriesPoint[];
  invoice_status_mix: SeriesPoint[];
  warranty_registrations: SeriesPoint[];
  revenue_by_franchise: SeriesPoint[];
  executive_performance: ExecPerfRow[];
  franchise_performance: FranchisePerfRow[];
}

// ---- Finance analytics (spec 8.1) ----
export interface FinanceKpis {
  net_revenue: number;
  gross_billed: number;
  gst_billed: number;
  collected: number;
  outstanding: number;
  discount_given: number;
  invoices: number;
  orders: number;
  avg_invoice_value: number;
}
export interface NamedMoneyRow {
  name: string;
  revenue: number;
  outstanding: number;
  units: number;
  orders: number;
}
export interface FinanceAnalytics {
  kpis: FinanceKpis;
  revenue_by_month: SeriesPoint[];
  gst_by_month: SeriesPoint[];
  revenue_by_kind: SeriesPoint[];
  receivables_aging: SeriesPoint[];
  payment_amount_mix: SeriesPoint[];
  top_customers: NamedMoneyRow[];
  top_products: NamedMoneyRow[];
  top_sales_execs: NamedMoneyRow[];
  by_franchise: NamedMoneyRow[];
}

// ---- Sale Registry (spec 6) ----
export interface SaleRegistryRow {
  product_id: string;
  code: string;
  name: string;
  type_name: string | null;
  units_sold: number;
}
export interface SaleRegistryCustomerRow {
  customer_id: string;
  code: string | null;
  name: string;
  phone: string | null;
  units: number;
  in_warranty: boolean;
  amc_active: boolean;
  latest_order_number: string | null;
  latest_invoice_number: string | null;
}

// ---- Installations (read/schedule surface for HO/SM) ----
export interface InstallationCustomerBrief {
  id: string;
  name: string;
  phone: string | null;
  site_address: string | null;
}
export interface InstallationItem {
  product_id: string;
  description: string | null;
  quantity: number;
}
export interface InstallationJob {
  id: string;
  franchise_id: string;
  status: string;
  order_id: string | null;
  order_number: string | null;
  invoice_id: string | null;
  invoice_number: string | null;
  product_name: string | null;
  site_address: string | null;
  slot_start: string | null;
  slot_end: string | null;
  technician_id: string | null;
  technician_name: string | null;
  items: InstallationItem[];
  customer: InstallationCustomerBrief;
  checklist_total: number;
  checklist_done: number;
  has_report: boolean;
  completed_at: string | null;
  created_at: string;
}

// ---- Audit / activity timeline ----
export type AuditResourceType =
  | "order" | "quotation" | "lead" | "customer" | "installation" | "service";
export interface AuditEntry {
  id: string;
  action: string;
  resource_type: string;
  resource_id: string;
  actor_name: string | null;
  actor_email: string | null;
  actor_phone: string | null;
  actor_role: string | null;
  status_from: string | null;
  status_to: string | null;
  summary: string | null;
  created_at: string;
}

// ---- Warehouses ----
/** Warehouse master — reference data only. Stock is still one central pool and
 *  nothing (inventory, users, permissions) is scoped to a warehouse. */
export interface Warehouse {
  id: string;
  code: string;
  name: string;
  address: string | null;
  contact_person: string | null;
  phone: string | null;
  email: string | null;
  gstin: string | null;
  pan: string | null;
  is_active: boolean;
  created_at: string;
}
export interface WarehouseBrief { id: string; name: string; code: string }
