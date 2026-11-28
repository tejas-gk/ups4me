import '../../core/theme/tokens.dart';

double _d(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

/// Invoice status — mirrors backend `InvoiceStatus`.
enum InvoiceStatus {
  issued('issued', 'Issued', StatusTone.info),
  paid('paid', 'Paid', StatusTone.success),
  cancelled('cancelled', 'Cancelled', StatusTone.neutral);

  const InvoiceStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;

  static InvoiceStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => InvoiceStatus.issued);
}

class InvoiceLine {
  const InvoiceLine({
    required this.description,
    required this.unitPrice,
    required this.quantity,
    required this.discountPercent,
    required this.gstPercent,
    required this.lineTotal,
    this.productId,
    this.hsnCode,
  });

  final String? productId;
  final String description;
  final String? hsnCode;
  final double unitPrice;
  final int quantity;
  final double discountPercent;
  final double gstPercent;
  final double lineTotal;

  factory InvoiceLine.fromJson(Map<String, dynamic> j) => InvoiceLine(
        productId: j['product_id'] as String?,
        description: (j['description'] as String?) ?? '',
        hsnCode: j['hsn_code'] as String?,
        unitPrice: _d(j['unit_price']),
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        discountPercent: _d(j['discount_percent']),
        gstPercent: _d(j['gst_percent']),
        lineTotal: _d(j['line_total']),
      );
}

/// An invoice — mirrors backend `InvoiceOut`.
class Invoice {
  const Invoice({
    required this.id,
    required this.invoiceNumber,
    required this.orderId,
    required this.customerName,
    required this.status,
    required this.subtotal,
    required this.discountTotal,
    required this.gstTotal,
    required this.total,
    required this.lines,
    this.cgst = 0,
    this.sgst = 0,
    this.igst = 0,
    this.customerGstin,
    this.customerAddress,
    this.shipToAddress,
    this.customerState,
    this.placeOfSupply,
    this.issuedAt,
    this.notes,
    this.createdAt,
  });

  final String id;
  final String invoiceNumber;
  final String orderId;
  final String customerName;
  final String? customerGstin;
  final InvoiceStatus status;
  final double subtotal;
  final double discountTotal;
  final double gstTotal;
  final double cgst;
  final double sgst;
  final double igst;
  final double total;
  final List<InvoiceLine> lines;
  final String? customerAddress;
  final String? shipToAddress;
  final String? customerState;
  final String? placeOfSupply;
  final DateTime? issuedAt;
  final String? notes;
  final DateTime? createdAt;

  bool get isInterState => igst > 0;

  factory Invoice.fromJson(Map<String, dynamic> j) => Invoice(
        id: j['id'] as String,
        invoiceNumber: (j['invoice_number'] as String?) ?? '',
        orderId: (j['order_id'] as String?) ?? '',
        customerName: (j['customer_name'] as String?) ?? '',
        customerGstin: j['customer_gstin'] as String?,
        status: InvoiceStatus.fromWire(j['status'] as String?),
        subtotal: _d(j['subtotal']),
        discountTotal: _d(j['discount_total']),
        gstTotal: _d(j['gst_total']),
        cgst: _d(j['cgst']),
        sgst: _d(j['sgst']),
        igst: _d(j['igst']),
        total: _d(j['total']),
        lines: (j['lines'] as List<dynamic>? ?? [])
            .map((e) => InvoiceLine.fromJson(e as Map<String, dynamic>))
            .toList(),
        customerAddress: j['customer_address'] as String?,
        shipToAddress: j['ship_to_address'] as String?,
        customerState: j['customer_state'] as String?,
        placeOfSupply: j['place_of_supply'] as String?,
        issuedAt: DateTime.tryParse(j['issued_at'] as String? ?? ''),
        notes: j['notes'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
