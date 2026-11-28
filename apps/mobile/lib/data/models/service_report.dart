/// Service checklist item — mirrors backend `ServiceChecklistItemOut`.
class ServiceChecklistItem {
  ServiceChecklistItem({
    required this.id,
    required this.label,
    this.required = true,
    this.checked = false,
    this.note,
  });
  final String id;
  final String label;
  final bool required;
  bool checked;
  String? note;

  factory ServiceChecklistItem.fromJson(Map<String, dynamic> j) => ServiceChecklistItem(
        id: j['id'] as String,
        label: (j['label'] as String?) ?? '',
        required: (j['required'] as bool?) ?? true,
        checked: (j['checked'] as bool?) ?? false,
        note: j['note'] as String?,
      );
}

/// A per-product readings line on a service report.
class ServiceReportItem {
  const ServiceReportItem({
    this.productId,
    required this.description,
    this.note,
    this.readings = const {},
  });
  final String? productId;
  final String description;
  final String? note;
  final Map<String, dynamic> readings;

  factory ServiceReportItem.fromJson(Map<String, dynamic> j) => ServiceReportItem(
        productId: j['product_id'] as String?,
        description: (j['description'] as String?) ?? '',
        note: j['note'] as String?,
        readings: (j['readings'] as Map<String, dynamic>?) ?? const {},
      );
}

/// Parse a JSON number the backend may serialize as a string (Pydantic
/// serializes `Decimal` to a JSON string).
double _money(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

/// One line on the service invoice preview.
class ServiceInvoiceLine {
  const ServiceInvoiceLine({required this.description, required this.amount});
  final String description;
  final double amount;
  factory ServiceInvoiceLine.fromJson(Map<String, dynamic> j) => ServiceInvoiceLine(
        description: (j['description'] as String?) ?? '',
        amount: _money(j['amount']),
      );
}

/// The auto-computed service invoice — mirrors backend `ServiceInvoicePreviewOut`.
class ServiceInvoicePreview {
  const ServiceInvoicePreview({
    required this.coverageType,
    required this.serviceCharge,
    required this.partsCost,
    required this.subtotal,
    this.overrideAmount,
    this.overrideStatus = 'none',
    this.invoiceId,
    this.lines = const [],
  });
  final String coverageType;
  final double serviceCharge;
  final double partsCost;
  final double subtotal;
  final double? overrideAmount;
  final String overrideStatus;
  final String? invoiceId;
  final List<ServiceInvoiceLine> lines;

  factory ServiceInvoicePreview.fromJson(Map<String, dynamic> j) => ServiceInvoicePreview(
        coverageType: (j['coverage_type'] as String?) ?? 'none',
        serviceCharge: _money(j['service_charge']),
        partsCost: _money(j['parts_cost']),
        subtotal: _money(j['subtotal']),
        overrideAmount: j['override_amount'] == null ? null : _money(j['override_amount']),
        overrideStatus: (j['override_status'] as String?) ?? 'none',
        invoiceId: j['invoice_id'] as String?,
        lines: [
          for (final l in (j['lines'] as List<dynamic>? ?? const []))
            ServiceInvoiceLine.fromJson(l as Map<String, dynamic>)
        ],
      );
}

/// A service commissioning report — mirrors backend `ServiceReportOut`.
class ServiceReport {
  const ServiceReport({
    required this.id,
    this.issueSummary,
    this.fixSummary,
    this.remarks,
    this.commissionedAt,
    this.items = const [],
  });
  final String id;
  final String? issueSummary;
  final String? fixSummary;
  final String? remarks;
  final DateTime? commissionedAt;
  final List<ServiceReportItem> items;

  factory ServiceReport.fromJson(Map<String, dynamic> j) => ServiceReport(
        id: j['id'] as String,
        issueSummary: j['issue_summary'] as String?,
        fixSummary: j['fix_summary'] as String?,
        remarks: j['remarks'] as String?,
        commissionedAt: DateTime.tryParse(j['commissioned_at'] as String? ?? ''),
        items: [
          for (final it in (j['items'] as List<dynamic>? ?? const []))
            ServiceReportItem.fromJson(it as Map<String, dynamic>)
        ],
      );
}
