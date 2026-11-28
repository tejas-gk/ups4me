/// A scheduled lead follow-up — mirrors backend `FollowupOut`.
class Followup {
  const Followup({
    required this.id,
    required this.leadId,
    required this.dueOn,
    required this.status,
    this.note,
    this.completedAt,
    this.createdAt,
  });

  final String id;
  final String leadId;
  final DateTime dueOn;
  final String status; // open | done
  final String? note;
  final DateTime? completedAt;
  final DateTime? createdAt;

  bool get isDone => status == 'done';

  factory Followup.fromJson(Map<String, dynamic> j) => Followup(
        id: j['id'] as String,
        leadId: (j['lead_id'] as String?) ?? '',
        dueOn: DateTime.tryParse(j['due_on'] as String? ?? '') ?? DateTime.now(),
        status: (j['status'] as String?) ?? 'open',
        note: j['note'] as String?,
        completedAt: DateTime.tryParse(j['completed_at'] as String? ?? ''),
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
