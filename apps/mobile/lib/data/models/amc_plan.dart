/// An admin-configured AMC plan — mirrors backend `AMCPlanOut`.
class AmcPlanConfig {
  const AmcPlanConfig({
    required this.id,
    required this.name,
    this.months = 12,
    this.visitsIncluded = 0,
    this.cost = 0,
    this.isActive = true,
  });

  final String id;
  final String name;
  final int months;
  final int visitsIncluded;
  final double cost;
  final bool isActive;

  factory AmcPlanConfig.fromJson(Map<String, dynamic> j) => AmcPlanConfig(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        months: (j['months'] as num?)?.toInt() ?? 12,
        visitsIncluded: (j['visits_included'] as num?)?.toInt() ?? 0,
        cost: (j['cost'] as num?)?.toDouble() ?? 0,
        isActive: (j['is_active'] as bool?) ?? true,
      );
}
