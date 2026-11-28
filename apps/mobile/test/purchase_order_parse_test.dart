import 'package:flutter_test/flutter_test.dart';
import 'package:ups4me_mobile/data/models/purchase_order.dart';

/// Regression: the API serialises `Decimal` fields as JSON **strings** (Pydantic),
/// so money/percent fields must be parsed leniently. A raw `as num?` cast on
/// `gst_percent` crashed the whole Procurement screen with
/// "type 'String' is not a subtype of type 'num?'" for any PO line that had a
/// GST% set (warehouse executive's Procurement tab).
void main() {
  // Exactly the shape GET /procurement returns.
  Map<String, dynamic> poJson({dynamic gst = '18.00'}) => {
        'id': 'cd14d4ae-0de0-45bf-8a76-235703749c0a',
        'franchise_id': null,
        'po_number': 'PO-00009',
        'vendor_id': 'e0e7cd62-19ea-4e55-a853-0b3d6c609079',
        'vendor': {'id': 'e0e7cd62-19ea-4e55-a853-0b3d6c609079', 'name': 'Acme'},
        'status': 'ordered',
        'total_amount': '300.00',
        'source_address': null,
        'delivery_address': null,
        'notes': null,
        'assigned_executive_id': null,
        'assigned_executive_name': null,
        'received_at': null,
        'created_at': '2026-08-19T13:49:26.865536Z',
        'lines': [
          {
            'id': 'f3eaaafe-7d50-4cd8-b6bd-600ed5ce4295',
            'product_id': 'a3dd33cd-5ff6-4451-a69b-c6b7b3b098f4',
            'description': 'UPS 3kVA Online',
            'quantity': 3,
            'unit_cost': '100.00',
            'gst_percent': gst,
            'line_total': '300.00',
          }
        ],
      };

  test('parses string-encoded Decimals, including gst_percent', () {
    final po = PurchaseOrder.fromJson(poJson());
    expect(po.poNumber, 'PO-00009');
    expect(po.totalAmount, 300.0);
    expect(po.lines.single.unitCost, 100.0);
    expect(po.lines.single.lineTotal, 300.0);
    expect(po.lines.single.gstPercent, 18.0);
  });

  test('null gst_percent stays null (means: use the company rate, not 0%)', () {
    final po = PurchaseOrder.fromJson(poJson(gst: null));
    expect(po.lines.single.gstPercent, isNull);
  });

  test('still accepts numeric JSON for the same fields', () {
    final po = PurchaseOrder.fromJson(poJson(gst: 18));
    expect(po.lines.single.gstPercent, 18.0);
  });
}
