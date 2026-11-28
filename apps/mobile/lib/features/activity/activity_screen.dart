import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/audit_entry.dart';

/// Full-screen activity/audit log for one record. Reached from the "View
/// activity" button on the detail screens.
class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key, required this.resourceType, required this.resourceId});

  final String resourceType;
  final String resourceId;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: HeroAppBar(title: const Text('Activity')),
        body: ActivityList(resourceType: resourceType, resourceId: resourceId),
      );
}

/// A "View activity" button that pushes [ActivityScreen] for a record — the
/// single consistent entry point used across the detail screens.
class ActivityButton extends StatelessWidget {
  const ActivityButton({super.key, required this.resourceType, required this.resourceId});

  final String resourceType;
  final String resourceId;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                ActivityScreen(resourceType: resourceType, resourceId: resourceId),
          )),
          icon: const Icon(LucideIcons.history, size: 18),
          label: const Text('View activity'),
        ),
      );
}

/// Reusable audit-entry list — a ListView of [AppCard]s each showing the action,
/// a status transition pill, the actor and a timestamp. Mirrors the quotation
/// revision history. Server order is newest-first.
class ActivityList extends ConsumerWidget {
  const ActivityList({
    super.key,
    required this.resourceType,
    required this.resourceId,
    this.padding,
  });

  final String resourceType;
  final String resourceId;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (resourceType, resourceId);
    final async = ref.watch(auditLogProvider(key));
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorRetry(
        message: 'Could not load activity',
        onRetry: () => ref.invalidate(auditLogProvider(key)),
      ),
      data: (entries) {
        if (entries.isEmpty) {
          return EmptyState.list(
            icon: LucideIcons.history,
            title: 'No activity yet',
            subtitle: 'Actions on this record will appear here.',
          );
        }
        return ListView(
          padding: padding ?? kListPadding,
          children: [
            for (final e in entries) ...[
              _entryCard(context, e),
              const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }

  Widget _entryCard(BuildContext context, AuditEntry e) {
    final muted = mutedColor(context);
    final actor = e.actorName ?? e.actorEmail ?? 'System';
    final hasTransition = (e.statusFrom ?? '').isNotEmpty && (e.statusTo ?? '').isNotEmpty;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_prettyAction(e.action),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              if ((e.statusTo ?? '').isNotEmpty)
                StatusPill(label: _pretty(e.statusTo!), tone: StatusTone.info),
            ],
          ),
          if ((e.summary ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(e.summary!, style: TextStyle(fontSize: 13.5, color: muted)),
          ],
          if (hasTransition) ...[
            const SizedBox(height: 6),
            Text('${_pretty(e.statusFrom!)} → ${_pretty(e.statusTo!)}',
                style: TextStyle(fontSize: 12.5, color: muted)),
          ],
          const Divider(height: 20),
          Row(
            children: [
              Icon(LucideIcons.user, size: 14, color: muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  (e.actorRole ?? '').isNotEmpty ? '$actor · ${_pretty(e.actorRole!)}' : actor,
                  style: TextStyle(fontSize: 12.5, color: muted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(formatDateTime(e.createdAt), style: TextStyle(fontSize: 12.5, color: muted)),
            ],
          ),
        ],
      ),
    );
  }

  static String _pretty(String s) => s.replaceAll('_', ' ').replaceAll('-', ' ').trim();

  static String _prettyAction(String s) {
    final t = _pretty(s);
    if (t.isEmpty) return 'Activity';
    return t[0].toUpperCase() + t.substring(1);
  }
}
