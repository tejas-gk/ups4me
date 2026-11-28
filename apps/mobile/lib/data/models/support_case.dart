import '../../core/theme/tokens.dart';

/// A customer-support case — mirrors backend `SupportCaseOut`.
/// Lifecycle: open → in_progress → resolved.
enum SupportCaseStatus {
  open('open', 'Open', StatusTone.info),
  inProgress('in_progress', 'In progress', StatusTone.warning),
  resolved('resolved', 'Resolved', StatusTone.success);

  const SupportCaseStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;

  static SupportCaseStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => SupportCaseStatus.open);
}

class SupportCase {
  const SupportCase({
    required this.id,
    required this.caseNumber,
    required this.franchiseId,
    this.franchiseName,
    this.customerId,
    this.customerName,
    this.displayCustomerName,
    this.customerPhone,
    required this.subject,
    required this.details,
    this.refOrderId,
    this.refServiceRequestId,
    required this.status,
    this.assignedToId,
    this.assignedToName,
    this.createdById,
    this.resolutionNote,
    this.createdAt,
  });

  final String id;
  final String caseNumber;
  final String franchiseId;
  final String? franchiseName;
  final String? customerId;
  final String? customerName;
  final String? displayCustomerName;
  final String? customerPhone;
  final String subject;
  final String details;
  final String? refOrderId;
  final String? refServiceRequestId;
  final SupportCaseStatus status;
  final String? assignedToId;
  final String? assignedToName;
  final String? createdById;
  final String? resolutionNote;
  final DateTime? createdAt;

  /// The best label for the customer (linked record name → free-text → phone).
  String get customerLabel =>
      (displayCustomerName ?? customerName ?? customerPhone ?? '').trim();

  factory SupportCase.fromJson(Map<String, dynamic> j) => SupportCase(
        id: j['id'] as String,
        caseNumber: (j['case_number'] as String?) ?? '',
        franchiseId: (j['franchise_id'] as String?) ?? '',
        franchiseName: j['franchise_name'] as String?,
        customerId: j['customer_id'] as String?,
        customerName: j['customer_name'] as String?,
        displayCustomerName: j['display_customer_name'] as String?,
        customerPhone: j['customer_phone'] as String?,
        subject: (j['subject'] as String?) ?? '',
        details: (j['details'] as String?) ?? '',
        refOrderId: j['ref_order_id'] as String?,
        refServiceRequestId: j['ref_service_request_id'] as String?,
        status: SupportCaseStatus.fromWire(j['status'] as String?),
        assignedToId: j['assigned_to_id'] as String?,
        assignedToName: j['assigned_to_name'] as String?,
        createdById: j['created_by_id'] as String?,
        resolutionNote: j['resolution_note'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
