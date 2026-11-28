import '../../core/theme/tokens.dart';

/// Note 13: damage/shortage claims require an unboxing video (upload deferred).
/// Shown at dispatch + delivery so staff can relay it to the customer.
const String kUnboxingClaimPolicy =
    'Damage or shortage claims are accepted only with a complete, unedited unboxing '
    'video recorded while opening the sealed package. Advise the customer to record '
    'the full unboxing before installation.';

enum PaymentStatus {
  unpaid('unpaid', 'Unpaid', StatusTone.neutral),
  credit('credit', 'Credit', StatusTone.warning),
  paid('paid', 'Paid', StatusTone.success);

  const PaymentStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;
  static PaymentStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => PaymentStatus.unpaid);
}

enum DispatchStatus {
  pending('pending', 'Dispatch pending', StatusTone.neutral),
  dispatched('dispatched', 'Dispatched', StatusTone.info),
  inTransit('in_transit', 'In transit', StatusTone.info),
  delivered('delivered', 'Delivered', StatusTone.success);

  const DispatchStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;
  static DispatchStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => DispatchStatus.pending);
}

enum PackingStatus {
  notStarted('not_started', 'Not packed', StatusTone.neutral),
  packed('packed', 'Packed', StatusTone.success);

  const PackingStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;
  static PackingStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => PackingStatus.notStarted);
}

enum InstallStatus {
  notRequired('not_required', 'Not required', StatusTone.neutral),
  pending('pending', 'Not scheduled', StatusTone.neutral),
  scheduled('scheduled', 'Scheduled', StatusTone.info),
  completed('completed', 'Completed', StatusTone.success);

  const InstallStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;
  static InstallStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => InstallStatus.pending);
}

enum DeliveryType {
  self('self', 'Self pickup'),
  thirdParty('third_party', 'Third-party courier'),
  companyDispatched('company_dispatched', 'Company dispatched');

  const DeliveryType(this.wire, this.label);
  final String wire;
  final String label;
  static DeliveryType? fromWire(String? v) {
    for (final t in values) {
      if (t.wire == v) return t;
    }
    return null;
  }
}

/// One recorded payment against an order — mirrors backend `OrderPaymentOut`.
class OrderPayment {
  const OrderPayment({
    required this.id,
    required this.paidOn,
    required this.paymentType,
    required this.amount,
    this.createdAt,
  });

  final String id;
  final DateTime paidOn;
  final String paymentType; // partial | full
  final double amount;
  final DateTime? createdAt;

  factory OrderPayment.fromJson(Map<String, dynamic> j) => OrderPayment(
        id: j['id'] as String,
        paidOn: DateTime.tryParse(j['paid_on'] as String? ?? '') ?? DateTime.now(),
        paymentType: (j['payment_type'] as String?) ?? 'partial',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}

/// One physical unit's serial entry on the order serial sheet (mutable while editing).
class OrderSerialUnit {
  OrderSerialUnit({required this.unitIndex, this.ups4meSerial, this.vendorSerial, this.auto = false});
  final int unitIndex;
  String? ups4meSerial;
  String? vendorSerial;
  /// Suggested from the franchise's serial-tracked stock (not yet saved).
  final bool auto;

  factory OrderSerialUnit.fromJson(Map<String, dynamic> j) => OrderSerialUnit(
        unitIndex: (j['unit_index'] as num?)?.toInt() ?? 0,
        ups4meSerial: j['ups4me_serial'] as String?,
        vendorSerial: j['vendor_serial'] as String?,
        auto: (j['auto'] as bool?) ?? false,
      );
}

class OrderSerialLine {
  OrderSerialLine({
    this.productId,
    required this.productName,
    required this.isOwnBrand,
    required this.quantity,
    required this.units,
  });
  final String? productId;
  final String productName;
  final bool isOwnBrand;
  final int quantity;
  final List<OrderSerialUnit> units;

