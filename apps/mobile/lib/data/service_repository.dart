import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/page.dart';
import 'models/service_report.dart';
import 'models/service_request.dart';
import 'models/share_result.dart';

/// Service / customer-support tickets (`/services`, SOW §22).
class ServiceRepository {
  ServiceRepository(this.dio);

  final Dio dio;

  Future<Page<ServiceRequest>> list({
    String? status,
    String? priority,
    String? overrideStatus,
    String? customerId,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/services',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            if (status != null && status.isNotEmpty) 'status': status,
            if (priority != null && priority.isNotEmpty) 'priority': priority,
            if (overrideStatus != null && overrideStatus.isNotEmpty)
              'override_status': overrideStatus,
            if (customerId != null && customerId.isNotEmpty) 'customer_id': customerId,
          },
        );
        return Page.fromJson(resp.data as Map<String, dynamic>, ServiceRequest.fromJson);
      });

  Future<ServiceRequest> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/services/$id');
        return ServiceRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  /// The configured normal service charge (₹), used to preview the chargeable
  /// amount when no warranty/AMC coverage applies.
  Future<double> serviceChargeConfig() => guardApi(() async {
        final resp = await dio.get<dynamic>('/services/config/service-charge');
        return ((resp.data as Map<String, dynamic>)['service_charge'] as num).toDouble();
      });

  /// Server-resolved coverage for a prospective request (the same rules the
  /// create call applies): type none|warranty|amc, onsite/offsite for warranty
  /// cover, and the labour charge.
  Future<({String type, String? warrantyCoverage, double charge})> coveragePreview(
    String customerId,
    List<String> productIds,
  ) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/services/coverage-preview', queryParameters: {
          'customer_id': customerId,
          'product_ids': productIds,
        });
        final j = resp.data as Map<String, dynamic>;
        final charge = j['service_charge'];
        return (
          type: (j['coverage_type'] as String?) ?? 'none',
          warrantyCoverage: j['warranty_coverage'] as String?,
          charge: charge is num ? charge.toDouble() : double.tryParse('$charge') ?? 0,
        );
      });

  /// Create a service request (optionally assigning a technician).
  Future<ServiceRequest> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/services', data: body);
        return ServiceRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Assignable technicians in the actor's franchise.
  Future<List<({String id, String name})>> listTechnicians() => guardApi(() async {
        final resp = await dio.get<dynamic>('/services/technicians');
        return (resp.data as List<dynamic>)
            .map((e) => (
                  id: (e as Map<String, dynamic>)['id'] as String,
                  name: (e['full_name'] as String?) ?? '',
                ))
            .toList();
      });

  Future<ServiceRequest> assign(String id, String technicianId, {DateTime? scheduledAt}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/services/$id/assign', data: {
          'technician_id': technicianId,
          if (scheduledAt != null) 'scheduled_at': scheduledAt.toUtc().toIso8601String(),
        });
        return ServiceRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Partial update of stage fields (inspection / execution / billing / feedback).
  Future<ServiceRequest> updateStage(String id, Map<String, dynamic> body) =>
      guardApi(() async {
        final resp = await dio.patch<dynamic>('/services/$id', data: body);
        return ServiceRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<ServiceRequest> _transition(String id, String verb) => guardApi(() async {
        final resp = await dio.post<dynamic>('/services/$id/$verb');
        return ServiceRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<ServiceRequest> inspect(String id) => _transition(id, 'inspect');
  Future<ServiceRequest> estimate(String id) => _transition(id, 'estimate');
  Future<ServiceRequest> approve(String id) => _transition(id, 'approve');
  Future<ServiceRequest> parts(String id) => _transition(id, 'parts');
  Future<ServiceRequest> start(String id) => _transition(id, 'start');
  Future<ServiceRequest> complete(String id) => _transition(id, 'complete');
  Future<ServiceRequest> close(String id) => _transition(id, 'close');
  Future<ServiceRequest> cancel(String id) => _transition(id, 'cancel');

  // ---- Checklist ----
  Future<List<ServiceChecklistItem>> getChecklist(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/services/$id/checklist');
        return [
          for (final e in (resp.data as List<dynamic>))
            ServiceChecklistItem.fromJson(e as Map<String, dynamic>)
        ];
      });

  Future<List<ServiceChecklistItem>> saveChecklist(
    String id,
    List<ServiceChecklistItem> items,
  ) =>
      guardApi(() async {
        final resp = await dio.put<dynamic>('/services/$id/checklist', data: {
          'items': [
            for (final it in items) {'id': it.id, 'checked': it.checked, 'note': it.note},
          ],
        });
        return [
          for (final e in (resp.data as List<dynamic>))
            ServiceChecklistItem.fromJson(e as Map<String, dynamic>)
        ];
      });

  // ---- Commissioning report ----
  Future<ServiceReport?> getReport(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/services/$id/report');
        if (resp.data == null) return null;
        return ServiceReport.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<ServiceReport> saveReport(
    String id, {
    String? issueSummary,
    String? fixSummary,
    String? remarks,
    required List<Map<String, dynamic>> items,
    bool finalize = false,
  }) =>
      guardApi(() async {
        final resp = await dio.put<dynamic>('/services/$id/report', data: {
          'issue_summary': issueSummary,
          'fix_summary': fixSummary,
          'remarks': remarks,
          'items': items,
          'finalize': finalize,
        });
        return ServiceReport.fromJson(resp.data as Map<String, dynamic>);
      });

  // ---- Media (photos + signature) ----
  Future<List<({String id, String kind, String? caption})>> listMedia(String id) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>('/services/$id/media');
        return [
          for (final e in (resp.data as List<dynamic>))
            (
              id: (e as Map<String, dynamic>)['id'] as String,
              kind: (e['kind'] as String?) ?? 'photo',
              caption: e['caption'] as String?,
            ),
        ];
      });

  Future<void> addMedia(
    String id, {
    required String kind,
    required String dataBase64,
    String contentType = 'image/jpeg',
    String? caption,
  }) =>
      guardApi(() async {
        await dio.post<dynamic>('/services/$id/media', data: {
          'kind': kind,
          'content_type': contentType,
          'data_base64': dataBase64,
          if (caption != null) 'caption': caption,
        });
      });

  Future<List<int>> mediaBytes(String id, String mediaId) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/services/$id/media/$mediaId',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });

  // ---- Invoice preview + cost override + finalize ----
  Future<ServiceInvoicePreview> invoicePreview(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/services/$id/invoice-preview');
        return ServiceInvoicePreview.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<ServiceRequest> requestOverride(String id, double amount, {String? note}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/services/$id/override', data: {
          'amount': amount,
          if (note != null && note.isNotEmpty) 'note': note,
        });
        return ServiceRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<ServiceRequest> decideOverride(String id, bool approve, {String? note}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/services/$id/override-decision', data: {
          'approve': approve,
          if (note != null && note.isNotEmpty) 'note': note,
        });
        return ServiceRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<ServiceRequest> finalize(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/services/$id/finalize');
        return ServiceRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<List<int>> summaryPdf(String id) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/services/$id/summary/pdf',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });

  Future<String> summaryLink(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/services/$id/summary/link');
        return (resp.data as Map<String, dynamic>)['url'] as String;
      });

  /// Send the service summary to the customer over the given channels
  /// (`whatsapp` / `email`); returns the per-channel results.
  Future<List<ShareResult>> summaryShare(String id, List<String> channels) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/services/$id/summary/share',
            data: {'channels': channels});
        return parseShareResults(resp.data as Map<String, dynamic>);
      });
}
