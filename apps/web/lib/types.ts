export type Role =
  | "admin"
  | "ho_executive"
  | "finance"
  | "warehouse_manager"
  | "warehouse_executive"
  | "franchise_manager"
  | "franchise_executive"
  | "shop_executive"
  | "logistics_executive"
  | "sales_executive"
  | "service_manager"
  | "customer_support"
  | "technician";

export const HO_ROLES: Role[] = [
  "admin", "ho_executive", "finance", "warehouse_manager", "warehouse_executive",
];

export const ROLE_LABELS: Record<Role, string> = {
  admin: "Admin",
  ho_executive: "HO Executive",
  finance: "Finance",
  warehouse_manager: "Warehouse Manager",
  warehouse_executive: "Warehouse Executive",
  franchise_manager: "Franchise Manager",
  franchise_executive: "Franchise Executive",
  shop_executive: "Shop Executive",
  logistics_executive: "Logistics Executive",
  sales_executive: "Sales Executive",
  service_manager: "Service Manager",
  customer_support: "Customer Support",
  technician: "Technician",
};

// Web-only roles (no mobile app) — for reference in admin UIs.
export const WEB_ONLY_ROLES: Role[] = [
  "admin", "ho_executive", "finance", "warehouse_manager", "franchise_manager",
];

export type FranchiseType = "franchise" | "brand_shop";

export const FRANCHISE_TYPE_LABELS: Record<FranchiseType, string> = {
  franchise: "Franchise",
  brand_shop: "Brand Shop",
};

export interface FranchiseBrief {
  id: string;
  name: string;
  code: string;
}

export interface User {
  id: string;
  email: string;
  full_name: string;
  phone: string | null;
  role: Role;
  franchise_id: string | null;
  franchise: FranchiseBrief | null;
  is_active: boolean;
  is_verified: boolean;
  avatar_url: string | null;
  accent_color: string;
  theme: "light" | "dark" | "system";
  last_login_at: string | null;
  created_at: string;
}

export interface Franchise extends FranchiseBrief {
  type: FranchiseType;
  contact_person: string | null;
  address: string | null;
  phone: string | null;
  email: string | null;
  is_active: boolean;
  // GST seller details (also on vendors and warehouses).
  gstin: string | null;
  pan: string | null;
  created_at: string;
}

export interface Page<T> {
  items: T[];
  total: number;
  page: number;
  page_size: number;
}

export interface AppNotification {
  id: string;
  event_key: string;
  category: string;
  title: string;
  body: string | null;
  data: Record<string, unknown>;
  is_read: boolean;
  read_at: string | null;
  created_at: string;
  target_type: string | null;
  target_id: string | null;
}

export interface NotificationEventParam {
  name: string;
  description: string;
}

export interface NotificationEvent {
  key: string;
  source_module: string;
  title: string;
  description: string;
  default_connectors: string[];
  scope: "internal" | "consumer";
  params: NotificationEventParam[];
  document: string | null;
}

export interface RoutingRule {
  id: string;
  event_key: string;
  channels: string[];
  target_type: "all" | "role" | "user" | "customer";
  target_role: string | null;
  target_user_id: string | null;
  is_enabled: boolean;
}

// WhatsApp templates carry structured config in `meta`: the Meta-approved template
// name/language, which params fill {{1}},{{2}}… (`param_order`), and whether a
// "View document" URL button carries the public link.
export interface NotificationTemplateMeta {
  template_name: string;
  language: string;
  param_order: string[];
  doc_link: boolean;
}

// A message template for one (event, channel). in_app/email use subject+body;
// whatsapp puts its structured config in `meta`.
export interface Template {
  id: string;
  event_key: string;
  connector: "email" | "in_app" | "whatsapp";
  locale: string;
  subject: string | null;
  body_template: string;
  meta: NotificationTemplateMeta | null;
  is_default: boolean;
  is_active: boolean;
}

export interface SmtpConfig {
  host: string | null;
  port: number | null;
  username: string | null;
  from_email: string | null;
  from_name: string | null;
  use_tls: boolean;
  start_tls: boolean;
  is_active: boolean;
  password_set: boolean;
}

export interface WhatsAppConfig {
  app_id: string | null;
  business_account_id: string | null;
  phone_number_id: string | null;
  verify_token: string | null;
  is_active: boolean;
  access_token_set: boolean;
  app_secret_set: boolean;
}

export interface TokenPair {
  access_token: string;
  refresh_token: string;
  token_type: string;
  expires_in: number;
}

export interface GstConfig {
  gst_rate: number;
}

export type FieldDatatype = "text" | "number" | "dropdown";

// "requirement" fields drive lead capture + routing; "reading" fields are the
// commissioning readings a technician records per installed product (SOW §7).
export type FieldGroup = "requirement" | "reading";

export interface ProductTypeField {
  id?: string;
  group?: FieldGroup;
  name: string;
  datatype: FieldDatatype;
  options: string[];
  // number → { threshold, role_below, role_at_or_above }
  // dropdown → { options: { [optionValue]: Role } }
  routing: Record<string, unknown>;
  required: boolean;
  sort: number;
}

export interface ProductType {
  id: string;
  name: string;
  prefix: string | null;
  qty_enabled: boolean;
  is_active: boolean;
  sort: number;
  fields: ProductTypeField[];
}

// A catalog product sales can quote. `product_type_id` links it to a product
// type, whose reading-fields drive the technician's commissioning report.
export interface Product {
  id: string;
  code: string;
  name: string;
  product_type_id: string | null;
  model: string | null;
  description: string | null;
  hsn_code: string | null;
  is_own_brand: boolean;
  brand: string | null;
  mrp: number;
  gst_percent: number | null;
  franchise_price: number | null;
  current_stock: number;
  warranty_months: number;
  vendor_warranty_months: number | null;
  // Warranty rule (spec "Onsite / Offsite"): copied onto each registered warranty.
  warranty_coverage?: "onsite" | "offsite";
  warranty_discount_percent: number | null;
  amc_discount_percent: number | null;
  values: Record<string, unknown>;
  is_active: boolean;
  archived_at?: string | null;
}

// An admin-configured AMC plan a technician can sell (SOW §8). `params` holds
// free-form plan attributes (e.g. response SLA, coverage notes).
export interface AmcPlan {
  id: string;
  name: string;
  months: number;
  visits_included: number;
  cost: number;
  params: Record<string, unknown>;
  is_active: boolean;
  sort: number;
}
