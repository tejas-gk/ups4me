export const meta = {
  name: "mobile-consistency-audit",
  description: "Audit the Flutter mobile app for UI/UX inconsistencies to drive an IA + consistency pass",
  phases: [{ title: "Audit" }],
};

const ROOT = "/Users/zukashi/TechStuff/ups4me/apps/mobile/lib";
const BASE = `You are auditing the Flutter mobile app at ${ROOT} (a franchise UPS CRM/ERP, Riverpod + go_router). The owner says the UI is "very unorganized and inconsistent" and wants an IA-reorg + consistency pass that KEEPS the existing visual language (tokens/theme in core/theme/tokens.dart, shared widgets in common/ui.dart). Do NOT propose a visual redesign. Read the relevant files under ${ROOT} and report CONCRETE, prioritized, actionable findings with exact file paths and short code snippets. Focus on things that can be fixed by standardizing onto shared widgets without changing the look. Be specific and practical — every finding must name files and a concrete fix. Read only.`;

const SCHEMA = {
  type: "object",
  properties: {
    findings: {
      type: "array",
      items: {
        type: "object",
        properties: {
          area: { type: "string" },
          severity: { type: "string", enum: ["high", "medium", "low"] },
          problem: { type: "string" },
          files: { type: "array", items: { type: "string" } },
          fix: { type: "string" },
        },
        required: ["area", "severity", "problem", "files", "fix"],
      },
    },
    summary: { type: "string" },
  },
  required: ["findings", "summary"],
};

phase("Audit");
const dims = [
  { key: "nav-ia", prompt: `${BASE}\n\nDIMENSION: Navigation & information architecture. Read app/nav.dart, app/router.dart, features/shell/app_shell.dart, features/overview/overview_screen.dart. Assess: is the bottom-nav/destination set coherent per role? Are dashboard "quick link" cards consistent in shape/behavior? Are pushed routes vs shell branches used consistently? Any dead/duplicate routes, inconsistent back-navigation, or screens reachable inconsistently? Report concrete IA issues + fixes.` },
  { key: "scaffold", prompt: `${BASE}\n\nDIMENSION: Screen scaffolding & layout consistency. Sample ~15 screens across features/ (leads, quotations, orders, customers, invoices, procurement, dispatch, inventory, service, warranties, amc, tasks, jobs). Assess consistency of: Scaffold/AppBar usage & titles, page padding (EdgeInsets values), section headers, list vs detail layout patterns, use of AppCard vs raw Card/Container, button placement (FAB vs bottom bar vs inline), spacing scale. List the specific screens that diverge and the standard they should follow.` },
  { key: "states-widgets", prompt: `${BASE}\n\nDIMENSION: Shared-widget usage & UI states. Read common/ui.dart and core/theme/tokens.dart to see what shared widgets exist (AppCard, PrimaryButton, AppButton, StatusPill, SectionLabel, ErrorRetry, LabeledField, DetailRow, etc.). Then grep across features/ for places that RE-IMPLEMENT these instead of using them: ad-hoc status chips/pills, hand-rolled empty states, inconsistent loading (CircularProgressIndicator vs skeleton) and error handling, raw Text styles vs AppText, inconsistent money/date formatting. List concrete offenders (file:approx area) and the shared widget they should use. Also flag any missing shared widget worth adding (e.g., a standard EmptyState) that would remove duplication.` },
];

const results = await parallel(
  dims.map((d) => () => agent(d.prompt, { label: `audit:${d.key}`, phase: "Audit", schema: SCHEMA })),
);
return dims.map((d, i) => ({ dimension: d.key, ...(results[i] ?? {}) }));
