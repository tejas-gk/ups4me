double? _optMoney(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

/// A catalog product — mirrors backend `ProductOut`.
class Product {
  const Product({
    required this.id,
    required this.code,
    required this.name,
    required this.mrp,
    this.productTypeId,
    this.model,
    this.gstPercent,
    this.warrantyMonths = 24,
    this.currentStock = 0,
    this.isOwnBrand = true,
    this.brand,
    this.description,
    this.vendorWarrantyMonths,
    this.warrantyCoverage = 'onsite',
    this.warrantyDiscountPercent,
    this.amcDiscountPercent,
    this.values = const {},
  });

  final String id;
  final String code;
  final String name;
  final double mrp;
  final String? productTypeId;
  final String? model;
  /// Null → use the company-wide GST rate at pricing time.
  final double? gstPercent;
  final int warrantyMonths;
  final int currentStock;
  final bool isOwnBrand;
  final String? brand;
  final String? description;
  final int? vendorWarrantyMonths;

  /// Warranty rule: `onsite` (technician visits) | `offsite` (unit brought in).
  /// Copied onto each warranty registered for this product.
  final String warrantyCoverage;

  /// Spare-part billing discounts (0–100) chosen by the service's coverage.
  final double? warrantyDiscountPercent;
  final double? amcDiscountPercent;
  final Map<String, dynamic> values;

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'] as String,
        code: (j['code'] as String?) ?? '',
        name: (j['name'] as String?) ?? '',
        mrp: (j['mrp'] as num?)?.toDouble() ?? 0,
        productTypeId: j['product_type_id'] as String?,
        model: j['model'] as String?,
        gstPercent: (j['gst_percent'] as num?)?.toDouble(),
        warrantyMonths: (j['warranty_months'] as num?)?.toInt() ?? 24,
        currentStock: (j['current_stock'] as num?)?.toInt() ?? 0,
        isOwnBrand: (j['is_own_brand'] as bool?) ?? true,
        brand: j['brand'] as String?,
        description: j['description'] as String?,
        vendorWarrantyMonths: (j['vendor_warranty_months'] as num?)?.toInt(),
        warrantyCoverage: (j['warranty_coverage'] as String?) ?? 'onsite',
        warrantyDiscountPercent: _optMoney(j['warranty_discount_percent']),
        amcDiscountPercent: _optMoney(j['amc_discount_percent']),
        values: (j['values'] as Map<String, dynamic>?) ?? const {},
      );
}
