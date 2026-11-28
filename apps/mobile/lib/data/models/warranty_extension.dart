/// A technician's extended-warranty request — mirrors backend
/// `WarrantyExtensionRequestOut`.
class WarrantyExtensionRequest {
  const WarrantyExtensionRequest({
    required this.id,
    required this.installationJobId,
    required this.customerId,
    this.customerName,
    this.warrantyIds = const [],
    this.productNames = const [],
    required this.totalMonths,
    this.note,
    required this.status,
    this.amount,
    this.invoiceId,
    this.decisionNote,
    this.createdAt,
  });

  final String id;
  final String installationJobId;
  final String customerId;
  final String? customerName;
  final List<String> warrantyIds;
  final List<String> productNames;
  final int totalMonths;
  final String? note;
  final String status; // pending | approved | rejected
  final double? amount;
  final String? invoiceId;
  final String? decisionNote;
  final DateTime? createdAt;

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';

  factory WarrantyExtensionRequest.fromJson(Map<String, dynamic> j) => WarrantyExtensionRequest(
        id: j['id'] as String,
        installationJobId: (j['installation_job_id'] as String?) ?? '',
        customerId: (j['customer_id'] as String?) ?? '',
        customerName: j['customer_name'] as String?,
        warrantyIds: [for (final w in (j['warranty_ids'] as List? ?? const [])) '$w'],
        productNames: [for (final p in (j['product_names'] as List? ?? const [])) '$p'],
        totalMonths: (j['total_months'] as num?)?.toInt() ?? 0,
        note: j['note'] as String?,
        status: (j['status'] as String?) ?? 'pending',
        amount: (j['amount'] as num?)?.toDouble(),
        invoiceId: j['invoice_id'] as String?,
        decisionNote: j['decision_note'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
