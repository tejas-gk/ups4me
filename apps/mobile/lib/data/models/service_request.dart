import '../../core/theme/tokens.dart';
import 'installation_job.dart' show CustomerBrief;

double? _toDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

/// Service-request status — mirrors backend `ServiceStatus` (SOW §22).
enum ServiceStatus {
  open('open', 'Open', StatusTone.info),
  assigned('assigned', 'Assigned', StatusTone.info),
  inspectionPending('inspection_pending', 'Inspection', StatusTone.warning),
  waitingApproval('waiting_approval', 'Awaiting approval', StatusTone.warning),
  partsPending('parts_pending', 'Parts pending', StatusTone.warning),
  inProgress('in_progress', 'In progress', StatusTone.warning),
  completed('completed', 'Completed', StatusTone.success),
  closed('closed', 'Closed', StatusTone.neutral),
  cancelled('cancelled', 'Cancelled', StatusTone.danger);

  const ServiceStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;

  static ServiceStatus fromWire(String? v) =>
      ServiceStatus.values.firstWhere((s) => s.wire == v, orElse: () => ServiceStatus.open);
}

/// Priority — mirrors backend `ServicePriority`.
enum ServicePriority {
  low('low', 'Low', StatusTone.neutral),
  medium('medium', 'Medium', StatusTone.info),
  high('high', 'High', StatusTone.warning),
  urgent('urgent', 'Urgent', StatusTone.danger);

  const ServicePriority(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;

  static ServicePriority fromWire(String? v) => ServicePriority.values
      .firstWhere((s) => s.wire == v, orElse: () => ServicePriority.medium);
}

/// Service type — mirrors backend `ServiceType`.
enum ServiceType {
  repair('repair', 'Repair'),
  warrantyClaim('warranty_claim', 'Warranty claim'),
  sparePart('spare_part', 'Spare part'),
  inspection('inspection', 'Inspection'),
  other('other', 'Other');

  const ServiceType(this.wire, this.label);
  final String wire;
  final String label;

  static ServiceType fromWire(String? v) =>
      ServiceType.values.firstWhere((s) => s.wire == v, orElse: () => ServiceType.repair);
}

/// Request source — mirrors backend `RequestSource`.
enum RequestSource {
  call('call', 'Call'),
  whatsapp('whatsapp', 'WhatsApp'),
  email('email', 'Email'),
  walkIn('walk_in', 'Walk-in');

  const RequestSource(this.wire, this.label);
  final String wire;
  final String label;

  static RequestSource fromWire(String? v) =>
      RequestSource.values.firstWhere((s) => s.wire == v, orElse: () => RequestSource.call);
}

/// Assigned technician summary (backend `TechnicianBrief`).
class ServiceTechnician {
  const ServiceTechnician({required this.id, required this.fullName});
  final String id;
  final String fullName;

  factory ServiceTechnician.fromJson(Map<String, dynamic> j) => ServiceTechnician(
        id: j['id'] as String,
        fullName: (j['full_name'] as String?) ?? '',
      );
}

class ServiceItem {
  const ServiceItem({this.productId, required this.description, this.quantity = 1});
  final String? productId;
  final String description;
  final int quantity;
  factory ServiceItem.fromJson(Map<String, dynamic> j) => ServiceItem(
        productId: j['product_id'] as String?,
        description: (j['description'] as String?) ?? 'Product',
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
      );
}

/// A service / support ticket — mirrors backend `ServiceRequestOut`.
class ServiceRequest {
  const ServiceRequest({
    required this.id,
    required this.serviceNumber,
    required this.status,
    required this.serviceType,
    required this.requestSource,
    required this.priority,
    required this.customer,
    this.orderId,
    this.coverageType = 'none',
    this.warrantyCoverage,
    this.items = const [],
    this.serviceAddress,
    this.contactName,
    this.contactPhone,
    this.invoiceId,
    this.overrideStatus = 'none',
    this.overrideAmount,
    this.serviceCategory,
    this.complaint,
    this.warrantyStatus,
    this.amcStatus,
    this.serialNumber,
    this.technician,
    this.technicianId,
    this.scheduledAt,
    this.technicianNotes,
    this.inspectionReport,
    this.estimateAmount,
    this.customerApproved,
    this.workPerformed,
    this.serviceCharge,
    this.partsCost,
    this.invoiceNumber,
    this.paymentStatus,
    this.rating,
    this.customerComments,
    this.resolution,
    this.nextFollowUp,
    this.createdAt,
    this.completedAt,
  });