  factory OrderSerialLine.fromJson(Map<String, dynamic> j) => OrderSerialLine(
        productId: j['product_id'] as String?,
        productName: (j['product_name'] as String?) ?? 'Product',
        isOwnBrand: (j['is_own_brand'] as bool?) ?? true,
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        units: [
          for (final u in (j['units'] as List? ?? const []))
            OrderSerialUnit.fromJson(u as Map<String, dynamic>),
        ],
      );
}

class OrderSerialSheet {
  const OrderSerialSheet({required this.invoiced, required this.complete, required this.lines});
  final bool invoiced;
  final bool complete;
  final List<OrderSerialLine> lines;

  factory OrderSerialSheet.fromJson(Map<String, dynamic> j) => OrderSerialSheet(
        invoiced: (j['invoiced'] as bool?) ?? false,
        complete: (j['complete'] as bool?) ?? false,
        lines: [
          for (final l in (j['lines'] as List? ?? const []))
            OrderSerialLine.fromJson(l as Map<String, dynamic>),
        ],
      );
}

/// A delivery photo/signature attached to an order — mirrors backend `OrderMediaOut`.
class OrderMedia {
  const OrderMedia({
    required this.id,
    required this.kind,
    required this.contentType,
    this.caption,
    this.createdAt,
  });

  final String id;
  final String kind; // cargo_photo | ack_signature | pod_photo | receiver_signature
  final String contentType;
  final String? caption;
  final DateTime? createdAt;

