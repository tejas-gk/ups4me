import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/page.dart';
import 'models/quotation.dart';
import 'models/share_result.dart';

/// Quotations (`/quotations`).
class QuotationsRepository {
  QuotationsRepository(this.dio);

  final Dio dio;

  Future<Page<Quotation>> list({String? leadId, String? status, int page = 1, int pageSize = 100}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/quotations',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            'lead_id': ?leadId,
            if (status != null && status.isNotEmpty) 'status': status,
          },
        );
        return Page.fromJson(resp.data as Map<String, dynamic>, Quotation.fromJson);
      });

  Future<Quotation> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/quotations/$id');
        return Quotation.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Quotation> create({
    required String customerName,
    String? leadId,
    String? customerId,
    String? franchiseId,
    String? notes,
    int? deliveryWithinDays,
    required List<QuotationLine> lines,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/quotations', data: {
          'customer_name': customerName,
          'lead_id': ?leadId,
          'customer_id': ?customerId,
          'franchise_id': ?franchiseId,
          if (notes != null && notes.isNotEmpty) 'notes': notes,
          'delivery_within_days': ?deliveryWithinDays,
          'lines': [for (final l in lines) l.toJson()],
        });
        return Quotation.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Convert an approved customer quote directly into an order (no lead).
  Future<String> convert(String quoteId, {String orderType = 'cash'}) => guardApi(() async {
        final resp = await dio.post<dynamic>('/quotations/$quoteId/convert?order_type=$orderType');
        return (resp.data as Map<String, dynamic>)['id'] as String;
      });

  /// Amend the current revision → creates a NEW revision (rev N+1). Approval is
  /// recomputed from the new discount (zero → auto-approved, else HO approval).
  Future<Quotation> update(
    String id, {
    String? customerName,
    String? notes,
    int? deliveryWithinDays,
    List<QuotationLine>? lines,
    String? reason,
  }) =>
      guardApi(() async {
        final resp = await dio.patch<dynamic>('/quotations/$id', data: {
          'customer_name': ?customerName,
          'notes': ?notes,
          'delivery_within_days': ?deliveryWithinDays,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
          if (lines != null) 'lines': [for (final l in lines) l.toJson()],
        });
        return Quotation.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Every revision in the chain, newest first.
  Future<List<Quotation>> revisions(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/quotations/$id/revisions');
        return [
          for (final e in (resp.data as List<dynamic>))
            Quotation.fromJson(e as Map<String, dynamic>),
        ];
      });

  /// Clone an older revision as a new current revision.
  Future<Quotation> revert(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/quotations/$id/revert');
        return Quotation.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Mint (or reuse) a public shareable link to the quotation PDF.
  Future<String> generateLink(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/quotations/$id/link');
        return (resp.data as Map<String, dynamic>)['url'] as String;
      });

  /// Send the quotation to the customer over the given channels
  /// (`whatsapp` / `email`); returns the per-channel results.
  Future<List<ShareResult>> share(String id, List<String> channels) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/quotations/$id/share', data: {'channels': channels});
        return parseShareResults(resp.data as Map<String, dynamic>);
      });

  Future<List<int>> pdf(String id) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/quotations/$id/pdf',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });

  /// Live per-franchise stock keyed by product_id (spec Note 02). Display-only.
  Future<Map<String, int>> stockMap({required String franchiseId}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/quotations/stock',
          queryParameters: {'franchise_id': franchiseId},
        );
        return {
          for (final e in (resp.data as Map<String, dynamic>).entries)
            e.key: (e.value as num).toInt(),
        };
      });

  Future<Quotation> transition(String id, QuotationStatus to) => guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/quotations/$id/transition',
          data: {'status': to.wire},
        );
        return Quotation.fromJson(resp.data as Map<String, dynamic>);
      });
}
