import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/checklist_item.dart';
import 'models/installation_job.dart';
import 'models/installation_media.dart';
import 'models/installation_report.dart';
import 'models/page.dart';
import 'models/warranty_extension.dart';

/// Technician-facing installation jobs (`/installations`).
class InstallationsRepository {
  InstallationsRepository(this.dio);

  final Dio dio;

  Future<Page<InstallationJob>> list({
    String? status,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/installations',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            if (status != null && status.isNotEmpty) 'status': status,
          },
        );
        return Page.fromJson(
          resp.data as Map<String, dynamic>,
          InstallationJob.fromJson,
        );
      });

  Future<InstallationJob> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/installations/$id');
        return InstallationJob.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Reschedule a job before it starts (409 otherwise): reassign the technician
  /// and/or edit the date/site/products. Only non-null fields are sent.
  Future<InstallationJob> reschedule(
    String id, {
    String? technicianId,
    String? siteAddress,
    String? slotStart,
    String? slotEnd,
    List<Map<String, dynamic>>? items,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/installations/$id/reschedule',
          data: {
            if (technicianId != null) 'technician_id': technicianId,
            if (siteAddress != null) 'site_address': siteAddress,
            if (slotStart != null) 'slot_start': slotStart,
            if (slotEnd != null) 'slot_end': slotEnd,
            if (items != null) 'items': items,
          },
        );
        return InstallationJob.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Dispatch: create an installation job (optionally assigning a technician).
  Future<InstallationJob> createJob(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/installations', data: body);
        return InstallationJob.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Assignable technicians in the actor's franchise (for the dispatch picker).
  Future<List<({String id, String name})>> listTechnicians() => guardApi(() async {
        final resp = await dio.get<dynamic>('/installations/technicians');
        return (resp.data as List<dynamic>)
            .map((e) => (
                  id: (e as Map<String, dynamic>)['id'] as String,
                  name: (e['full_name'] as String?) ?? '',
                ))
            .toList();
      });

  Future<InstallationJob> start(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/installations/$id/start');
        return InstallationJob.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<InstallationJob> hold(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/installations/$id/hold');
        return InstallationJob.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Site-readiness checklist (assigned -> site_verified) ---------------

  Future<List<ChecklistItem>> getChecklist(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/installations/$id/checklist');
        return (resp.data as List<dynamic>)
            .map((e) => ChecklistItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  Future<List<ChecklistItem>> saveChecklist(
    String id,
    List<ChecklistItem> items,
  ) =>
      guardApi(() async {
        final resp = await dio.put<dynamic>(
          '/installations/$id/checklist',
          data: {
            'items': [
              for (final i in items)
                {'id': i.id, 'checked': i.checked, 'note': i.note},
            ],
          },
        );
        return (resp.data as List<dynamic>)
            .map((e) => ChecklistItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  // --- Begin install (site_verified -> in_progress) -----------------------

  Future<InstallationJob> begin(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/installations/$id/begin');
        return InstallationJob.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Commissioning report (in_progress -> report_submitted) -------------

  Future<InstallationReport?> getReport(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/installations/$id/report');
        final data = resp.data;
        if (data == null) return null;
        return InstallationReport.fromJson(data as Map<String, dynamic>);
      });

  Future<InstallationReport> saveReport(
    String id, {
    String? remarks,
    required List<ReportItem> items,
    bool finalize = false,
  }) =>
      guardApi(() async {
        final resp = await dio.put<dynamic>('/installations/$id/report', data: {
          'remarks': ?remarks,
          'items': [for (final it in items) it.toJson()],
          'finalize': finalize,
        });
        return InstallationReport.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Warranty section (post-report) ------------------------------------
  Future<InstallationJob> registerWarranties(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/installations/$id/warranties/register');
        return InstallationJob.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<List<WarrantyExtensionRequest>> listExtensions(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/installations/$id/warranty-extension');
        return [
          for (final e in (resp.data as List<dynamic>))
            WarrantyExtensionRequest.fromJson(e as Map<String, dynamic>),
        ];
      });

  Future<WarrantyExtensionRequest> requestExtension(
    String id, {
    required List<String> warrantyIds,
    required int totalMonths,
    String? note,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>('/installations/$id/warranty-extension', data: {
          'warranty_ids': warrantyIds,
          'total_months': totalMonths,
          if (note != null && note.isNotEmpty) 'note': note,
        });
        return WarrantyExtensionRequest.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Complete (report_submitted -> completed) ---------------------------
  Future<InstallationJob> complete(String id) => guardApi(() async {
        final resp = await dio.post<dynamic>('/installations/$id/complete');
        return InstallationJob.fromJson(resp.data as Map<String, dynamic>);
      });

  // --- Site photos + customer signature (SOW §7/§19) ----------------------

  Future<List<InstallationMedia>> listMedia(String jobId) => guardApi(() async {
        final resp = await dio.get<dynamic>('/installations/$jobId/media');
        return (resp.data as List<dynamic>)
            .map((e) => InstallationMedia.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  Future<InstallationMedia> addMedia(
    String jobId, {
    required String kind,
    required String dataBase64,
    String contentType = 'image/png',
    String? caption,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/installations/$jobId/media',
          data: {
            'kind': kind,
            'content_type': contentType,
            'data_base64': dataBase64,
            if (caption != null && caption.isNotEmpty) 'caption': caption,
          },
        );
        return InstallationMedia.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<List<int>> mediaBytes(String jobId, String mediaId) => guardApi(() async {
        final resp = await dio.get<List<int>>(
          '/installations/$jobId/media/$mediaId',
          options: Options(responseType: ResponseType.bytes),
        );
        return resp.data ?? const [];
      });
}