  factory OrderMedia.fromJson(Map<String, dynamic> j) => OrderMedia(
        id: j['id'] as String,
        kind: (j['kind'] as String?) ?? '',
        contentType: (j['content_type'] as String?) ?? 'image/png',
        caption: j['caption'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}

/// An order — mirrors backend `OrderOut`.
class Order {
  const Order({
    required this.id,
    required this.orderNumber,
    required this.customerId,
    required this.customerName,
    required this.orderType,
    required this.totalAmount,
    required this.paymentStatus,
    required this.dispatchStatus,
    required this.installationStatus,
    this.amountPaid = 0,
    this.assignedServiceManagerId,
    this.assignedServiceManagerName,
    this.assignedLogisticsExecutiveId,
    this.assignedLogisticsExecutiveName,
    this.escalated = false,
    this.escalatedAt,
    this.escalationNote,
    this.franchiseId,
    this.franchiseName,
    this.ownerId,
    this.ownerName,
    this.transferred = false,
    this.handledBy,
    this.lastAction,
    this.lastActionBy,
    this.lastActionAt,
    this.installationJobId,
    this.quotationId,
    this.notes,
    this.deliveryCommittedOn,
    this.deliveredOn,
    this.packingStatus = PackingStatus.notStarted,
    this.deliveryType,
    this.courierName,
    this.transporterName,
    this.transportNumber,
    this.shippingAddress,
    this.transportName,
    this.trackingNo,
    this.dispatchedOn,
    this.expectedDeliveryOn,
    this.receivedBy,
    this.damageShortageReport,
    this.customerRemarks,
    this.createdAt,
  });

  final String id;
  final String orderNumber;
  final String customerId;
  final String customerName;
  final String orderType; // cash | credit
  final double totalAmount;
  final double amountPaid;
  final String? assignedServiceManagerId;
  final String? assignedServiceManagerName;
  // The logistics executive running this order's delivery (assigned by the handler).
  final String? assignedLogisticsExecutiveId;
  final String? assignedLogisticsExecutiveName;
  // Escalation — customer support flagged the order for the handler's attention.
  final bool escalated;
  final DateTime? escalatedAt;
  final String? escalationNote;
  // Owning franchise (franchiseName is only populated for all-franchises viewers).
  final String? franchiseId;
  final String? franchiseName;
  // Ownership + transfer to the service team (post-order hierarchy).
  final String? ownerId; // the user who created/handled the order pre-transfer
  final String? ownerName;
  final bool transferred; // true once handed off to a service manager
  final String? handledBy; // who currently handles it (the service team)
  final String? lastAction;
  final String? lastActionBy;
  final DateTime? lastActionAt;
  final PaymentStatus paymentStatus;
  final DispatchStatus dispatchStatus;
  final InstallStatus installationStatus;
  final String? installationJobId;
  final String? quotationId;
  final String? notes;
  final DateTime? deliveryCommittedOn;
  final DateTime? deliveredOn;
  // Packing & dispatch coordination (SOW §6.1)
  final PackingStatus packingStatus;
  // Delivery configuration (SOW §6)
  final String? deliveryType; // self | third_party | company_dispatched
  final String? courierName;
  final String? transporterName;
  final String? transportNumber;
  final String? shippingAddress;
  final String? transportName;
  final String? trackingNo;
  final DateTime? dispatchedOn;
  final DateTime? expectedDeliveryOn;
  // Delivery confirmation (SOW §6.2)
  final String? receivedBy;
  final String? damageShortageReport;
  final String? customerRemarks;
  final DateTime? createdAt;

  bool get hasInstallation => installationJobId != null;
  double get amountDue => (totalAmount - amountPaid).clamp(0, double.infinity);
  DeliveryType? get delivery => DeliveryType.fromWire(deliveryType);

  /// True when delivered on or before the promised date. Null if not yet delivered.
  bool? get deliveredOnTime {
    if (deliveredOn == null || deliveryCommittedOn == null) return null;
    return !deliveredOn!.isAfter(deliveryCommittedOn!);
  }

  factory Order.fromJson(Map<String, dynamic> j) => Order(
        id: j['id'] as String,
        orderNumber: (j['order_number'] as String?) ?? '',
        customerId: (j['customer_id'] as String?) ?? '',
        customerName: (j['customer_name'] as String?) ?? '',
        orderType: (j['order_type'] as String?) ?? 'cash',
        totalAmount: (j['total_amount'] as num?)?.toDouble() ?? 0,
        amountPaid: (j['amount_paid'] as num?)?.toDouble() ?? 0,
        assignedServiceManagerId: j['assigned_service_manager_id'] as String?,
        assignedServiceManagerName: j['assigned_service_manager_name'] as String?,
        assignedLogisticsExecutiveId: j['assigned_logistics_executive_id'] as String?,
        assignedLogisticsExecutiveName: j['assigned_logistics_executive_name'] as String?,
        escalated: (j['escalated'] as bool?) ?? false,
        escalatedAt: DateTime.tryParse(j['escalated_at'] as String? ?? ''),
        escalationNote: j['escalation_note'] as String?,
        franchiseId: j['franchise_id'] as String?,
        franchiseName: j['franchise_name'] as String?,
        ownerId: j['owner_id'] as String?,
        ownerName: j['owner_name'] as String?,
        transferred: (j['transferred'] as bool?) ?? false,
        handledBy: j['handled_by'] as String?,
        lastAction: j['last_action'] as String?,
        lastActionBy: j['last_action_by'] as String?,
        lastActionAt: DateTime.tryParse(j['last_action_at'] as String? ?? ''),
        paymentStatus: PaymentStatus.fromWire(j['payment_status'] as String?),
        dispatchStatus: DispatchStatus.fromWire(j['dispatch_status'] as String?),
        installationStatus: InstallStatus.fromWire(j['installation_status'] as String?),
        installationJobId: j['installation_job_id'] as String?,
        quotationId: j['quotation_id'] as String?,
        notes: j['notes'] as String?,
        deliveryCommittedOn: DateTime.tryParse(j['delivery_committed_on'] as String? ?? ''),
        deliveredOn: DateTime.tryParse(j['delivered_on'] as String? ?? ''),
        packingStatus: PackingStatus.fromWire(j['packing_status'] as String?),
        deliveryType: j['delivery_type'] as String?,
        courierName: j['courier_name'] as String?,
        transporterName: j['transporter_name'] as String?,
        transportNumber: j['transport_number'] as String?,
        shippingAddress: j['shipping_address'] as String?,
        transportName: j['transport_name'] as String?,
        trackingNo: j['tracking_no'] as String?,
        dispatchedOn: DateTime.tryParse(j['dispatched_on'] as String? ?? ''),
        expectedDeliveryOn: DateTime.tryParse(j['expected_delivery_on'] as String? ?? ''),
        receivedBy: j['received_by'] as String?,
        damageShortageReport: j['damage_shortage_report'] as String?,
        customerRemarks: j['customer_remarks'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
