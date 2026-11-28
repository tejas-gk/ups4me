import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/notification.dart';
import 'models/page.dart';

/// The caller's own notifications (`/notifications`).
class NotificationsRepository {
  NotificationsRepository(this.dio);

  final Dio dio;

  Future<Page<AppNotification>> list({int page = 1, int pageSize = 30}) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/notifications',
          queryParameters: {'page': page, 'page_size': pageSize},
        );
        return Page.fromJson(
          resp.data as Map<String, dynamic>,
          AppNotification.fromJson,
        );
      });

  Future<int> unreadCount() => guardApi(() async {
        final resp = await dio.get<dynamic>('/notifications/unread-count');
        return ((resp.data as Map<String, dynamic>)['count'] as num?)?.toInt() ??
            0;
      });

  Future<void> markRead(String id) => guardApi(() async {
        await dio.post<dynamic>('/notifications/$id/read');
      });

  Future<void> markAllRead() => guardApi(() async {
        await dio.post<dynamic>('/notifications/read-all');
      });
}
