/// A customer — mirrors backend `CustomerOut`.
class Customer {
  const Customer({
    required this.id,
    this.code,
    required this.name,
    this.phone,
    this.email,
    this.siteAddress,
    this.billingAddress,
    this.notes,
    this.gstin,
    this.state,
    this.stateCode,
    this.createdAt,
  });

  final String id;
  final String? code;
  final String name;
  final String? phone;
  final String? email;
  final String? siteAddress;
  final String? billingAddress;
  final String? notes;
  final String? gstin;
  final String? state;
  final String? stateCode;
  final DateTime? createdAt;

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
        id: j['id'] as String,
        code: j['code'] as String?,
        name: (j['name'] as String?) ?? '',
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        siteAddress: j['site_address'] as String?,
        billingAddress: j['billing_address'] as String?,
        notes: j['notes'] as String?,
        gstin: j['gstin'] as String?,
        state: j['state'] as String?,
        stateCode: j['state_code'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}

/// A customer's owned product serial — mirrors backend `CustomerSerialOut`.
class CustomerSerial {
  const CustomerSerial({
    this.productId,
    this.productName,
    required this.unitIndex,
    this.ups4meSerial,
    this.vendorSerial,
  });

  final String? productId;
  final String? productName;
  final int unitIndex;
  final String? ups4meSerial;
  final String? vendorSerial;

  factory CustomerSerial.fromJson(Map<String, dynamic> j) => CustomerSerial(
        productId: j['product_id'] as String?,
        productName: j['product_name'] as String?,
        unitIndex: (j['unit_index'] as num?)?.toInt() ?? 0,
        ups4meSerial: j['ups4me_serial'] as String?,
        vendorSerial: j['vendor_serial'] as String?,
      );
}

/// A product the customer owns — mirrors backend `CustomerProductOut` (derived
/// from sale invoices, so it shows even without captured serials).
class CustomerProduct {
  const CustomerProduct({
    this.productId,
    required this.productName,
    required this.quantity,
    this.ups4meSerials = const [],
    this.vendorSerials = const [],
    this.invoiceNumber,
    this.orderNumber,
  });

  final String? productId;
  final String productName;
  final int quantity;
  final List<String> ups4meSerials;
  final List<String> vendorSerials;
  final String? invoiceNumber;
  final String? orderNumber;

  factory CustomerProduct.fromJson(Map<String, dynamic> j) => CustomerProduct(
        productId: j['product_id'] as String?,
        productName: (j['product_name'] as String?) ?? 'Product',
        quantity: (j['quantity'] as num?)?.toInt() ?? 0,
        ups4meSerials: [for (final s in (j['ups4me_serials'] as List? ?? const [])) '$s'],
        vendorSerials: [for (final s in (j['vendor_serials'] as List? ?? const [])) '$s'],
        invoiceNumber: j['invoice_number'] as String?,
        orderNumber: j['order_number'] as String?,
      );
}