  final String id;
  final String serviceNumber;
  final ServiceStatus status;
  final ServiceType serviceType;
  final RequestSource requestSource;
  final ServicePriority priority;
  final CustomerBrief customer;
  final String? orderId;
  final String coverageType;

  /// `onsite` | `offsite` when warranty-covered (technician visit vs unit brought in).
  final String? warrantyCoverage;
  final List<ServiceItem> items;
  final String? serviceAddress;
  final String? contactName;
  final String? contactPhone;
  final String? invoiceId;
  final String overrideStatus;
  final double? overrideAmount;
  final String? serviceCategory;
  final String? complaint;
  final String? warrantyStatus;
  final String? amcStatus;
  final String? serialNumber;
  final ServiceTechnician? technician;
  final String? technicianId;
  final DateTime? scheduledAt;
  final String? technicianNotes;
  final String? inspectionReport;
  final double? estimateAmount;
  final bool? customerApproved;
  final String? workPerformed;
  final double? serviceCharge;
  final double? partsCost;
  final String? invoiceNumber;
  final String? paymentStatus;
  final int? rating;
  final String? customerComments;
  final String? resolution;
  final DateTime? nextFollowUp;
  final DateTime? createdAt;
  final DateTime? completedAt;

  factory ServiceRequest.fromJson(Map<String, dynamic> j) => ServiceRequest(
        id: j['id'] as String,
        serviceNumber: (j['service_number'] as String?) ?? '',
        status: ServiceStatus.fromWire(j['status'] as String?),
        serviceType: ServiceType.fromWire(j['service_type'] as String?),
        requestSource: RequestSource.fromWire(j['request_source'] as String?),
        priority: ServicePriority.fromWire(j['priority'] as String?),
        customer: CustomerBrief.fromJson(j['customer'] as Map<String, dynamic>),
        orderId: j['order_id'] as String?,
        coverageType: (j['coverage_type'] as String?) ?? 'none',
        warrantyCoverage: j['warranty_coverage'] as String?,
        items: [
          for (final it in (j['items'] as List<dynamic>? ?? const []))
            ServiceItem.fromJson(it as Map<String, dynamic>)
        ],
        serviceAddress: j['service_address'] as String?,
        contactName: j['contact_name'] as String?,
        contactPhone: j['contact_phone'] as String?,
        invoiceId: j['invoice_id'] as String?,
        overrideStatus: (j['override_status'] as String?) ?? 'none',
        overrideAmount: _toDouble(j['override_amount']),
        serviceCategory: j['service_category'] as String?,
        complaint: j['complaint'] as String?,
        warrantyStatus: j['warranty_status'] as String?,
        amcStatus: j['amc_status'] as String?,
        serialNumber: j['serial_number'] as String?,
        technician: j['technician'] is Map<String, dynamic>
            ? ServiceTechnician.fromJson(j['technician'] as Map<String, dynamic>)
            : null,
        technicianId: j['technician_id'] as String?,
        scheduledAt: DateTime.tryParse(j['scheduled_at'] as String? ?? ''),
        technicianNotes: j['technician_notes'] as String?,
        inspectionReport: j['inspection_report'] as String?,
        estimateAmount: _toDouble(j['estimate_amount']),
        customerApproved: j['customer_approved'] as bool?,
        workPerformed: j['work_performed'] as String?,
        serviceCharge: _toDouble(j['service_charge']),
        partsCost: _toDouble(j['parts_cost']),
        invoiceNumber: j['invoice_number'] as String?,
        paymentStatus: j['payment_status'] as String?,
        rating: (j['rating'] as num?)?.toInt(),
        customerComments: j['customer_comments'] as String?,
        resolution: j['resolution'] as String?,
        nextFollowUp: DateTime.tryParse(j['next_follow_up'] as String? ?? ''),
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
        completedAt: DateTime.tryParse(j['completed_at'] as String? ?? ''),
      );
}
