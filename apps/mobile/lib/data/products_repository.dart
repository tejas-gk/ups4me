import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/page.dart';
import 'models/product.dart';

/// Product catalog (`/products`).
class ProductsRepository {
  ProductsRepository(this.dio);

  final Dio dio;

  Future<Page<Product>> list({
    bool activeOnly = true,
    String? search,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/products',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            'active_only': activeOnly,
            if (search != null && search.isNotEmpty) 'search': search,
          },
        );
        return Page.fromJson(resp.data as Map<String, dynamic>, Product.fromJson);
      });

  Future<Product> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/products/$id');
        return Product.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Product> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/products', data: body);
        return Product.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Product> update(String id, Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.patch<dynamic>('/products/$id', data: body);
        return Product.fromJson(resp.data as Map<String, dynamic>);
      });
}
