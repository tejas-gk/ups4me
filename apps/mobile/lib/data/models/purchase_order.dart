import '../../core/theme/tokens.dart';

double _d(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

/// Nullable variant of [_d]. The API serialises `Decimal` fields as JSON STRINGS
/// (Pydantic), so a raw `as num?` cast throws. `null` is preserved because a null
/// gst_percent means "use the company rate", not 0%.
double? _dn(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

/// Purchase-order status — mirrors backend `PurchaseOrderStatus`.
enum PurchaseOrderStatus {
  requested('requested', 'Requested', StatusTone.info),
  approved('approved', 'Approved', StatusTone.info),
  ordered('ordered', 'Ordered', StatusTone.warning),
  // Some lines (or part of a line) inwarded; the rest still due from the vendor.
  partiallyReceived('partially_received', 'Part received', StatusTone.warning),
  received('received', 'Received', StatusTone.success),
  rejected('rejected', 'Rejected', StatusTone.danger),
  cancelled('cancelled', 'Cancelled', StatusTone.neutral);

  const PurchaseOrderStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;

  static PurchaseOrderStatus fromWire(String? v) => PurchaseOrderStatus.values
      .firstWhere((s) => s.wire == v, orElse: () => PurchaseOrderStatus.requested);

  /// Still with the assigned warehouse executive — more stock to inward.
  bool get isObtainable => this == ordered || this == partiallyReceived;
}

class PurchaseOrderLine {
  const PurchaseOrderLine({
    this.id = '',
    required this.description,
    required this.quantity,
    required this.unitCost,
    this.gstPercent,
    required this.lineTotal,
    this.productId,
    this.receivedQty = 0,
  });

  final String id;
  final String? productId;
  final String description;
  final int quantity;
  final double unitCost; // GST-exclusive
  final double? gstPercent;
  final double lineTotal; // taxable (excl GST)

  /// Units inwarded so far (partial receiving); complete at == [quantity].
  final int receivedQty;
  int get remaining => (quantity - receivedQty).clamp(0, quantity);
  bool get isComplete => receivedQty >= quantity;

  factory PurchaseOrderLine.fromJson(Map<String, dynamic> j) => PurchaseOrderLine(
        id: (j['id'] as String?) ?? '',
        productId: j['product_id'] as String?,
        description: (j['description'] as String?) ?? '',
        quantity: (j['quantity'] as num?)?.toInt() ?? 0,
        unitCost: _d(j['unit_cost']),
        gstPercent: _dn(j['gst_percent']),
        lineTotal: _d(j['line_total']),
        receivedQty: (j['received_qty'] as num?)?.toInt() ?? 0,
      );
}

class VendorBrief {
  const VendorBrief({required this.id, required this.name, required this.code});
  final String id;
  final String name;
  final String code;

  factory VendorBrief.fromJson(Map<String, dynamic> j) => VendorBrief(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        code: (j['code'] as String?) ?? '',
      );
}

/// A purchase order — mirrors backend `PurchaseOrderOut`.
class PurchaseOrder {
  const PurchaseOrder({
    required this.id,
    required this.poNumber,
    required this.franchiseId,
    required this.status,
    required this.totalAmount,
    required this.lines,
    this.vendor,
    this.notes,
    this.receivedAt,
    this.createdAt,
    this.assignedExecutiveId,
    this.assignedExecutiveName,
    this.expectedDeliveryOn,
  });

  final String id;
  final String poNumber;
  final String franchiseId;
  final PurchaseOrderStatus status;
  final double totalAmount;
  final List<PurchaseOrderLine> lines;
  final VendorBrief? vendor;
  final String? notes;
  final DateTime? receivedAt;
  final DateTime? createdAt;

  /// The warehouse executive assigned (on web) to obtain this PO once it is ordered.
  final String? assignedExecutiveId;
  final String? assignedExecutiveName;

  /// Date the vendor is expected to deliver (date-only, local).
  final DateTime? expectedDeliveryOn;

  int get totalUnits => lines.fold(0, (s, l) => s + l.quantity);
  int get receivedUnits => lines.fold(0, (s, l) => s + l.receivedQty);

  factory PurchaseOrder.fromJson(Map<String, dynamic> j) => PurchaseOrder(
        id: j['id'] as String,
        poNumber: (j['po_number'] as String?) ?? '',
        franchiseId: (j['franchise_id'] as String?) ?? '',
        status: PurchaseOrderStatus.fromWire(j['status'] as String?),
        totalAmount: _d(j['total_amount']),
        lines: (j['lines'] as List<dynamic>? ?? [])
            .map((e) => PurchaseOrderLine.fromJson(e as Map<String, dynamic>))
            .toList(),
        vendor: j['vendor'] is Map<String, dynamic>
            ? VendorBrief.fromJson(j['vendor'] as Map<String, dynamic>)
            : null,
        notes: j['notes'] as String?,
        receivedAt: DateTime.tryParse(j['received_at'] as String? ?? ''),
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
        assignedExecutiveId: j['assigned_executive_id'] as String?,
        assignedExecutiveName: j['assigned_executive_name'] as String?,
        expectedDeliveryOn: DateTime.tryParse(j['expected_delivery_on'] as String? ?? ''),
      );
}
