export const meta = {
  name: "mobile-consistency-migrate",
  description: "Migrate mobile feature screens onto shared widgets/formatters (consistency pass, no visual change)",
  phases: [{ title: "Migrate" }],
};

const ROOT = "/Users/zukashi/TechStuff/ups4me/apps/mobile";

const KIT = `
SHARED WIDGETS — already exist. Import as needed:
  import '../../common/format.dart';   // formatMoney/formatDate/formatDateTime
  import '../../common/ui.dart';        // (usually already imported) shared widgets

common/format.dart:
  String formatMoney(num? v)          -> '₹1,23,456' (en_IN, symbol ₹, 0 decimals, null->₹0)
  String formatMoneyCompact(num v)    -> '₹6.8L' / '₹1.2Cr' for chart labels
  String formatDate(DateTime? d)      -> 'd MMM yyyy' in LOCAL time, null -> '—'
  String formatDateTime(DateTime? d)  -> 'd MMM yyyy, h:mm a' LOCAL, null -> '—'

common/ui.dart (shared widgets — signatures):
  const LoadingView()                                     // Center(CircularProgressIndicator)
  ErrorRetry(message: String, onRetry: VoidCallback?)     // inline error
  ErrorRetry.list(message: ..., onRetry: ...)             // scrollable (inside RefreshIndicator)
  EmptyState(icon: IconData, title: String, subtitle: String?)         // centered, non-scroll
  EmptyState.list(icon:, title:, subtitle:)                            // scrollable variant
  NavCard(icon:, title:, subtitle: String?, trailing: Widget?, iconColor: Color?, onTap:)  // quick-link card w/ chevron
  MetaRow(icon: IconData, text: String)                   // muted icon + ellipsized sub-line
  SectionHeader(String text, {Widget? trailing})          // in-content heading (AppText.cardTitle)
  FilterChipBar<T>(values: List<T>, selected: T, labelFor: (T)->String, onSelected: (T)->void, countFor: (T)->int?)
  const kListPadding      = EdgeInsets.fromLTRB(16, 4, 16, 24)
  const kListPaddingFab   = EdgeInsets.fromLTRB(16, 4, 16, 96)  // clears a FAB

RULES — this is a CONSISTENCY pass, NOT a redesign:
1. Preserve EXACT visual output. When a local pattern doesn't map cleanly, LEAVE IT and note it. Never guess.
2. Money: replace a private '_money'/'_fmt'/'NumberFormat.currency' + its call sites with formatMoney(x)
   ONLY when the local formatter is ₹, 0 decimals, en_IN. If it uses 2 decimals / different symbol / compact, LEAVE it.
3. Dates: 'DateFormat('d MMM yyyy').format(x)' -> formatDate(x);  'd MMM yyyy, h:mm a' -> formatDateTime(x).
   formatDate/formatDateTime already handle null (->'—') and call .toLocal(). If the existing call site guards null
   with a NON-dash fallback (e.g. 'Not set'), keep that guard: formatDate only replaces the .format() call, not the guard,
   OR leave it. For ANY other DateFormat pattern (MMM d, dd/MM/yyyy, 'h:mm a' alone, 'EEE', etc.) LEAVE it unchanged.
4. Loading: 'Center(child: CircularProgressIndicator())' as an async 'loading:' branch -> 'const LoadingView()'.
5. Error: 'ListView(children: [const SizedBox(height: 80|120), ErrorRetry(message: m, onRetry: r)])'
   -> 'ErrorRetry.list(message: m, onRetry: r)'. (Only when ErrorRetry is the sole meaningful child.)
6. Empty states: replace a private '_EmptyX' StatelessWidget (centered icon+title+subtitle) with EmptyState(...).
   If it must stay scrollable (it's the sole child of a RefreshIndicator so pull-to-refresh works on empty), use EmptyState.list(...).
   Map its icon/title/subtitle text VERBATIM. Delete the now-dead _EmptyX class.
7. Filter bars: a 'SizedBox(height: 52, child: ListView(scrollDirection: Axis.horizontal ... ChoiceChip(label: Text('X (n)'), selected:, onSelected:)))'
   over an enum -> FilterChipBar<TheEnum>(values: TheEnum.values, selected: _filter, labelFor: (f)=>f.label,
   countFor: (f)=> <the same count expr>, onSelected: (f)=> setState(()=> _filter = f)). Keep counts identical. If no counts, omit countFor.
8. NavCard: a quick-link AppCard shaped as [accent icon] + [bold title (+ optional small subtitle)] + optional trailing + chevronRight,
   with an onTap -> NavCard(icon:, title:, subtitle:, trailing:, iconColor:, onTap:). Only when the shape matches; keep the SAME icon color
   (pass iconColor: if it wasn't the default primary). Leave bespoke cards that carry extra rows/layout.
9. List padding: if a ListView uses 'EdgeInsets.all(16)' or 'fromLTRB(16,4,16,24)' -> kListPadding; if it clears a FAB
   ('...16, 88)' or '...16, 96)') -> kListPaddingFab. Only for the top-level list padding, and only if visually equivalent.
10. Remove imports that become unused (e.g. 'package:intl/intl.dart' once no DateFormat/NumberFormat remains).
11. Do NOT touch business logic, providers, endpoints, or navigation. Only presentation.

AFTER editing, run:  cd ${ROOT} && flutter analyze <your files>
Fix every error/warning you introduced (unused imports, unused fields, wrong types). Do not leave new analyzer issues.
Return a concise summary of exactly what you changed per file, plus the final 'flutter analyze' result line for your files.
`;

