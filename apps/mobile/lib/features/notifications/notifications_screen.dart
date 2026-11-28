import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/notification.dart';

String _timeAgo(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return DateFormat.yMMMd().format(dt);
}

/// Maps a notification's `target_type`/`target_id` to an in-app go_router path.
///
/// Returns null when there is no destination — an unknown `target_type`, or an
/// id-based route whose `target_id` is missing — in which case the caller marks
/// the notification read without navigating. (Every returned path is a real
/// route in `lib/app/router.dart`; warranty and dispatch have no detail route on
/// mobile, so they go to their list screens.)
String? _linkFor(AppNotification n) {
  final id = n.targetId;
  switch (n.targetType) {
    case 'lead':
      return id == null ? null : '/leads/$id';
    case 'quotation':
      return id == null ? null : '/quotations/$id';
    case 'order':
      return id == null ? null : '/orders/$id';
    case 'invoice':
      return id == null ? null : '/invoices/$id';
    case 'purchase_order':
      return id == null ? null : '/procurement/$id';
    case 'installation':
      return id == null ? null : '/jobs/$id'; // mobile uses /jobs
    case 'amc':
      return id == null ? null : '/amc/$id';
    case 'service':
      return id == null ? null : '/services/$id'; // plural on mobile
    case 'customer':
      return id == null ? null : '/customers/$id';
    case 'warranty':
      return '/warranty'; // no detail route on mobile — list
    case 'warranty_approval':
      return '/warranty-approvals';
    case 'dispatch':
      return '/dispatch'; // no detail route on mobile — list
    case 'inventory':
      return '/inventory';
    default:
      return null;
  }
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notificationsProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
      child: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry.list(
          message: e.toString(),
          onRetry: () => ref.read(notificationsProvider.notifier).refresh(),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyState.list(
              icon: LucideIcons.bell,
              title: 'No notifications yet',
              subtitle: 'You’re all caught up.',
            );
          }
          final hasUnread = items.any((n) => !n.isRead);
          return ListView(
            padding: kListPadding,
            children: [
              if (hasUnread)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () =>
                        ref.read(notificationsProvider.notifier).markAllRead(),
                    icon: const Icon(LucideIcons.checkCheck, size: 16),
                    label: const Text('Mark all read'),
                  ),
                ),
              for (final n in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Dismissible(
                    key: ValueKey(n.id),
                    direction: n.isRead
                        ? DismissDirection.none
                        : DismissDirection.startToEnd,
                    background: const _SwipeMarkReadBackground(),
                    confirmDismiss: (_) async {
                      if (!n.isRead) {
                        await ref
                            .read(notificationsProvider.notifier)
                            .markRead(n.id);
                      }
                      return false; // keep the tile; it just flips to read
                    },
                    child: _NotificationTile(
                      n: n,
                      onTap: () {
                        if (!n.isRead) {
                          ref
                              .read(notificationsProvider.notifier)
                              .markRead(n.id);
                        }
                        final path = _linkFor(n);
                        if (path != null) context.push(path);
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.n, this.onTap});

  final AppNotification n;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5, right: 10),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: n.isRead ? Colors.transparent : accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        n.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight:
                              n.isRead ? FontWeight.w500 : FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _timeAgo(n.createdAt),
                      style: TextStyle(fontSize: 11, color: mutedColor(context)),
                    ),
                  ],
                ),
                if ((n.category ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      n.category!,
                      style:
                          TextStyle(fontSize: 11, color: mutedColor(context)),
                    ),
                  ),
                ],
                if (n.body.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    n.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, color: mutedColor(context), height: 1.35),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwipeMarkReadBackground extends StatelessWidget {
  const _SwipeMarkReadBackground();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppStatus.foreground(StatusTone.success, dark);
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 24),
      decoration: BoxDecoration(
        color: AppStatus.background(StatusTone.success, dark),
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.checkCheck, size: 18, color: fg),
          const SizedBox(width: 8),
          Text('Mark read', style: TextStyle(fontWeight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}
