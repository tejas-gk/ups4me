import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/franchise.dart';
import 'models/page.dart';

/// Franchise reads (`/franchises`) — scoped server-side to the caller.
class FranchiseRepository {
  FranchiseRepository(this.dio);

  final Dio dio;

  Future<Page<Franchise>> list({
    int page = 1,
    int pageSize = 100, // backend caps page_size at 100
    String? search,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/franchises',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            if (search != null && search.isNotEmpty) 'search': search,
          },
        );
        return Page.fromJson(
          resp.data as Map<String, dynamic>,
          Franchise.fromJson,
        );
      });
}
