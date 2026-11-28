import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/order.dart';
import 'models/page.dart';
import 'models/share_result.dart';

/// Orders (`/orders`).
class OrdersRepository {
  OrdersRepository(this.dio);

  final Dio dio;

  Future<Page<Order>> list({
    String? paymentStatus,
    String? search,
    String? customerId,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/orders', queryParameters: {
          'page': page,
          'page_size': pageSize,
          if (paymentStatus != null && paymentStatus.isNotEmpty) 'payment_status': paymentStatus,
          if (search != null && search.isNotEmpty) 'search': search,
          if (customerId != null) 'customer_id': customerId,
        });
        return Page.fromJson(resp.data as Map<String, dynamic>, Order.fromJson);
      });

  Future<Order> createFromQuote(String quotationId, {String orderType = 'cash'}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/orders', data: {
          'quotation_id': quotationId,
          'order_type': orderType,
        });
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Order> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/orders/$id');
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Order> updateStatus(String id, Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.patch<dynamic>('/orders/$id', data: body);
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Order> scheduleInstallation(String id, Map<String, dynamic> body) =>
      guardApi(() async {
        final resp =
            await dio.post<dynamic>('/orders/$id/schedule-installation', data: body);
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Serial numbers → invoice (SOW §6) ---
  Future<OrderSerialSheet> getSerials(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/orders/$id/serials');
        return OrderSerialSheet.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<OrderSerialSheet> setSerials(String id, List<Map<String, dynamic>> units) =>
      guardApi(() async {
        final resp = await dio.put<dynamic>('/orders/$id/serials', data: {'units': units});
        return OrderSerialSheet.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Payments (SOW §6) ---
  Future<List<OrderPayment>> listPayments(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/orders/$id/payments');
        return [
          for (final e in (resp.data as List<dynamic>))
            OrderPayment.fromJson(e as Map<String, dynamic>),
        ];
      });

  Future<Order> recordPayment(String id,
          {required String paymentType, double amount = 0, String? paidOn}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/payments', data: {
          'payment_type': paymentType,
          'amount': amount,
          'paid_on': ?paidOn,
        });
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Set the manual payment status — 'unpaid' or 'credit'. Sending 'paid' is
  /// rejected server-side (payments must be recorded to mark an order paid).
  Future<Order> setPaymentStatus(String id, String paymentStatus) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/payment-status',
            data: {'payment_status': paymentStatus});
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Delivery (SOW §6) ---
  Future<Order> setDelivery(String id, Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/delivery', data: body);
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Order> markDispatched(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/dispatch');
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Order> markDelivered(String id,
          {required String receivedBy, String? damageShortageReport, String? customerRemarks}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/deliver', data: {
          'received_by': receivedBy,
          if (damageShortageReport != null && damageShortageReport.isNotEmpty)
            'damage_shortage_report': damageShortageReport,
          if (customerRemarks != null && customerRemarks.isNotEmpty)
            'customer_remarks': customerRemarks,
        });
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Delivery media (photos + acknowledger signature) ---
  Future<List<OrderMedia>> listMedia(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/orders/$id/media');
        return [
          for (final e in (resp.data as List<dynamic>))
            OrderMedia.fromJson(e as Map<String, dynamic>),
        ];
      });

  Future<OrderMedia> addMedia(String id,
          {required String kind, required String dataBase64, String contentType = 'image/png', String? caption}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/media', data: {
          'kind': kind,
          'data_base64': dataBase64,
          'content_type': contentType,
          if (caption != null && caption.isNotEmpty) 'caption': caption,
        });
        return OrderMedia.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<List<int>> mediaBytes(String id, String mediaId) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/orders/$id/media/$mediaId',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });

  Future<List<int>> deliveryReceiptPdf(String id) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/orders/$id/delivery-receipt/pdf',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });

  Future<String> deliveryReceiptLink(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/delivery-receipt/link');
        return (resp.data as Map<String, dynamic>)['url'] as String;
      });

  /// Send the delivery receipt to the customer over the given channels
  /// (`whatsapp` / `email`); returns the per-channel results.
  Future<List<ShareResult>> deliveryReceiptShare(String id, List<String> channels) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/delivery-receipt/share',
            data: {'channels': channels});
        return parseShareResults(resp.data as Map<String, dynamic>);
      });

  // --- Assignment pickers (workload) ---
  Future<List<({String id, String name, String role, int workload})>> _briefs(
          String path) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(path);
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

  Future<List<({String id, String name, String role, int workload})>> listTechnicians(
          String id) =>
      _briefs('/orders/$id/technicians');

  Future<List<({String id, String name, String role, int workload})>> listServiceManagers(
          String id) =>
      _briefs('/orders/$id/service-managers');

  Future<List<({String id, String name, String role, int workload})>>
      listLogisticsExecutives(String id) => _briefs('/orders/$id/logistics-executives');

  /// Transfer the order to a service manager. A null [smId] auto-assigns the
  /// least-loaded manager server-side.
  Future<Order> assignServiceManager(String id, String? smId) => guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/assign-service-manager',
            data: {'service_manager_id': smId});
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Assign the logistics executive who runs this order's delivery. A null
  /// [executiveId] auto-assigns the least-loaded logistics executive server-side.
  Future<Order> assignLogisticsExecutive(String id, String? executiveId) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/assign-logistics-executive',
            data: {'logistics_executive_id': executiveId});
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Escalation (customer support flags an in-process order) ---
  Future<Order> escalate(String id, String note) => guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/escalate', data: {'note': note});
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Order> resolveEscalation(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/orders/$id/resolve-escalation');
        return Order.fromJson(resp.data as Map<String, dynamic>);
      });
}
