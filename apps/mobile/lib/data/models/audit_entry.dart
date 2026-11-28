/// One entry in the activity / audit trail for a record — mirrors the backend
/// `/audit` response. Newest-first ordering is preserved by the server.
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.resourceType,
    required this.resourceId,
    this.actorName,
    this.actorEmail,
    this.actorPhone,
    this.actorRole,
    this.statusFrom,
    this.statusTo,
    this.summary,
    this.createdAt,
  });

  final String id;
  final String action;
  final String resourceType;
  final String resourceId;
  final String? actorName;
  final String? actorEmail;
  final String? actorPhone;
  final String? actorRole;
  final String? statusFrom;
  final String? statusTo;
  final String? summary;
  final DateTime? createdAt;

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
        id: j['id'] as String,
        action: (j['action'] as String?) ?? '',
        resourceType: (j['resource_type'] as String?) ?? '',
        resourceId: (j['resource_id'] as String?) ?? '',
        actorName: j['actor_name'] as String?,
        actorEmail: j['actor_email'] as String?,
        actorPhone: j['actor_phone'] as String?,
        actorRole: j['actor_role'] as String?,
        statusFrom: j['status_from'] as String?,
        statusTo: j['status_to'] as String?,
        summary: j['summary'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
