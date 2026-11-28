/// A serial-tracked physical unit — mirrors backend `InventoryItemOut`.
class InventoryItem {
  const InventoryItem({
    required this.id,
    this.productId,
    required this.productName,
    this.ups4meSerial,
    this.vendorSerial,
    this.ownerFranchiseId,
    required this.status,
    this.vendorWarrantyMonths,
  });

  final String id;
  final String? productId;
  final String productName;
  final String? ups4meSerial;
  final String? vendorSerial;
  final String? ownerFranchiseId;
  final String status; // in_stock | reserved | in_transit | allocated | sold | returned
  final int? vendorWarrantyMonths;

  bool get isInStock => status == 'in_stock';

  factory InventoryItem.fromJson(Map<String, dynamic> j) => InventoryItem(
        id: j['id'] as String,
        productId: j['product_id'] as String?,
        productName: (j['product_name'] as String?) ?? '',
        ups4meSerial: j['ups4me_serial'] as String?,
        vendorSerial: j['vendor_serial'] as String?,
        ownerFranchiseId: j['owner_franchise_id'] as String?,
        status: (j['status'] as String?) ?? 'in_stock',
        vendorWarrantyMonths: (j['vendor_warranty_months'] as num?)?.toInt(),
      );
}
