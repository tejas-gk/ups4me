import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/invoice.dart';
import 'models/page.dart';
import 'models/share_result.dart';

/// GST invoices (`/invoices`, SOW §10/§11).
class InvoicesRepository {
  InvoicesRepository(this.dio);

  final Dio dio;

  Future<Page<Invoice>> list({
    String? orderId,
    String? status,
    String? customerId,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/invoices', queryParameters: {
          'page': page,
          'page_size': pageSize,
          if (orderId != null && orderId.isNotEmpty) 'order_id': orderId,
          if (status != null && status.isNotEmpty) 'status': status,
          if (customerId != null) 'customer_id': customerId,
        });
        return Page.fromJson(resp.data as Map<String, dynamic>, Invoice.fromJson);
      });

  Future<Invoice> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/invoices/$id');
        return Invoice.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Generate a GST invoice from an order.
  Future<Invoice> generate(String orderId, {String? gstin}) => guardApi(() async {
        final resp = await dio.post<dynamic>('/invoices', data: {
          'order_id': orderId,
          if (gstin != null && gstin.isNotEmpty) 'customer_gstin': gstin,
        });
        return Invoice.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Invoice> updateStatus(String id, String status) => guardApi(() async {
        final resp = await dio.patch<dynamic>('/invoices/$id', data: {'status': status});
        return Invoice.fromJson(resp.data as Map<String, dynamic>);
      });

  /// The invoice PDF bytes (the shared Dio injects the Bearer token).
  Future<List<int>> pdf(String id) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/invoices/$id/pdf',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });

  /// Mint (or reuse) a public shareable link to the invoice PDF.
  Future<String> link(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/invoices/$id/link');
        return (resp.data as Map<String, dynamic>)['url'] as String;
      });

  /// Send the invoice to the customer over the given channels
  /// (`whatsapp` / `email`); returns the per-channel results.
  Future<List<ShareResult>> share(String id, List<String> channels) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/invoices/$id/share', data: {'channels': channels});
        return parseShareResults(resp.data as Map<String, dynamic>);
      });
}
