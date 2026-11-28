/// A registered warranty (mirrors backend `WarrantyOut`).
class Warranty {
  const Warranty({
    required this.id,
    required this.months,
    this.extendedMonths = 0,
    this.totalMonths = 0,
    this.coverageType = 'onsite',
    this.productName,
    this.ups4meSerial,
    this.startDate,
    this.endDate,
    this.status = 'active',
    this.registeredAt,
    this.customerName,
  });

  final String id;
  final int months;
  final int extendedMonths;
  final int totalMonths;
  final String coverageType;
  final String? productName;
  final String? ups4meSerial;
  final DateTime? startDate;
  final DateTime? endDate;
  final String status;
  final DateTime? registeredAt;
  final String? customerName;

  bool get isActive => status.toLowerCase() == 'active';
  bool get isOnsite => coverageType == 'onsite';
  int get effectiveTotalMonths => totalMonths > 0 ? totalMonths : months + extendedMonths;

  factory Warranty.fromJson(Map<String, dynamic> j) => Warranty(
        id: j['id'] as String,
        months: (j['months'] as num?)?.toInt() ?? 0,
        extendedMonths: (j['extended_months'] as num?)?.toInt() ?? 0,
        totalMonths: (j['total_months'] as num?)?.toInt() ?? 0,
        coverageType: (j['coverage_type'] as String?) ?? 'onsite',
        productName: j['product_name'] as String?,
        ups4meSerial: j['ups4me_serial'] as String?,
        startDate: DateTime.tryParse(j['start_date'] as String? ?? ''),
        endDate: DateTime.tryParse(j['end_date'] as String? ?? ''),
        status: (j['status'] as String?) ?? 'active',
        registeredAt: DateTime.tryParse(j['registered_at'] as String? ?? ''),
        customerName: j['customer_name'] as String?,
      );
}
