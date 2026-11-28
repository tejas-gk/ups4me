import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/inventory_item.dart';
import 'models/page.dart';
import 'models/stock_level.dart';

/// Inventory / stock levels (`/inventory`, SOW §13).
class InventoryRepository {
  InventoryRepository(this.dio);

  final Dio dio;

  /// Serial-tracked units the actor owns (HO warehouse units, or a franchisee's own).
  /// [tagged] filters by serialisation state (true = has UPS4ME serial).
  Future<Page<InventoryItem>> items({
    String? productId,
    String? status,
    String? search,
    bool? tagged,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final qp = <String, dynamic>{'page': page, 'page_size': pageSize};
        if (productId != null) qp['product_id'] = productId;
        if (status != null && status.isNotEmpty) qp['status'] = status;
        if (search != null && search.isNotEmpty) qp['search'] = search;
        if (tagged != null) qp['tagged'] = tagged;
        final resp = await dio.get<dynamic>('/inventory/items', queryParameters: qp);
        return Page.fromJson(resp.data as Map<String, dynamic>, InventoryItem.fromJson);
      });

  /// Untagged in-stock units the actor owns, grouped by product.
  Future<List<({String? productId, String productName, int count})>> untaggedSummary() =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/inventory/untagged');
        return [
          for (final e in (resp.data as List<dynamic>))
            (
              productId: (e as Map<String, dynamic>)['product_id'] as String?,
              productName: (e['product_name'] as String?) ?? '',
              count: (e['count'] as num?)?.toInt() ?? 0,
            ),
        ];
      });

  /// Serialise one untagged unit (UPS4ME mandatory, vendor optional).
  Future<InventoryItem> tagItem(String itemId, String ups4meSerial, {String? vendorSerial}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/inventory/items/$itemId/tag', data: {
          'ups4me_serial': ups4meSerial,
          if (vendorSerial != null && vendorSerial.isNotEmpty) 'vendor_serial': vendorSerial,
        });
        return InventoryItem.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Attach (or replace) this unit's label/product photo. Both are OPTIONAL —
  /// serialising never blocks on a photo.
  Future<void> addItemMedia(String itemId, {required String kind, required String dataBase64}) =>
      guardApi(() async {
        await dio.post<dynamic>('/inventory/items/$itemId/media', data: {
          'kind': kind,
          'data_base64': dataBase64,
          'content_type': 'image/jpeg',
        });
      });

  /// Register an in-stock unit as Faulty/Damaged (drops it out of available stock).
  Future<InventoryItem> markFaulty(String itemId, String reason) => guardApi(() async {
        final resp = await dio.post<dynamic>('/inventory/items/$itemId/faulty', data: {
          'reason': reason,
        });
        return InventoryItem.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Page<StockLevel>> list({String? search, int? lowStock, int page = 1, int pageSize = 100}) =>
      guardApi(() async {
        final qp = <String, dynamic>{'page': page, 'page_size': pageSize};
        if (search != null && search.isNotEmpty) qp['search'] = search;
        if (lowStock != null) qp['low_stock'] = lowStock;
        final resp = await dio.get<dynamic>('/inventory', queryParameters: qp);
        return Page.fromJson(resp.data as Map<String, dynamic>, StockLevel.fromJson);
      });

  /// Warehouse dispatches central on-hand → a franchise's sellable stock.
  Future<List<StockLevel>> dispatch(
    String franchiseId,
    List<({String productId, int quantity})> items,
  ) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/inventory/dispatch', data: {
          'franchise_id': franchiseId,
          'items': [
            for (final it in items) {'product_id': it.productId, 'quantity': it.quantity},
          ],
        });
        return [
          for (final e in (resp.data as List<dynamic>))
            StockLevel.fromJson(e as Map<String, dynamic>),
        ];
      });

  /// Fulfilment / demand view (central low + franchise low/negative stock).
  Future<StockDemand> demand() => guardApi(() async {
        final resp = await dio.get<dynamic>('/inventory/demand');
        return StockDemand.fromJson(resp.data as Map<String, dynamic>);
      });
}
