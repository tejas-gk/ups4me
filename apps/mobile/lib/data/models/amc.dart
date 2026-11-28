import '../../core/theme/tokens.dart';

/// AMC plan — mirrors backend `AMCPlanType`.
enum AmcPlan {
  standard('standard', 'Standard (1 yr)'),
  comprehensive('comprehensive', 'Comprehensive (1 yr)'),
  threeYear('three_year', '3-Year');

  const AmcPlan(this.wire, this.label);
  final String wire;
  final String label;
  static AmcPlan fromWire(String? v) =>
      values.firstWhere((p) => p.wire == v, orElse: () => AmcPlan.standard);
}

/// AMC contract status — mirrors backend `AMCStatus`.
enum AmcStatus {
  active('active', 'Active', StatusTone.success),
  expired('expired', 'Expired', StatusTone.danger),
  renewed('renewed', 'Renewed', StatusTone.info),
  cancelled('cancelled', 'Cancelled', StatusTone.neutral);

  const AmcStatus(this.wire, this.label, this.tone);
  final String wire;
  final String label;
  final StatusTone tone;
  static AmcStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => AmcStatus.active);
}

/// A logged preventive-maintenance visit — mirrors backend `AMCVisitOut`.
class AmcVisit {
  const AmcVisit({
    required this.id,
    required this.visitedOn,
    this.summary,
    this.serviceRequestId,
    this.technicianId,
    this.createdAt,
  });

  final String id;
  final DateTime? visitedOn;
  final String? summary;
  final String? serviceRequestId;
  final String? technicianId;
  final DateTime? createdAt;

  factory AmcVisit.fromJson(Map<String, dynamic> j) => AmcVisit(
        id: j['id'] as String,
        visitedOn: DateTime.tryParse(j['visited_on'] as String? ?? ''),
        summary: j['summary'] as String?,
        serviceRequestId: j['service_request_id'] as String?,
        technicianId: j['technician_id'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}

/// Parse a JSON number that may arrive as a `num` or a `Decimal` string.
double _asDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? ''}') ?? 0;
}

/// The admin-configured plan a contract was sold from — mirrors backend
/// `AMCPlanBrief` (the authoritative terms nested on `AMCContractOut.plan`).
class AmcPlanBrief {
  const AmcPlanBrief({
    required this.id,
    required this.name,
    this.months = 0,
    this.visitsIncluded = 0,
    this.cost = 0,
  });

  final String id;
  final String name;
  final int months;
  final int visitsIncluded;
  final double cost;

  factory AmcPlanBrief.fromJson(Map<String, dynamic> j) => AmcPlanBrief(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        months: (j['months'] as num?)?.toInt() ?? 0,
        visitsIncluded: (j['visits_included'] as num?)?.toInt() ?? 0,
        cost: _asDouble(j['cost']),
      );
}

/// An annual maintenance contract — mirrors backend `AMCContractOut`.
class AmcContract {
  const AmcContract({
    required this.id,
    required this.contractNumber,
    required this.customerId,
    required this.plan,
    this.amcPlanId,
    this.planBrief,
    required this.status,
    required this.months,
    required this.visitsIncluded,
    required this.visitsUsed,
    required this.visitsRemaining,
    this.customerName,
    this.customerPhone,
    this.productName,
    this.ups4meSerial,
    this.warrantyId,
    this.amount = 0,
    this.paymentCompleted = false,
    this.invoiceId,
    this.startDate,
    this.endDate,
    this.notes,
    this.previousContractId,
    this.registeredAt,
    this.createdAt,
    this.visits = const [],
  });

  final String id;
  final String contractNumber;
  final String customerId;

  /// Legacy enum decoded from `plan_type` — kept for back-compat display only.
  final AmcPlan plan;

  /// The admin-configured plan this contract was sold from.
  final String? amcPlanId;

  /// Authoritative plan terms (name/months/visits/cost) when the API nests them.
  final AmcPlanBrief? planBrief;

  final AmcStatus status;
  final int months;
  final int visitsIncluded;
  final int visitsUsed;
  final int visitsRemaining;
  final String? customerName;
  final String? customerPhone;
  final String? productName;
  final String? ups4meSerial;
  final String? warrantyId;
  final double amount;
  final bool paymentCompleted;
  final String? invoiceId;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? notes;
  final String? previousContractId;
  final DateTime? registeredAt;
  final DateTime? createdAt;
  final List<AmcVisit> visits;

  /// Display name for the plan — the admin plan name when present, otherwise
  /// the legacy `plan_type` enum label.
  String get planLabel {
    final name = planBrief?.name;
    return (name != null && name.isNotEmpty) ? name : plan.label;
  }

  /// Active and within 30 days of expiry — the renewal window (SOW §9).
  bool get isExpiringSoon {
    final e = endDate;
    if (status != AmcStatus.active || e == null) return false;
    final days = e.difference(DateTime.now()).inDays;
    return days >= 0 && days <= 30;
  }

  factory AmcContract.fromJson(Map<String, dynamic> j) {
    final cust = j['customer'];
    return AmcContract(
      id: j['id'] as String,
      contractNumber: (j['contract_number'] as String?) ?? '',
      customerId: (j['customer_id'] as String?) ?? '',
      plan: AmcPlan.fromWire(j['plan_type'] as String?),
      amcPlanId: j['amc_plan_id'] as String?,
      planBrief: j['plan'] is Map<String, dynamic>
          ? AmcPlanBrief.fromJson(j['plan'] as Map<String, dynamic>)
          : null,
      status: AmcStatus.fromWire(j['status'] as String?),
      months: (j['months'] as num?)?.toInt() ?? 0,
      visitsIncluded: (j['visits_included'] as num?)?.toInt() ?? 0,
      visitsUsed: (j['visits_used'] as num?)?.toInt() ?? 0,
      visitsRemaining: (j['visits_remaining'] as num?)?.toInt() ?? 0,
      customerName: cust is Map<String, dynamic> ? cust['name'] as String? : null,
      customerPhone: cust is Map<String, dynamic> ? cust['phone'] as String? : null,
      productName: j['product_name'] as String?,
      ups4meSerial: j['ups4me_serial'] as String?,
      warrantyId: j['warranty_id'] as String?,
      // `amount` is a Decimal — Pydantic serialises it as a JSON string.
      amount: _asDouble(j['amount']),
      paymentCompleted: (j['payment_completed'] as bool?) ?? false,
      invoiceId: j['invoice_id'] as String?,
      startDate: DateTime.tryParse(j['start_date'] as String? ?? ''),
      endDate: DateTime.tryParse(j['end_date'] as String? ?? ''),
      notes: j['notes'] as String?,
      previousContractId: j['previous_contract_id'] as String?,
      registeredAt: DateTime.tryParse(j['registered_at'] as String? ?? ''),
      createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      visits: (j['visits'] as List<dynamic>? ?? [])
          .map((e) => AmcVisit.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// AMC status counts + expiring/expired totals — mirrors `AMCSummaryOut`.
class AmcSummary {
  const AmcSummary({
    required this.active,
    required this.expiringSoon,
    required this.expired,
    required this.total,
  });

  final int active;
  final int expiringSoon;
  final int expired;
  final int total;

  factory AmcSummary.fromJson(Map<String, dynamic> j) => AmcSummary(
        active: (j['active'] as num?)?.toInt() ?? 0,
        expiringSoon: (j['expiring_soon'] as num?)?.toInt() ?? 0,
        expired: (j['expired'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
      );
}
