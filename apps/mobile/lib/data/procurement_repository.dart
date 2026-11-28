import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/page.dart';
import 'models/purchase_order.dart';

/// Purchase orders (`/procurement`, SOW §12).
class ProcurementRepository {
  ProcurementRepository(this.dio);

  final Dio dio;

  Future<Page<PurchaseOrder>> list({String? status, int page = 1, int pageSize = 100}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/procurement', queryParameters: {
          'page': page,
          'page_size': pageSize,
          if (status != null && status.isNotEmpty) 'status': status,
        });
        return Page.fromJson(resp.data as Map<String, dynamic>, PurchaseOrder.fromJson);
      });

  Future<PurchaseOrder> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/procurement/$id');
        return PurchaseOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<PurchaseOrder> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/procurement', data: body);
        return PurchaseOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<PurchaseOrder> _transition(String id, String verb, {Map<String, dynamic>? body}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/procurement/$id/$verb', data: body);
        return PurchaseOrder.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<PurchaseOrder> approve(String id) => _transition(id, 'approve');
  Future<PurchaseOrder> reject(String id) => _transition(id, 'reject');
  /// Place the order. `vendorId` is only a fallback for legacy POs created
  /// without one; `expectedDeliveryOn` sets/adjusts the expected delivery date.
  Future<PurchaseOrder> order(String id, {String? vendorId, DateTime? expectedDeliveryOn}) =>
      _transition(id, 'order', body: {
        'vendor_id': ?vendorId,
        if (expectedDeliveryOn != null) 'expected_delivery_on': isoDate(expectedDeliveryOn),
      });
  Future<PurchaseOrder> cancel(String id) => _transition(id, 'cancel');

  /// Receive (part of) the PO into inventory — body
  /// `{lines: [{line_id, quantity, units: [{ups4me_serial, vendor_serial}]}], delivered_by, note}`
  /// (photos + signature uploaded first via [addMedia]).
  Future<PurchaseOrder> obtain(String id, Map<String, dynamic> body) =>
      _transition(id, 'obtain', body: body);

  // Obtain-evidence media (label/product photos + receiver signature).
  Future<void> addMedia(String id, {required String kind, required String dataBase64}) =>
      guardApi(() async {
        await dio.post<dynamic>('/procurement/$id/media',
            data: {'kind': kind, 'data_base64': dataBase64});
      });

  /// Evidence already captured on this PO, counted per kind
  /// (`shipment_photo` / `receiver_signature`).
  Future<Map<String, int>> mediaCounts(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/procurement/$id/media');
        final counts = <String, int>{};
        for (final m in (resp.data as List<dynamic>? ?? const [])) {
          final kind = (m as Map<String, dynamic>)['kind'] as String? ?? '';
          counts[kind] = (counts[kind] ?? 0) + 1;
        }
        return counts;
      });

  Future<List<int>> pdf(String id) => guardApi(() async {
        final resp = await dio.get<List<int>>('/procurement/$id/pdf',
            options: Options(responseType: ResponseType.bytes));
        return resp.data ?? const [];
      });

  Future<String> link(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/procurement/$id/link');
        return (resp.data as Map<String, dynamic>)['url'] as String;
      });
}

/// `YYYY-MM-DD` for a date-only API field.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
