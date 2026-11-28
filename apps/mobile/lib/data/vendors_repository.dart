import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/page.dart';
import 'models/vendor.dart';

/// Vendor master (`/vendors`, SOW §21).
class VendorsRepository {
  VendorsRepository(this.dio);

  final Dio dio;

  Future<Page<Vendor>> list({bool activeOnly = false, int page = 1, int pageSize = 100}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/vendors', queryParameters: {
          'page': page,
          'page_size': pageSize,
          if (activeOnly) 'active_only': true,
        });
        return Page.fromJson(resp.data as Map<String, dynamic>, Vendor.fromJson);
      });

  Future<Vendor> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/vendors', data: body);
        return Vendor.fromJson(resp.data as Map<String, dynamic>);
      });
}
