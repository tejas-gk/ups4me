import '../../core/theme/tokens.dart';

/// Quotation approval funnel — mirrors backend `QuotationStatus`.
enum QuotationStatus {
  draft('draft', 'Draft', StatusTone.neutral),
  submitted('submitted', 'Submitted', StatusTone.info),
  approved('approved', 'Approved', StatusTone.success),
  rejected('rejected', 'Rejected', StatusTone.danger),
  sent('sent', 'Sent', StatusTone.info),
  converted('converted', 'Converted', StatusTone.success),
  expired('expired', 'Expired', StatusTone.neutral);

  const QuotationStatus(this.wire, this.label, this.tone);

  final String wire;
  final String label;
  final StatusTone tone;

  static QuotationStatus fromWire(String? v) =>
      QuotationStatus.values.firstWhere((s) => s.wire == v, orElse: () => QuotationStatus.draft);
}

/// A single quotation line item.
class QuotationLine {
  const QuotationLine({
    required this.description,
    required this.unitPrice,
    required this.quantity,
    this.id,
    this.productId,
    this.discountPercent = 0,
    this.gstPercent = 18,
    this.lineTotal = 0,
  });

  final String? id;
  final String? productId;
  final String description;
  final double unitPrice;
  final int quantity;
  final double discountPercent;
  final double gstPercent;
  final double lineTotal;

  /// Client-side preview of the line total (backend recomputes authoritatively).
  double get computedTotal {
    final net = unitPrice * quantity * (1 - discountPercent / 100);
    return net * (1 + gstPercent / 100);
  }

  // gst_percent is set server-side from the single company GST rate, and the
  // unit price is read from the product ledger — neither is sent.
  Map<String, dynamic> toJson() => {
        if (productId != null) 'product_id': productId,
        'description': description,
        'quantity': quantity,
        'discount_percent': discountPercent,
      };

  factory QuotationLine.fromJson(Map<String, dynamic> j) => QuotationLine(
        id: j['id'] as String?,
        productId: j['product_id'] as String?,
        description: (j['description'] as String?) ?? '',
        unitPrice: (j['unit_price'] as num?)?.toDouble() ?? 0,
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        discountPercent: (j['discount_percent'] as num?)?.toDouble() ?? 0,
        gstPercent: (j['gst_percent'] as num?)?.toDouble() ?? 18,
        lineTotal: (j['line_total'] as num?)?.toDouble() ?? 0,
      );
}

/// A quotation — mirrors backend `QuotationOut`.
class Quotation {
  const Quotation({
    required this.id,
    required this.quoteNumber,
    required this.customerName,
    required this.status,
    this.leadId,
    this.orderId,
    this.orderNumber,
    this.franchiseId,
    this.subtotal = 0,
    this.discountTotal = 0,
    this.gstTotal = 0,
    this.total = 0,
    this.notes,
    this.deliveryWithinDays,
    this.revisionNumber = 1,
    this.isCurrent = true,
    this.rootId,
    this.previousId,
    this.createdAt,
    this.lines = const [],
  });

  final String id;
  final String quoteNumber;
  final String customerName;
  final QuotationStatus status;
  final String? leadId;
  final String? orderId;
  final String? orderNumber;
  final String? franchiseId;
  final double subtotal;
  final double discountTotal;
  final double gstTotal;
  final double total;
  final String? notes;
  final int? deliveryWithinDays;
  final int revisionNumber;
  final bool isCurrent;
  final String? rootId;
  final String? previousId;
  final DateTime? createdAt;
  final List<QuotationLine> lines;

  bool get hasDiscount => discountTotal > 0;

  factory Quotation.fromJson(Map<String, dynamic> j) => Quotation(
        id: j['id'] as String,
        quoteNumber: (j['quote_number'] as String?) ?? '',
        customerName: (j['customer_name'] as String?) ?? '',
        status: QuotationStatus.fromWire(j['status'] as String?),
        leadId: j['lead_id'] as String?,
        orderId: j['order_id'] as String?,
        orderNumber: j['order_number'] as String?,
        franchiseId: j['franchise_id'] as String?,
        subtotal: (j['subtotal'] as num?)?.toDouble() ?? 0,
        discountTotal: (j['discount_total'] as num?)?.toDouble() ?? 0,
        gstTotal: (j['gst_total'] as num?)?.toDouble() ?? 0,
        total: (j['total'] as num?)?.toDouble() ?? 0,
        notes: j['notes'] as String?,
        deliveryWithinDays: (j['delivery_within_days'] as num?)?.toInt(),
        revisionNumber: (j['revision_number'] as num?)?.toInt() ?? 1,
        isCurrent: (j['is_current'] as bool?) ?? true,
        rootId: j['root_id'] as String?,
        previousId: j['previous_id'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
        lines: (j['lines'] as List<dynamic>? ?? [])
            .map((e) => QuotationLine.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
