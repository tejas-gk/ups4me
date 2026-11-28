/// A per-franchise stock level — mirrors backend `StockLevelOut`.
class StockLevel {
  const StockLevel({
    required this.id,
    required this.franchiseId,
    required this.productId,
    required this.quantity,
    required this.productCode,
    required this.productName,
  });

  final String id;
  final String franchiseId;
  final String productId;
  final int quantity;
  final String productCode;
  final String productName;

  factory StockLevel.fromJson(Map<String, dynamic> j) {
    final p = j['product'] as Map<String, dynamic>? ?? const {};
    return StockLevel(
      id: j['id'] as String,
      franchiseId: (j['franchise_id'] as String?) ?? '',
      productId: (j['product_id'] as String?) ?? '',
      quantity: (j['quantity'] as num?)?.toInt() ?? 0,
      productCode: (p['code'] as String?) ?? '',
      productName: (p['name'] as String?) ?? '',
    );
  }
}

/// Warehouse fulfilment view — mirrors backend `DemandOut`.
class StockDemand {
  const StockDemand({required this.centralLow, required this.franchiseLow});
  final List<CentralDemandRow> centralLow;
  final List<FranchiseDemandRow> franchiseLow;

  factory StockDemand.fromJson(Map<String, dynamic> j) => StockDemand(
        centralLow: [
          for (final e in (j['central_low'] as List<dynamic>? ?? []))
            CentralDemandRow.fromJson(e as Map<String, dynamic>),
        ],
        franchiseLow: [
          for (final e in (j['franchise_low'] as List<dynamic>? ?? []))
            FranchiseDemandRow.fromJson(e as Map<String, dynamic>),
        ],
      );
}

class CentralDemandRow {
  const CentralDemandRow(this.productId, this.productName, this.centralStock);
  final String productId;
  final String productName;
  final int centralStock;
  factory CentralDemandRow.fromJson(Map<String, dynamic> j) => CentralDemandRow(
        (j['product_id'] as String?) ?? '',
        (j['product_name'] as String?) ?? '',
        (j['central_stock'] as num?)?.toInt() ?? 0,
      );
}

class FranchiseDemandRow {
  const FranchiseDemandRow(this.franchiseId, this.franchiseName, this.productId, this.productName, this.onHand);
  final String franchiseId;
  final String franchiseName;
  final String productId;
  final String productName;
  final int onHand;
  factory FranchiseDemandRow.fromJson(Map<String, dynamic> j) => FranchiseDemandRow(
        (j['franchise_id'] as String?) ?? '',
        (j['franchise_name'] as String?) ?? '',
        (j['product_id'] as String?) ?? '',
        (j['product_name'] as String?) ?? '',
        (j['on_hand'] as num?)?.toInt() ?? 0,
      );
}
