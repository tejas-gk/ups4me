import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/customer.dart';
import 'models/followup.dart';
import 'models/invoice.dart';
import 'models/lead.dart';
import 'models/order.dart';
import 'models/page.dart';

/// Sales-funnel leads (`/leads`).
class LeadsRepository {
  LeadsRepository(this.dio);

  final Dio dio;

  Future<Page<Lead>> list({
    String? status,
    String? source,
    String? search,
    int page = 1,
    int pageSize = 100,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/leads',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            if (status != null && status.isNotEmpty) 'status': status,
            if (source != null && source.isNotEmpty) 'source': source,
            if (search != null && search.isNotEmpty) 'search': search,
          },
        );
        return Page.fromJson(resp.data as Map<String, dynamic>, Lead.fromJson);
      });

  Future<Lead> get(String id) => guardApi(() async {
        final resp = await dio.get<dynamic>('/leads/$id');
        return Lead.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Lead> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/leads', data: body);
        return Lead.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Lead> update(String id, Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.patch<dynamic>('/leads/$id', data: body);
        return Lead.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Executives eligible to own a lead in the actor's franchise (+ HO pool),
  /// each with their current active-lead count. Powers the Assign picker.
  Future<List<({String id, String name, String role, int activeLeadCount})>>
      listAssignees() => guardApi(() async {
        final resp = await dio.get<dynamic>('/leads/assignees');
        return [
          for (final e in (resp.data as List<dynamic>))
            (
              id: (e as Map<String, dynamic>)['id'] as String,
              name: (e['full_name'] as String?) ?? '',
              role: (e['role'] as String?) ?? '',
              activeLeadCount: (e['active_lead_count'] as num?)?.toInt() ?? 0,
            ),
        ];
      });

  Future<Lead> assign(String id, String assigneeId) => guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/leads/$id/assign',
          data: {'assigned_to_id': assigneeId},
        );
        return Lead.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Lead> transition(String id, LeadStatus to) => guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/leads/$id/transition',
          data: {'status': to.wire},
        );
        return Lead.fromJson(resp.data as Map<String, dynamic>);
      });

  /// Convert an accepted lead from an approved quote → customer + order. The
  /// invoice is generated later, after the order's serial numbers are captured.
  Future<({Customer customer, Order order, Invoice? invoice})> convert(
    String id, {
    required String quotationId,
    String orderType = 'cash',
    String? billingAddress,
    String? deliveryAddress,
  }) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/leads/$id/convert',
          data: {
            'quotation_id': quotationId,
            'order_type': orderType,
            if (billingAddress != null && billingAddress.isNotEmpty)
              'billing_address': billingAddress,
            if (deliveryAddress != null && deliveryAddress.isNotEmpty)
              'delivery_address': deliveryAddress,
          },
        );
        final d = resp.data as Map<String, dynamic>;
        final inv = d['invoice'];
        return (
          customer: Customer.fromJson(d['customer'] as Map<String, dynamic>),
          order: Order.fromJson(d['order'] as Map<String, dynamic>),
          invoice: inv == null ? null : Invoice.fromJson(inv as Map<String, dynamic>),
        );
      });

  // --- Follow-ups (#6) ---
  Future<List<Followup>> listFollowups(String leadId) => guardApi(() async {
        final resp = await dio.get<dynamic>('/leads/$leadId/followups');
        return [
          for (final e in (resp.data as List<dynamic>))
            Followup.fromJson(e as Map<String, dynamic>),
        ];
      });

  Future<Followup> createFollowup(String leadId, {required String dueOn, String? note}) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/leads/$leadId/followups',
          data: {'due_on': dueOn, if (note != null && note.isNotEmpty) 'note': note},
        );
        return Followup.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Followup> completeFollowup(String followupId) => guardApi(() async {
        final resp = await dio.post<dynamic>('/leads/followups/$followupId/complete');
        return Followup.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<Followup> rescheduleFollowup(String followupId,
          {required String dueOn, String? note}) =>
      guardApi(() async {
        final resp = await dio.patch<dynamic>(
          '/leads/followups/$followupId',
          data: {'due_on': dueOn, if (note != null && note.isNotEmpty) 'note': note},
        );
        return Followup.fromJson(resp.data as Map<String, dynamic>);
      });
}
