import '../data/models/dispatch_order.dart' as dsp;
import '../data/models/installation_job.dart';
import '../data/models/lead.dart';
import '../data/models/order.dart';
import '../data/models/purchase_order.dart';
import '../data/models/service_request.dart';
import '../data/models/support_case.dart';
import 'ui.dart';

/// Stage meters for each record type's own process, so every list shows how
/// far a record has come (not just a coloured label). Kept in one place so a
/// lead reads the same on the Leads list, the dashboard and anywhere else.

/// Lead funnel: New → Contacted → Qualified → Quote sent → Negotiation → Won.
StageMeter leadStage(LeadStatus s) => switch (s) {
      LeadStatus.newLead => StageMeter(label: s.label, step: 1, total: 6),
      LeadStatus.contacted => StageMeter(label: s.label, step: 2, total: 6),
      LeadStatus.requirementCollected => const StageMeter(label: 'Requirements', step: 2, total: 6),
      LeadStatus.qualified => StageMeter(label: s.label, step: 3, total: 6),
      LeadStatus.quotationSent => const StageMeter(label: 'Quote sent', step: 4, total: 6),
      LeadStatus.negotiation => StageMeter(label: s.label, step: 5, total: 6),
      LeadStatus.won => StageMeter(label: s.label, step: 6, total: 6, done: true),
      LeadStatus.lost => StageMeter(label: s.label, step: 0, total: 6, off: true),
    };

/// Order: Placed → Dispatched → Delivered → Installed (3 stages when the order
/// needs no installation).
StageMeter orderStage(Order o) {
  final install = o.installationStatus != InstallStatus.notRequired;
  final total = install ? 4 : 3;
  switch (o.dispatchStatus) {
    case DispatchStatus.pending:
      return StageMeter(label: 'To dispatch', step: 1, total: total);
    case DispatchStatus.dispatched:
      return StageMeter(label: 'Dispatched', step: 2, total: total);
    case DispatchStatus.inTransit:
      return StageMeter(label: 'In transit', step: 2, total: total);
    case DispatchStatus.delivered:
      if (!install) return StageMeter(label: 'Delivered', step: 3, total: 3, done: true);
      return switch (o.installationStatus) {
        InstallStatus.completed => const StageMeter(label: 'Installed', step: 4, total: 4, done: true),
        InstallStatus.scheduled => const StageMeter(label: 'Install booked', step: 3, total: 4),
        _ => const StageMeter(label: 'Delivered', step: 3, total: 4),
      };
  }
}

/// Service request: Open → Assigned → In progress → Completed → Closed.
StageMeter serviceStage(ServiceStatus s) => switch (s) {
      ServiceStatus.open => StageMeter(label: s.label, step: 1, total: 5),
      ServiceStatus.assigned => StageMeter(label: s.label, step: 2, total: 5),
      ServiceStatus.inspectionPending ||
      ServiceStatus.partsPending =>
        StageMeter(label: s.label, step: 3, total: 5),
      ServiceStatus.waitingApproval => StageMeter(label: 'Awaiting OK', step: 3, total: 5, hot: true),
      ServiceStatus.inProgress => StageMeter(label: s.label, step: 3, total: 5),
      ServiceStatus.completed => StageMeter(label: s.label, step: 4, total: 5),
      ServiceStatus.closed => StageMeter(label: s.label, step: 5, total: 5, done: true),
      ServiceStatus.cancelled => StageMeter(label: s.label, step: 0, total: 5, off: true),
    };

/// Installation job: Assigned → Site verified → Installing → Report → Completed.
StageMeter jobStage(JobStatus s) => switch (s) {
      JobStatus.assigned => StageMeter(label: s.label, step: 1, total: 5),
      JobStatus.siteVerified => StageMeter(label: s.label, step: 2, total: 5),
      JobStatus.inProgress => const StageMeter(label: 'Installing', step: 3, total: 5),
      JobStatus.reportSubmitted => const StageMeter(label: 'Report in', step: 4, total: 5),
      JobStatus.completed => StageMeter(label: s.label, step: 5, total: 5, done: true),
      JobStatus.onHold => StageMeter(label: s.label, step: 3, total: 5, hot: true),
      JobStatus.cancelled => StageMeter(label: s.label, step: 0, total: 5, off: true),
    };

/// HO → franchise dispatch: Requested → Approved → Dispatched → Received.
StageMeter dispatchStage(dsp.DispatchStatus s) => switch (s) {
      dsp.DispatchStatus.requested => StageMeter(label: s.label, step: 1, total: 4),
      dsp.DispatchStatus.approved => StageMeter(label: s.label, step: 2, total: 4),
      dsp.DispatchStatus.dispatched => const StageMeter(label: 'In transit', step: 3, total: 4),
      dsp.DispatchStatus.received => StageMeter(label: s.label, step: 4, total: 4, done: true),
      dsp.DispatchStatus.cancelled => StageMeter(label: s.label, step: 0, total: 4, off: true),
    };

/// Purchase order: Requested → Approved → Ordered → Part received → Received.
StageMeter purchaseStage(PurchaseOrderStatus s) => switch (s) {
      PurchaseOrderStatus.requested => StageMeter(label: s.label, step: 1, total: 5),
      PurchaseOrderStatus.approved => StageMeter(label: s.label, step: 2, total: 5),
      PurchaseOrderStatus.ordered => StageMeter(label: s.label, step: 3, total: 5),
      PurchaseOrderStatus.partiallyReceived => StageMeter(label: s.label, step: 4, total: 5),
      PurchaseOrderStatus.received => StageMeter(label: s.label, step: 5, total: 5, done: true),
      PurchaseOrderStatus.rejected => StageMeter(label: s.label, step: 1, total: 5, hot: true),
      PurchaseOrderStatus.cancelled => StageMeter(label: s.label, step: 0, total: 5, off: true),
    };

/// Support case: Open → In progress → Resolved.
StageMeter supportStage(SupportCaseStatus s) => switch (s) {
      SupportCaseStatus.open => StageMeter(label: s.label, step: 1, total: 3),
      SupportCaseStatus.inProgress => StageMeter(label: s.label, step: 2, total: 3),
      SupportCaseStatus.resolved => StageMeter(label: s.label, step: 3, total: 3, done: true),
    };
