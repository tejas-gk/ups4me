import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/customer.dart';
import 'models/page.dart';

/// Customers (`/customers`).
class CustomersRepository {
  CustomersRepository(this.dio);

  final Dio dio;

  Future<Page<Customer>> list({String? search, int page = 1, int pageSize = 100}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/customers',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            if (search != null && search.isNotEmpty) 'search': search,
          },
        );
        return Page.fromJson(resp.data as Map<String, dynamic>, Customer.fromJson);
      });

  Future<Customer> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/customers/$id');
        return Customer.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Customer> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/customers', data: body);
        return Customer.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Customer> update(String id, Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.patch<dynamic>('/customers/$id', data: body);
        return Customer.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<List<CustomerSerial>> serials(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/customers/$id/serials');
        return [
          for (final s in (resp.data as List<dynamic>))
            CustomerSerial.fromJson(s as Map<String, dynamic>),
        ];
      });

  Future<List<CustomerProduct>> products(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/customers/$id/products');
        return [
          for (final p in (resp.data as List<dynamic>))
            CustomerProduct.fromJson(p as Map<String, dynamic>),
        ];
      });
}
