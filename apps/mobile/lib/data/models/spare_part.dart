import '../../core/theme/tokens.dart';

/// Parse a JSON number that the backend may serialize as a string (Pydantic
/// serializes `Decimal` to a JSON string).
double _money(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

/// Status of a spare-part request — mirrors backend `SparePartRequestStatus`.
enum SparePartStatus {
  pending('pending', 'Pending', StatusTone.warning),
  approved('approved', 'Approved', StatusTone.info),
  fulfilled('fulfilled', 'Fulfilled', StatusTone.success),
  rejected('rejected', 'Rejected', StatusTone.danger),
  cancelled('cancelled', 'Cancelled', StatusTone.neutral);

  const SparePartStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;

  static SparePartStatus fromWire(String? v) =>
      SparePartStatus.values.firstWhere((s) => s.wire == v, orElse: () => SparePartStatus.pending);
}

/// One line on a spare-part request.
class SparePartItem {
  const SparePartItem({
    required this.id,
    this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
  });
  final String id;
  final String? productId;
  final String productName;
  final int quantity;
  final double unitPrice;

  factory SparePartItem.fromJson(Map<String, dynamic> j) => SparePartItem(
        id: j['id'] as String,
        productId: j['product_id'] as String?,
        productName: (j['product_name'] as String?) ?? '',
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        unitPrice: _money(j['unit_price']),
      );
}

/// A technician's spare-part request — mirrors backend `SparePartRequestOut`.
class SparePartRequest {
  const SparePartRequest({
    required this.id,
    required this.serviceRequestId,
    required this.franchiseId,
    required this.status,
    this.note,
    this.decisionNote,
    this.items = const [],
    this.createdAt,
  });
  final String id;
  final String serviceRequestId;
  final String franchiseId;
  final SparePartStatus status;
  final String? note;
  final String? decisionNote;
  final List<SparePartItem> items;
  final DateTime? createdAt;

  double get total => items.fold(0, (s, i) => s + i.unitPrice * i.quantity);

  factory SparePartRequest.fromJson(Map<String, dynamic> j) => SparePartRequest(
        id: j['id'] as String,
        serviceRequestId: j['service_request_id'] as String,
        franchiseId: j['franchise_id'] as String,
        status: SparePartStatus.fromWire(j['status'] as String?),
        note: j['note'] as String?,
        decisionNote: j['decision_note'] as String?,
        items: [
          for (final e in (j['items'] as List<dynamic>? ?? const []))
            SparePartItem.fromJson(e as Map<String, dynamic>)
        ],
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}

/// A faulty-part return — mirrors backend `SparePartReturnOut`.
class SparePartReturn {
  const SparePartReturn({
    required this.id,
    this.serviceRequestId,
    required this.franchiseId,
    this.productId,
    required this.name,
    this.description,
    this.serial,
    required this.fault,
    required this.status,
    this.createdAt,
  });
  final String id;
  final String? serviceRequestId;
  final String franchiseId;
  final String? productId;
  final String name;
  final String? description;
  final String? serial;
  final String fault;
  final String status; // pending | accepted
  final DateTime? createdAt;

  factory SparePartReturn.fromJson(Map<String, dynamic> j) => SparePartReturn(
        id: j['id'] as String,
        serviceRequestId: j['service_request_id'] as String?,
        franchiseId: j['franchise_id'] as String,
        productId: j['product_id'] as String?,
        name: (j['name'] as String?) ?? '',
        description: j['description'] as String?,
        serial: j['serial'] as String?,
        fault: (j['fault'] as String?) ?? '',
        status: (j['status'] as String?) ?? 'pending',
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
