import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';

/// The result of the customer-support assignee picker. A null [id] means
/// "auto-assign the least-loaded customer support" (resolved server-side).
class SupportAssigneeChoice {
  const SupportAssigneeChoice({this.id});
  final String? id;
}

/// Full-screen searchable picker of customer-support users in [franchiseId],
/// showing each one's live workload, plus an auto-assign shortcut. Reuses the
/// technician-picker pattern. Returns null if dismissed.
Future<SupportAssigneeChoice?> showSupportAssigneeSheet(
  BuildContext context,
  String franchiseId,
) {
  return showModalBottomSheet<SupportAssigneeChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _SupportAssigneeSheet(franchiseId: franchiseId),
  );
}

class _SupportAssigneeSheet extends ConsumerStatefulWidget {
  const _SupportAssigneeSheet({required this.franchiseId});
  final String franchiseId;

  @override
  ConsumerState<_SupportAssigneeSheet> createState() => _SupportAssigneeSheetState();
}

class _SupportAssigneeSheetState extends ConsumerState<_SupportAssigneeSheet> {
  String _query = '';
  late Future<List<({String id, String name, String role, int workload})>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref
        .read(supportCasesRepositoryProvider)
        .listCustomerSupport(widget.franchiseId);
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Assign customer support',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context).pop(const SupportAssigneeChoice()),
              icon: const Icon(LucideIcons.zap, size: 18),
              label: const Text('Auto-assign the least-loaded'),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search customer support',
              prefixIcon: Icon(LucideIcons.search, size: 18),
            ),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: FutureBuilder<List<({String id, String name, String role, int workload})>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Could not load customer support',
                        style: TextStyle(color: muted)),
                  );
                }
                final all = snap.data ?? const [];
                final list = _query.isEmpty
                    ? all
                    : all.where((t) => t.name.toLowerCase().contains(_query)).toList();
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('No customer support found', style: TextStyle(color: muted)),
                  );
                }
                return ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final t = list[i];
                    return AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      onTap: () =>
                          Navigator.of(context).pop(SupportAssigneeChoice(id: t.id)),
                      child: Row(
                        children: [
                          InitialsAvatar(initials: _initials(t.name), size: 38),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(t.name,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Text('${t.workload} active',
                              style: TextStyle(fontSize: 12.5, color: muted)),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
