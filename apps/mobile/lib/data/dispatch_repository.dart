import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/dispatch_order.dart';
import 'models/dispatch_serial.dart';
import 'models/inventory_item.dart';
import 'models/page.dart';

/// HO warehouse → franchisee stock transfers (`/dispatch`, SOW §13).
class DispatchRepository {
  DispatchRepository(this.dio);

  final Dio dio;

  Future<Page<DispatchOrder>> list({String? status, int page = 1, int pageSize = 100}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/dispatch', queryParameters: {
          'page': page,
          'page_size': pageSize,
          if (status != null && status.isNotEmpty) 'status': status,
        });
        return Page.fromJson(resp.data as Map<String, dynamic>, DispatchOrder.fromJson);
      });

  Future<DispatchOrder> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/dispatch/$id');
        return DispatchOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<List<InventoryItem>> items(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/dispatch/$id/items');
        return [
          for (final e in (resp.data as List<dynamic>))
            InventoryItem.fromJson(e as Map<String, dynamic>),
        ];
      });

  /// Franchisee requests stock from HO.
  Future<DispatchOrder> createRequest(
    List<({String productId, int quantity})> lines, {
    String? note,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/dispatch/requests', data: {
          'lines': [for (final l in lines) {'product_id': l.productId, 'quantity': l.quantity}],
          if (note != null && note.isNotEmpty) 'note': note,
        });
        return DispatchOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Warehouse ships stock unprompted (auto-pick lines and/or explicit unit ids).
  Future<DispatchOrder> createDirect({
    required String franchiseId,
    List<({String productId, int quantity})> lines = const [],
    List<String> itemIds = const [],
    String? note,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/dispatch', data: {
          'franchise_id': franchiseId,
          'lines': [for (final l in lines) {'product_id': l.productId, 'quantity': l.quantity}],
          'item_ids': itemIds,
          if (note != null && note.isNotEmpty) 'note': note,
        });
        return DispatchOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<DispatchOrder> fulfill(String id, {List<String> itemIds = const [], bool auto = false}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/dispatch/$id/fulfill',
            data: {'item_ids': itemIds, 'auto': auto});
        return DispatchOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Per-unit serial sheet + lock (product/serial selection) ---
  Future<DispatchSerialSheet> getSerials(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/dispatch/$id/serials');
        return DispatchSerialSheet.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<DispatchSerialSheet> setSerials(String id, List<Map<String, dynamic>> units) =>
      guardApi(() async {
        final resp = await dio.put<dynamic>('/dispatch/$id/serials', data: {'units': units});
        return DispatchSerialSheet.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<DispatchOrder> cancel(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/dispatch/$id/cancel');
        return DispatchOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<DispatchOrder> markDispatched(String id, Map<String, dynamic> body) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/dispatch/$id/dispatch', data: body);
        return DispatchOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<DispatchOrder> markReceived(String id, Map<String, dynamic> body) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/dispatch/$id/receive', data: body);
        return DispatchOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<void> addMedia(String id, {required String kind, required String dataBase64}) =>
      guardApi(() async {
        await dio.post<dynamic>('/dispatch/$id/media',
            data: {'kind': kind, 'data_base64': dataBase64});
      });

  Future<List<int>> pdf(String id) => guardApi(() async {
        final resp = await dio.get<List<int>>('/dispatch/$id/pdf',
            options: Options(responseType: ResponseType.bytes));
        return resp.data ?? const [];
      });

  Future<String> link(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/dispatch/$id/link');
        return (resp.data as Map<String, dynamic>)['url'] as String;
      });
}
