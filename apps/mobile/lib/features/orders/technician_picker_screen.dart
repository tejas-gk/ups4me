import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';

/// The result of the technician picker. A null [id] means "auto-assign the
/// least-loaded technician" (resolved server-side).
class TechnicianChoice {
  const TechnicianChoice({this.id, required this.name});
  final String? id;
  final String name;
}

/// A full-screen, searchable technician picker showing each technician's live
/// workload, plus an auto-assign (least-loaded) shortcut. SOW §5/§7.
class TechnicianPickerScreen extends ConsumerStatefulWidget {
  const TechnicianPickerScreen({super.key, required this.orderId});
  final String orderId;

  @override
  ConsumerState<TechnicianPickerScreen> createState() => _TechnicianPickerScreenState();
}

class _TechnicianPickerScreenState extends ConsumerState<TechnicianPickerScreen> {
  String _query = '';
  late Future<List<({String id, String name, String role, int workload})>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(ordersRepositoryProvider).listTechnicians(widget.orderId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Assign technician')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context)
                  .pop(const TechnicianChoice(name: 'Auto-assigned (least loaded)')),
              icon: const Icon(LucideIcons.zap, size: 18),
              label: const Text('Auto-assign the least-loaded technician'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search technicians',
                prefixIcon: Icon(LucideIcons.search, size: 18),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<({String id, String name, String role, int workload})>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const LoadingView();
                }
                if (snap.hasError) {
                  return ErrorRetry(
                    message: 'Could not load technicians',
                    onRetry: () => setState(() {
                      _future = ref.read(ordersRepositoryProvider).listTechnicians(widget.orderId);
                    }),
                  );
                }
                final all = snap.data ?? const [];
                final list = _query.isEmpty
                    ? all
                    : all.where((t) => t.name.toLowerCase().contains(_query)).toList();
                if (list.isEmpty) {
                  return Center(
                    child: Text('No technicians found', style: TextStyle(color: mutedColor(context))),
                  );
                }
                return ListView.separated(
                  padding: kListPadding,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final t = list[i];
                    return AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      onTap: () =>
                          Navigator.of(context).pop(TechnicianChoice(id: t.id, name: t.name)),
                      child: Row(
                        children: [
                          InitialsAvatar(initials: _initials(t.name), size: 38),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(t.name,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Text('${t.workload} active',
                              style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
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

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}
