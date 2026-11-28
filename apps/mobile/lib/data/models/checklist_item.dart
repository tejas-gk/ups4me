/// A site-readiness checklist line (mirrors backend `JobChecklistItemOut`).
/// `checked`/`note` are mutable so the screen can bind them locally.
class ChecklistItem {
  ChecklistItem({
    required this.id,
    required this.order,
    required this.label,
    required this.required,
    required this.checked,
    this.note,
  });

  final String id;
  final int order;
  final String label;
  final bool required;
  bool checked;
  String? note;

  factory ChecklistItem.fromJson(Map<String, dynamic> j) => ChecklistItem(
        id: j['id'] as String,
        order: (j['order'] as num?)?.toInt() ?? 0,
        label: (j['label'] as String?) ?? '',
        required: (j['required'] as bool?) ?? true,
        checked: (j['checked'] as bool?) ?? false,
        note: j['note'] as String?,
      );
}
