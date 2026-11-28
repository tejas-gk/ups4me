import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/audit_entry.dart';

/// Activity / audit trail (`/audit`). Returns the entries for a single record,
/// newest-first.
class AuditRepository {
  AuditRepository(this.dio);

  final Dio dio;

  Future<List<AuditEntry>> list(String resourceType, String resourceId) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/audit', queryParameters: {
          'resource_type': resourceType,
          'resource_id': resourceId,
        });
        return [
          for (final e in (resp.data as List<dynamic>))
            AuditEntry.fromJson(e as Map<String, dynamic>),
        ];
      });
}
