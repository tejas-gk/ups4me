/// In-app notification — mirrors
/// `backend/app/schemas/notification.py::NotificationOut`.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.eventKey,
    required this.title,
    required this.body,
    required this.createdAt,
    this.category,
    this.data = const {},
    this.isRead = false,
    this.readAt,
    this.targetType,
    this.targetId,
  });

  final String id;
  final String eventKey;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? category;
  final Map<String, dynamic> data;
  final bool isRead;
  final DateTime? readAt;

  /// Deep-link target for tap-to-navigate (e.g. 'lead', 'order') — maps to an
  /// in-app route together with [targetId].
  final String? targetType;
  final String? targetId;

  AppNotification copyWith({bool? isRead, DateTime? readAt}) => AppNotification(
        id: id,
        eventKey: eventKey,
        title: title,
        body: body,
        createdAt: createdAt,
        category: category,
        data: data,
        isRead: isRead ?? this.isRead,
        readAt: readAt ?? this.readAt,
        targetType: targetType,
        targetId: targetId,
      );

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: json['id'] as String,
        eventKey: (json['event_key'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        body: (json['body'] as String?) ?? '',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        category: json['category'] as String?,
        data: (json['data'] as Map<String, dynamic>?) ?? const {},
        isRead: (json['is_read'] as bool?) ?? false,
        readAt: DateTime.tryParse(json['read_at'] as String? ?? ''),
        targetType: json['target_type'] as String?,
        targetId: json['target_id'] as String?,
      );
}
