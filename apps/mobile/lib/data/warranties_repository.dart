import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/page.dart';
import 'models/share_result.dart';
import 'models/warranty.dart';
import 'models/warranty_extension.dart';

/// Registered-warranty registry (`/warranties`).
class WarrantiesRepository {
  WarrantiesRepository(this.dio);

  final Dio dio;

  // --- Extended-warranty approval queue (finance primary + HO) ---
  Future<List<WarrantyExtensionRequest>> extensionQueue({String? status}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/warranties/extensions',
            queryParameters: {if (status != null && status.isNotEmpty) 'status': status});
        return [
          for (final r in (resp.data as List<dynamic>))
            WarrantyExtensionRequest.fromJson(r as Map<String, dynamic>),
        ];
      });

  /// Sell extended warranty against a customer's registered warranties
  /// (customer support / sales). Each line = {warranty_id, extra_months, cost}.
  /// Goes to finance/HO for approval before it is billed.
  Future<WarrantyExtensionRequest> sellCustomerExtension({
    required String customerId,
    required List<Map<String, dynamic>> lines,
    String? note,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/warranties/extensions/customer', data: {
          'customer_id': customerId,
          'lines': lines,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        });
        return WarrantyExtensionRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<WarrantyExtensionRequest> decideExtension(
    String id, {
    required bool approve,
    double? amount,
    String? note,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/warranties/extensions/$id/decision', data: {
          'approve': approve,
          'amount': ?amount,
          'note': ?note,
        });
        return WarrantyExtensionRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Page<Warranty>> list({String? customerId, int page = 1, int pageSize = 100}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/warranties',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            if (customerId != null) 'customer_id': customerId,
          },
        );
        return Page.fromJson(resp.data as Map<String, dynamic>, Warranty.fromJson);
      });

  Future<Warranty> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/warranties/$id');
        return Warranty.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Warranty> setCoverage(String id, String coverageType) => guardApi(() async {
        final resp = await dio.patch<dynamic>('/warranties/$id',
            data: {'coverage_type': coverageType});
        return Warranty.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Warranty> extend(String id, int additionalMonths) => guardApi(() async {
        final resp = await dio.post<dynamic>('/warranties/$id/extend',
            data: {'additional_months': additionalMonths});
        return Warranty.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<List<int>> certificate(String id) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/warranties/$id/certificate',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });

  Future<String> certificateLink(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/warranties/$id/certificate/link');
        return (resp.data as Map<String, dynamic>)['url'] as String;
      });

  /// Send the warranty certificate to the customer over the given channels
  /// (`whatsapp` / `email`); returns the per-channel results.
  Future<List<ShareResult>> certificateShare(String id, List<String> channels) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/warranties/$id/certificate/share',
            data: {'channels': channels});
        return parseShareResults(resp.data as Map<String, dynamic>);
      });
}
