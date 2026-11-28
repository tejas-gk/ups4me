// Sale Registry rows — mirror backend SaleRegistryRow / SaleRegistryCustomerRow.

class SaleRegistryRow {
  const SaleRegistryRow({
    required this.productId,
    required this.code,
    required this.name,
    this.typeName,
    required this.unitsSold,
  });

  final String productId;
  final String code;
  final String name;
  final String? typeName;
  final int unitsSold;

  factory SaleRegistryRow.fromJson(Map<String, dynamic> j) => SaleRegistryRow(
        productId: j['product_id'] as String,
        code: (j['code'] as String?) ?? '',
        name: (j['name'] as String?) ?? '',
        typeName: j['type_name'] as String?,
        unitsSold: (j['units_sold'] as num?)?.toInt() ?? 0,
      );
}

class SaleRegistryCustomerRow {
  const SaleRegistryCustomerRow({
    required this.customerId,
    this.code,
    required this.name,
    this.phone,
    required this.units,
    required this.inWarranty,
    required this.amcActive,
    this.latestOrderNumber,
    this.latestInvoiceNumber,
  });

  final String customerId;
  final String? code;
  final String name;
  final String? phone;
  final int units;
  final bool inWarranty;
  final bool amcActive;
  final String? latestOrderNumber;
  final String? latestInvoiceNumber;

  factory SaleRegistryCustomerRow.fromJson(Map<String, dynamic> j) => SaleRegistryCustomerRow(
        customerId: j['customer_id'] as String,
        code: j['code'] as String?,
        name: (j['name'] as String?) ?? '',
        phone: j['phone'] as String?,
        units: (j['units'] as num?)?.toInt() ?? 0,
        inWarranty: (j['in_warranty'] as bool?) ?? false,
        amcActive: (j['amc_active'] as bool?) ?? false,
        latestOrderNumber: j['latest_order_number'] as String?,
        latestInvoiceNumber: j['latest_invoice_number'] as String?,
      );
}
