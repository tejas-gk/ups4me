import '../../core/theme/tokens.dart';

/// Installation job status — mirrors backend `JobStatus`.
enum JobStatus {
  assigned('assigned', 'Assigned', StatusTone.info),
  siteVerified('site_verified', 'Site verified', StatusTone.info),
  inProgress('in_progress', 'In progress', StatusTone.warning),
  reportSubmitted('report_submitted', 'Report submitted', StatusTone.info),
  completed('completed', 'Completed', StatusTone.success),
  onHold('on_hold', 'On hold', StatusTone.neutral),
  cancelled('cancelled', 'Cancelled', StatusTone.danger);

  const JobStatus(this.wire, this.label, this.tone);

  final String wire;
  final String label;
  final StatusTone tone;

  static JobStatus fromWire(String? v) =>
      JobStatus.values.firstWhere((s) => s.wire == v, orElse: () => JobStatus.assigned);
}

/// Compact customer embedded in a job (backend `CustomerBrief`).
class CustomerBrief {
  const CustomerBrief({required this.id, required this.name, this.phone, this.siteAddress});

  final String id;
  final String name;
  final String? phone;
  final String? siteAddress;

  factory CustomerBrief.fromJson(Map<String, dynamic> j) => CustomerBrief(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        phone: j['phone'] as String?,
        siteAddress: j['site_address'] as String?,
      );
}

/// A per-product registered warranty on a job.
class WarrantyBrief {
  const WarrantyBrief({
    required this.id,
    required this.months,
    this.extendedMonths = 0,
    this.productId,
    this.productName,
    this.startDate,
    this.endDate,
    this.ups4meSerial,
    this.status = 'active',
  });

  final String id;
  final String? productId;
  final String? productName;
  final int months;
  final int extendedMonths;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? ups4meSerial;
  final String status;

  int get totalMonths => months + extendedMonths;

  factory WarrantyBrief.fromJson(Map<String, dynamic> j) => WarrantyBrief(
        id: (j['id'] as String?) ?? '',
        productId: j['product_id'] as String?,
        productName: j['product_name'] as String?,
        months: (j['months'] as num?)?.toInt() ?? 0,
        extendedMonths: (j['extended_months'] as num?)?.toInt() ?? 0,
        startDate: DateTime.tryParse(j['start_date'] as String? ?? ''),
        endDate: DateTime.tryParse(j['end_date'] as String? ?? ''),
        ups4meSerial: j['ups4me_serial'] as String?,
        status: (j['status'] as String?) ?? 'active',
      );
}

/// A product assigned to install on a job — mirrors backend `InstallationJobItemOut`.
class InstallationJobItem {
  const InstallationJobItem({this.productId, this.description, this.quantity = 1});
  final String? productId;
  final String? description;
  final int quantity;

  factory InstallationJobItem.fromJson(Map<String, dynamic> j) => InstallationJobItem(
        productId: j['product_id'] as String?,
        description: j['description'] as String?,
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
      );
}

/// An installation job — mirrors backend `InstallationJobOut`.
class InstallationJob {
  const InstallationJob({
    required this.id,
    required this.status,
    required this.customer,
    this.invoiceNumber,
    this.productName,
    this.siteAddress,
    this.slotStart,
    this.slotEnd,
    this.technicianId,
    this.technicianName,
    this.createdAt,
    this.completedAt,
    this.checklistTotal = 0,
    this.checklistDone = 0,
    this.hasReport = false,
    this.warranties = const [],
    this.items = const [],
  });

  final String id;
  final JobStatus status;
  final CustomerBrief customer;
  final String? invoiceNumber;
  final String? productName;
  final String? siteAddress;
  final DateTime? slotStart;
  final DateTime? slotEnd;
  final String? technicianId;
  final String? technicianName;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final int checklistTotal;
  final int checklistDone;
  final bool hasReport;
  final List<WarrantyBrief> warranties;
  final List<InstallationJobItem> items;

  bool get hasWarranties => warranties.isNotEmpty;

  String? get effectiveSiteAddress =>
      (siteAddress != null && siteAddress!.isNotEmpty) ? siteAddress : customer.siteAddress;

  bool get checklistDoneAll => checklistTotal > 0 && checklistDone >= checklistTotal;

  factory InstallationJob.fromJson(Map<String, dynamic> j) => InstallationJob(
        id: j['id'] as String,
        status: JobStatus.fromWire(j['status'] as String?),
        customer: CustomerBrief.fromJson(j['customer'] as Map<String, dynamic>),
        invoiceNumber: j['invoice_number'] as String?,
        productName: j['product_name'] as String?,
        siteAddress: j['site_address'] as String?,
        slotStart: DateTime.tryParse(j['slot_start'] as String? ?? ''),
        slotEnd: DateTime.tryParse(j['slot_end'] as String? ?? ''),
        technicianId: j['technician_id'] as String?,
        technicianName: j['technician_name'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
        completedAt: DateTime.tryParse(j['completed_at'] as String? ?? ''),
        checklistTotal: (j['checklist_total'] as num?)?.toInt() ?? 0,
        checklistDone: (j['checklist_done'] as num?)?.toInt() ?? 0,
        hasReport: (j['has_report'] as bool?) ?? false,
        warranties: [
          for (final w in (j['warranties'] as List? ?? const []))
            WarrantyBrief.fromJson(w as Map<String, dynamic>),
        ],
        items: [
          for (final it in (j['items'] as List? ?? const []))
            InstallationJobItem.fromJson(it as Map<String, dynamic>),
        ],
      );
}
