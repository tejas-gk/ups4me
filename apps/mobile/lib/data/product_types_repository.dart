import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/product_type.dart';

class ProductTypesRepository {
  ProductTypesRepository(this.dio);
  final Dio dio;

  Future<List<ProductType>> list({bool activeOnly = true}) => guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/product-types',
          queryParameters: {if (activeOnly) 'active_only': true},
        );
        return [
          for (final e in (resp.data as List<dynamic>))
            ProductType.fromJson(e as Map<String, dynamic>),
        ];
      });
}
