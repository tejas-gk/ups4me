import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/sale_registry.dart';

/// Sale Registry (`/sale-registry`) — products sold + owning customers.
class SaleRegistryRepository {
  SaleRegistryRepository(this.dio);

  final Dio dio;

  Future<List<SaleRegistryRow>> products({String? franchiseId, String? search}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/sale-registry',
          queryParameters: {
            if (franchiseId != null && franchiseId.isNotEmpty) 'franchise_id': franchiseId,
            if (search != null && search.isNotEmpty) 'search': search,
          },
        );
        return [
          for (final r in (resp.data as List<dynamic>))
            SaleRegistryRow.fromJson(r as Map<String, dynamic>),
        ];
      });

  Future<List<SaleRegistryCustomerRow>> customers(
    String productId, {
    String? franchiseId,
    String? warranty, // "in" | "out"
    String? amc, // "active"
    String? search,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/sale-registry/products/$productId/customers',
          queryParameters: {
            if (franchiseId != null && franchiseId.isNotEmpty) 'franchise_id': franchiseId,
            if (warranty != null) 'warranty': warranty,
            if (amc != null) 'amc': amc,
            if (search != null && search.isNotEmpty) 'search': search,
          },
        );
        return [
          for (final r in (resp.data as List<dynamic>))
            SaleRegistryCustomerRow.fromJson(r as Map<String, dynamic>),
        ];
      });
}
