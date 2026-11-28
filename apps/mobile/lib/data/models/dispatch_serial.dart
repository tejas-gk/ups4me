/// Dispatch per-unit serial sheet (mirrors the order serial sheet, HO-stock sourced).
class DispatchSerialStockOption {
  const DispatchSerialStockOption({this.ups4meSerial, this.vendorSerial});
  final String? ups4meSerial;
  final String? vendorSerial;

  factory DispatchSerialStockOption.fromJson(Map<String, dynamic> j) =>
      DispatchSerialStockOption(
        ups4meSerial: j['ups4me_serial'] as String?,
        vendorSerial: j['vendor_serial'] as String?,
      );
}

class DispatchSerialUnit {
  DispatchSerialUnit({required this.unitIndex, this.ups4meSerial, this.vendorSerial});
  final int unitIndex;
  String? ups4meSerial;
  String? vendorSerial;

  factory DispatchSerialUnit.fromJson(Map<String, dynamic> j) => DispatchSerialUnit(
        unitIndex: (j['unit_index'] as num?)?.toInt() ?? 0,
        ups4meSerial: j['ups4me_serial'] as String?,
        vendorSerial: j['vendor_serial'] as String?,
      );
}

class DispatchSerialLine {
  DispatchSerialLine({
    this.productId,
    required this.productName,
    required this.requestedQty,
    required this.availableTagged,
    required this.untaggedAvailable,
    required this.units,
  });
  final String? productId;
  final String productName;
  final int requestedQty;
  final List<DispatchSerialStockOption> availableTagged;
  final int untaggedAvailable;
  final List<DispatchSerialUnit> units;

  factory DispatchSerialLine.fromJson(Map<String, dynamic> j) => DispatchSerialLine(
        productId: j['product_id'] as String?,
        productName: (j['product_name'] as String?) ?? 'Product',
        requestedQty: (j['requested_qty'] as num?)?.toInt() ?? 0,
        availableTagged: [
          for (final o in (j['available_tagged'] as List? ?? const []))
            DispatchSerialStockOption.fromJson(o as Map<String, dynamic>),
        ],
        untaggedAvailable: (j['untagged_available'] as num?)?.toInt() ?? 0,
        units: [
          for (final u in (j['units'] as List? ?? const []))
            DispatchSerialUnit.fromJson(u as Map<String, dynamic>),
        ],
      );
}

class DispatchSerialSheet {
  const DispatchSerialSheet({required this.locked, required this.complete, required this.lines});
  final bool locked;
  final bool complete;
  final List<DispatchSerialLine> lines;

  factory DispatchSerialSheet.fromJson(Map<String, dynamic> j) => DispatchSerialSheet(
        locked: (j['locked'] as bool?) ?? false,
        complete: (j['complete'] as bool?) ?? false,
        lines: [
          for (final l in (j['lines'] as List? ?? const []))
            DispatchSerialLine.fromJson(l as Map<String, dynamic>),
        ],
      );
}