const SCHEMA = {
  type: "object",
  properties: {
    files_changed: { type: "array", items: { type: "string" } },
    changes: {
      type: "array",
      items: {
        type: "object",
        properties: {
          file: { type: "string" },
          summary: { type: "string" },
        },
        required: ["file", "summary"],
      },
    },
    left_alone: { type: "array", items: { type: "string" }, description: "patterns intentionally not migrated + why" },
    analyze_result: { type: "string", description: "final flutter analyze line for your files (e.g. 'No issues found')" },
    clean: { type: "boolean", description: "true iff flutter analyze reports no issues for your files" },
  },
  required: ["files_changed", "changes", "analyze_result", "clean"],
};

const buckets = [
  { key: "amc+invoices", files: [
    "lib/features/amc/amc_screen.dart", "lib/features/amc/amc_detail_screen.dart", "lib/features/amc/amc_form_screen.dart",
    "lib/features/invoices/invoices_screen.dart", "lib/features/invoices/invoice_detail_screen.dart" ] },
  { key: "customers", files: [
    "lib/features/customers/customers_screen.dart", "lib/features/customers/customer_detail_screen.dart",
    "lib/features/customers/customer_order_screen.dart" ] },
  { key: "dispatch", files: [
    "lib/features/dispatch/dispatch_screen.dart", "lib/features/dispatch/dispatch_detail_screen.dart",
    "lib/features/dispatch/dispatch_create_screen.dart", "lib/features/dispatch/dispatch_fulfill_screen.dart" ] },
  { key: "inventory", files: [
    "lib/features/inventory/inventory_screen.dart", "lib/features/inventory/inventory_items_screen.dart",
    "lib/features/inventory/untagged_inventory_screen.dart", "lib/features/inventory/demand_screen.dart" ] },
  { key: "jobs", files: [
    "lib/features/jobs/jobs_screen.dart", "lib/features/jobs/job_detail_screen.dart", "lib/features/jobs/checklist_screen.dart",
    "lib/features/jobs/report_screen.dart", "lib/features/jobs/amc_purchase_screen.dart" ] },
  { key: "leads", files: [
    "lib/features/leads/leads_screen.dart", "lib/features/leads/lead_detail_screen.dart",
    "lib/features/leads/convert_summary_screen.dart", "lib/features/leads/product_type_picker_screen.dart" ] },
  { key: "orders", files: [
    "lib/features/orders/orders_screen.dart", "lib/features/orders/order_detail_screen.dart",
    "lib/features/orders/order_schedule_screen.dart", "lib/features/orders/serial_numbers_screen.dart",
    "lib/features/orders/technician_picker_screen.dart" ] },
  { key: "overview+reports", files: [
    "lib/features/overview/overview_screen.dart", "lib/features/overview/franchise_scope_screen.dart",
    "lib/features/reports/reports_screen.dart", "lib/features/reports/charts.dart" ] },
  { key: "procurement", files: [
    "lib/features/procurement/procurement_screen.dart", "lib/features/procurement/po_detail_screen.dart",
    "lib/features/procurement/product_ledger_screen.dart", "lib/features/procurement/vendors_screen.dart",
    "lib/features/procurement/product_form_screen.dart" ] },
  { key: "quotations", files: [
    "lib/features/quotations/quotation_detail_screen.dart", "lib/features/quotations/quotation_form_screen.dart",
    "lib/features/quotations/quotation_revisions_screen.dart", "lib/features/quotations/product_picker_screen.dart" ] },
  { key: "service", files: [
    "lib/features/service/service_screen.dart", "lib/features/service/service_detail_screen.dart",
    "lib/features/service/service_create_screen.dart", "lib/features/service/service_finalize_screen.dart",
    "lib/features/service/service_manager_inbox_screen.dart", "lib/features/service/spare_part_request_screen.dart",
    "lib/features/service/faulty_inventory_screen.dart", "lib/features/service/service_report_screen.dart",
    "lib/features/service/service_checklist_screen.dart" ] },
  { key: "tasks+warranties+notifs", files: [
    "lib/features/tasks/tasks_screen.dart", "lib/features/tasks/task_detail_screen.dart",
    "lib/features/warranties/warranties_screen.dart", "lib/features/warranties/warranty_detail_screen.dart",
    "lib/features/warranties/warranty_approvals_screen.dart", "lib/features/notifications/notifications_screen.dart" ] },
];

phase("Migrate");
const results = await parallel(
  buckets.map((b) => () =>
    agent(
      `You are doing a Flutter UI consistency migration in ${ROOT}. Feature area: ${b.key}.\n` +
      `Work ONLY on these files:\n${b.files.map((f) => "  - " + f).join("\n")}\n\n` +
      `${KIT}\n\nMigrate each of your files per the rules. Then verify with:\n` +
      `  cd ${ROOT} && flutter analyze ${b.files.join(" ")}\n` +
      `Iterate until there are no NEW issues attributable to your edits.`,
      { label: `migrate:${b.key}`, phase: "Migrate", schema: SCHEMA },
    ).then((r) => ({ bucket: b.key, ...(r ?? { clean: false, analyze_result: "agent returned null" }) })),
  ),
);
return results;
