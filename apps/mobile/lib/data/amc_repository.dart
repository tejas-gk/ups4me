import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/amc.dart';
import 'models/amc_plan.dart';
import 'models/page.dart';

/// Annual Maintenance Contracts (`/amc`).
class AmcRepository {
  AmcRepository(this.dio);

  final Dio dio;

  // --- Admin-configured plans + technician sale ---
  Future<List<AmcPlanConfig>> listPlans({bool activeOnly = true}) => guardApi(() async {
        final resp = await dio.get<dynamic>('/amc-plans',
            queryParameters: {if (activeOnly) 'active_only': true});
        return [for (final p in (resp.data as List<dynamic>)) AmcPlanConfig.fromJson(p as Map<String, dynamic>)];
      });

  Future<AmcContract> purchase({
    required String customerId,
    required String amcPlanId,
    double? amount,
    String? note,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/amc/purchase', data: {
          'customer_id': customerId,
          'amc_plan_id': amcPlanId,
          'amount': ?amount,
          if (note != null && note.isNotEmpty) 'note': note,
        });
        return AmcContract.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<AmcContract> markPaid(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/amc/$id/mark-paid');
        return AmcContract.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Page<AmcContract>> list({
    String? status,
    String? customerId,
    bool expiringSoon = false,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/amc', queryParameters: {
          'page': page,
          'page_size': pageSize,
          if (status != null && status.isNotEmpty) 'status': status,
          if (customerId != null && customerId.isNotEmpty) 'customer_id': customerId,
          if (expiringSoon) 'expiring_soon': true,
        });
        return Page.fromJson(resp.data as Map<String, dynamic>, AmcContract.fromJson);
      });

  Future<AmcContract> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/amc/$id');
        return AmcContract.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<AmcSummary> summary() => guardApi(() async {
        final resp = await dio.get<dynamic>('/amc/summary');
        return AmcSummary.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<AmcContract> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/amc', data: body);
        return AmcContract.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<AmcContract> renew(String id, Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/amc/$id/renew', data: body);
        return AmcContract.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<AmcContract> cancel(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/amc/$id/cancel');
        return AmcContract.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<AmcContract> logVisit(String id, Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/amc/$id/visits', data: body);
        return AmcContract.fromJson(resp.data as Map<String, dynamic>);
      });
}
