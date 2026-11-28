import '../../core/theme/tokens.dart';

/// Dispatch lifecycle — mirrors backend `DispatchStatus`.
enum DispatchStatus {
  requested('requested', 'Requested', StatusTone.warning),
  approved('approved', 'Approved', StatusTone.info),
  dispatched('dispatched', 'Dispatched', StatusTone.info),
  received('received', 'Received', StatusTone.success),
  cancelled('cancelled', 'Cancelled', StatusTone.neutral);

  const DispatchStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;
  static DispatchStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => DispatchStatus.requested);
}

class DispatchLine {
  const DispatchLine({
    this.productId,
    required this.productName,
    required this.requestedQty,
    required this.fulfilledQty,
  });

  final String? productId;
  final String productName;
  final int requestedQty;
  final int fulfilledQty;

  factory DispatchLine.fromJson(Map<String, dynamic> j) => DispatchLine(
        productId: j['product_id'] as String?,
        productName: (j['product_name'] as String?) ?? '',
        requestedQty: (j['requested_qty'] as num?)?.toInt() ?? 0,
        fulfilledQty: (j['fulfilled_qty'] as num?)?.toInt() ?? 0,
      );
}

/// A HO→franchisee stock transfer — mirrors backend `DispatchOrderOut`.
class DispatchOrder {
  const DispatchOrder({
    required this.id,
    required this.dispatchNumber,
    required this.franchiseId,
    required this.status,
    this.courierName,
    this.transporterName,
    this.transportNumber,
    this.expectedDelivery,
    this.receivedBy,
    this.dispatchedAt,
    this.receivedAt,
    this.lines = const [],
    this.createdAt,
    this.assignedExecutiveId,
    this.assignedExecutiveName,
    this.receiveExecutiveId,
    this.receiveExecutiveName,
    this.direct = false,
  });

  final String id;
  final String dispatchNumber;
  final String franchiseId;
  final DispatchStatus status;
  final String? courierName;
  final String? transporterName;
  final String? transportNumber;
  final DateTime? expectedDelivery;
  final String? receivedBy;
  final DateTime? dispatchedAt;
  final DateTime? receivedAt;
  final List<DispatchLine> lines;
  final DateTime? createdAt;

  /// Warehouse executive assigned (on web) to ship this dispatch.
  final String? assignedExecutiveId;
  final String? assignedExecutiveName;

  /// Franchise executive assigned (on web) to receive this dispatch.
  final String? receiveExecutiveId;
  final String? receiveExecutiveName;

  /// Warehouse-initiated (direct) dispatch: born APPROVED, so it never passes
  /// an approval step and stays cancellable until it actually ships.
  final bool direct;

  factory DispatchOrder.fromJson(Map<String, dynamic> j) => DispatchOrder(
        id: j['id'] as String,
        dispatchNumber: (j['dispatch_number'] as String?) ?? '',
        franchiseId: (j['franchise_id'] as String?) ?? '',
        status: DispatchStatus.fromWire(j['status'] as String?),
        courierName: j['courier_name'] as String?,
        transporterName: j['transporter_name'] as String?,
        transportNumber: j['transport_number'] as String?,
        expectedDelivery: DateTime.tryParse(j['expected_delivery'] as String? ?? ''),
        receivedBy: j['received_by'] as String?,
        dispatchedAt: DateTime.tryParse(j['dispatched_at'] as String? ?? ''),
        receivedAt: DateTime.tryParse(j['received_at'] as String? ?? ''),
        assignedExecutiveId: j['assigned_executive_id'] as String?,
        assignedExecutiveName: j['assigned_executive_name'] as String?,
        receiveExecutiveId: j['receive_executive_id'] as String?,
        receiveExecutiveName: j['receive_executive_name'] as String?,
        direct: (j['direct'] as bool?) ?? false,
        lines: [
          for (final l in (j['lines'] as List<dynamic>? ?? const []))
            DispatchLine.fromJson(l as Map<String, dynamic>)
        ],
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
