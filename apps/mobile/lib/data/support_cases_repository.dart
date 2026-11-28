import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/page.dart';
import 'models/support_case.dart';

/// Customer-support cases (`/support-cases`, batch12).
class SupportCasesRepository {
  SupportCasesRepository(this.dio);

  final Dio dio;

  Future<Page<SupportCase>> list({
    String? status,
    String? franchiseId,
    String? assignedToId,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/support-cases', queryParameters: {
          'page': page,
          'page_size': pageSize,
          if (status != null && status.isNotEmpty) 'status': status,
          if (franchiseId != null && franchiseId.isNotEmpty) 'franchise_id': franchiseId,
          if (assignedToId != null && assignedToId.isNotEmpty) 'assigned_to_id': assignedToId,
        });
        return Page.fromJson(resp.data as Map<String, dynamic>, SupportCase.fromJson);
      });

  Future<SupportCase> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/support-cases/$id');
        return SupportCase.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<SupportCase> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/support-cases', data: body);
        return SupportCase.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<SupportCase> update(
    String id, {
    String? status,
    String? resolutionNote,
    String? subject,
    String? details,
  }) =>
      guardApi(() async {
        final resp = await dio.patch<dynamic>('/support-cases/$id', data: {
          if (status != null) 'status': status,
          if (resolutionNote != null) 'resolution_note': resolutionNote,
          if (subject != null) 'subject': subject,
          if (details != null) 'details': details,
        });
        return SupportCase.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Assign the case. A null [assignedToId] auto-assigns the least-loaded
  /// customer support in the case's franchise.
  Future<SupportCase> assign(String id, String? assignedToId) => guardApi(() async {
        final resp = await dio.post<dynamic>('/support-cases/$id/assign',
            data: {'assigned_to_id': assignedToId});
        return SupportCase.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Assignable customer-support users in a franchise + their live workload.
  Future<List<({String id, String name, String role, int workload})>>
      listCustomerSupport(String franchiseId) => guardApi(() async {
            final resp = await dio.get<dynamic>('/support-cases/customer-support',
                queryParameters: {'franchise_id': franchiseId});
            return [
              for (final e in (resp.data as List<dynamic>))
                (
                  id: (e as Map<String, dynamic>)['id'] as String,
                  name: (e['full_name'] as String?) ?? '',
                  role: (e['role'] as String?) ?? '',
                  workload: (e['workload'] as num?)?.toInt() ?? 0,
                ),
            ];
          });
}
