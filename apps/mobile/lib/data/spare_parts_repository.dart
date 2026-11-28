import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/inventory_item.dart';
import 'models/spare_part.dart';

/// Spare-part requests, returns and faulty inventory (SOW §22 overhaul).
class SparePartsRepository {
  SparePartsRepository(this.dio);

  final Dio dio;

  // ---- Requests ----
  Future<List<SparePartRequest>> listRequests({String? serviceRequestId, String? status}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/spare-parts/requests', queryParameters: {
          if (serviceRequestId != null) 'service_request_id': serviceRequestId,
          if (status != null && status.isNotEmpty) 'status': status,
        });
        return [
          for (final e in (resp.data as List<dynamic>))
            SparePartRequest.fromJson(e as Map<String, dynamic>)
        ];
      });

  Future<SparePartRequest> createRequest({
    required String serviceRequestId,
    required List<({String productId, int quantity})> items,
    String? note,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/spare-parts/requests', data: {
          'service_request_id': serviceRequestId,
          'items': [
            for (final it in items) {'product_id': it.productId, 'quantity': it.quantity},
          ],
          if (note != null && note.isNotEmpty) 'note': note,
        });
        return SparePartRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<SparePartRequest> decide(String requestId, bool approve, {String? note}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/spare-parts/requests/$requestId/decision', data: {
          'approve': approve,
          if (note != null && note.isNotEmpty) 'note': note,
        });
        return SparePartRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<SparePartRequest> fulfill(String requestId) => guardApi(() async {
        final resp = await dio.post<dynamic>('/spare-parts/requests/$requestId/fulfill');
        return SparePartRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<SparePartRequest> cancel(String requestId) => guardApi(() async {
        final resp = await dio.post<dynamic>('/spare-parts/requests/$requestId/cancel');
        return SparePartRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  // ---- Returns ----
  Future<List<SparePartReturn>> listReturns({String? status}) => guardApi(() async {
        final resp = await dio.get<dynamic>('/spare-parts/returns', queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
        });
        return [
          for (final e in (resp.data as List<dynamic>))
            SparePartReturn.fromJson(e as Map<String, dynamic>)
        ];
      });

  Future<SparePartReturn> createReturn({
    String? serviceRequestId,
    String? productId,
    required String name,
    String? description,
    String? serial,
    required String fault,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/spare-parts/returns', data: {
          if (serviceRequestId != null) 'service_request_id': serviceRequestId,
          if (productId != null) 'product_id': productId,
          'name': name,
          if (description != null && description.isNotEmpty) 'description': description,
          if (serial != null && serial.isNotEmpty) 'serial': serial,
          'fault': fault,
        });
        return SparePartReturn.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<void> addReturnMedia(String returnId, String dataBase64,
          {String contentType = 'image/jpeg', String? caption}) =>
      guardApi(() async {
        await dio.post<dynamic>('/spare-parts/returns/$returnId/media', data: {
          'content_type': contentType,
          'data_base64': dataBase64,
          if (caption != null) 'caption': caption,
        });
      });

  Future<List<int>> returnMediaBytes(String returnId, String mediaId) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/spare-parts/returns/$returnId/media/$mediaId',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });

  Future<SparePartReturn> acceptReturn(String returnId) => guardApi(() async {
        final resp = await dio.post<dynamic>('/spare-parts/returns/$returnId/accept');
        return SparePartReturn.fromJson(resp.data as Map<String, dynamic>);
      });

  // ---- Faulty inventory (franchisee) ----
  Future<List<InventoryItem>> listFaulty() => guardApi(() async {
        final resp = await dio.get<dynamic>('/spare-parts/faulty');
        return [
          for (final e in (resp.data as List<dynamic>))
            InventoryItem.fromJson(e as Map<String, dynamic>)
        ];
      });

  Future<InventoryItem> markFixed(String itemId) => guardApi(() async {
        final resp = await dio.post<dynamic>('/spare-parts/faulty/$itemId/fixed');
        return InventoryItem.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<InventoryItem> discard(String itemId) => guardApi(() async {
        final resp = await dio.post<dynamic>('/spare-parts/faulty/$itemId/discard');
        return InventoryItem.fromJson(resp.data as Map<String, dynamic>);
      });
}
