/// One installed/not-installed product on a commissioning report, plus its dynamic
/// readings — mirrors backend `ReportItemOut`. Mutable while editing.
class ReportItem {
  ReportItem({
    this.productId,
    this.description,
    this.installed = true,
    this.installedQty = 1,
    this.notInstalledReason,
    Map<String, dynamic>? readings,
  }) : readings = readings ?? {};

  final String? productId;
  final String? description;
  bool installed;
  int installedQty;
  String? notInstalledReason;
  Map<String, dynamic> readings;

  factory ReportItem.fromJson(Map<String, dynamic> j) => ReportItem(
        productId: j['product_id'] as String?,
        description: j['description'] as String?,
        installed: (j['installed'] as bool?) ?? true,
        installedQty: (j['installed_qty'] as num?)?.toInt() ?? 1,
        notInstalledReason: j['not_installed_reason'] as String?,
        readings: Map<String, dynamic>.from(j['readings'] as Map? ?? const {}),
      );

  Map<String, dynamic> toJson() => {
        if (productId != null) 'product_id': productId,
        'installed': installed,
        'installed_qty': installedQty,
        if (notInstalledReason != null && notInstalledReason!.isNotEmpty)
          'not_installed_reason': notInstalledReason,
        'readings': readings,
      };
}

/// The commissioning report — mirrors backend `ReportOut`.
class InstallationReport {
  const InstallationReport({this.id, this.remarks, this.commissionedAt, this.items = const []});

  final String? id;
  final String? remarks;
  final DateTime? commissionedAt;
  final List<ReportItem> items;

  factory InstallationReport.fromJson(Map<String, dynamic> j) => InstallationReport(
        id: j['id'] as String?,
        remarks: j['remarks'] as String?,
        commissionedAt: DateTime.tryParse(j['commissioned_at'] as String? ?? ''),
        items: [
          for (final it in (j['items'] as List? ?? const []))
            ReportItem.fromJson(it as Map<String, dynamic>),
        ],
      );
}
