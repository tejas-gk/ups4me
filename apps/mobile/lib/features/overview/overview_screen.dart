import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/amc.dart';
import '../../data/models/dispatch_order.dart' as dispatch;
import '../../data/models/installation_job.dart';
import '../../data/models/lead.dart';
import '../../data/models/order.dart';
import '../../data/models/purchase_order.dart';
import '../../data/models/role.dart';
import '../../data/models/service_request.dart';
import '../../data/models/user.dart';
import '../../data/models/warranty.dart';
import '../dispatch/dispatch_detail_screen.dart';
import '../jobs/jobs_screen.dart' show slotLabel;

/// Dashboard quick-link into the Sale Registry (spec 6). Shown on the home of
/// every role that can read it (all except technician).
Widget _saleRegistryNav(BuildContext context) => NavCard(
      icon: LucideIcons.bookMarked,
      title: 'Sale Registry',
      subtitle: 'Products sold & who owns them',
      onTap: () => context.push('/sale-registry'),
    );

class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).value;
    if (user == null) return const SizedBox.shrink();
    final role = user.role;
    if (role.isTechnician) return _TechnicianOverview(user: user);
    if (role.isServiceManager) return _ServiceManagerOverview(user: user);
    if (role.isSupport) return _SupportOverview(user: user);
    if (role == Role.salesExecutive) return _SalesOverview(user: user);
    if (role.isWarehouseExecutive) return _WarehouseOverview(user: user);
    if (role.isBranchExecutive) return _FranchiseOverview(user: user);
    if (role.isLogisticsExecutive) return _LogisticsOverview(user: user);
    // Web-only roles (admin / ho_executive / finance / warehouse_manager /
    // franchise_manager) + any unknown: point them at the web app.
    return _WebOnlyOverview(user: user);
  }
}

/// Technician home: job status counts + an "up next" schedule pulled from
/// the same jobs list the Jobs tab shows.
class _TechnicianOverview extends ConsumerWidget {
  const _TechnicianOverview({required this.user});
  final User user;

  static const _activeStatuses = {
    JobStatus.siteVerified,
    JobStatus.inProgress,
    JobStatus.reportSubmitted,
    JobStatus.onHold,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsAsync = ref.watch(jobsProvider);
    final unread = ref.watch(unreadCountProvider).value ?? 0;

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(jobsProvider.notifier).refresh();
        ref.invalidate(unreadCountProvider);
      },
      child: ListView(
        padding: kListPadding.copyWith(top: 0),
        children: [
          _WelcomeHeader(user: user, unread: unread),
          const SizedBox(height: 6),
          jobsAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 40),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (e, _) => ErrorRetry(
              message: e.toString(),
              onRetry: () => ref.read(jobsProvider.notifier).refresh(),
            ),
            data: (jobs) => _content(context, jobs),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, List<InstallationJob> jobs) {
    final assigned = jobs.where((j) => j.status == JobStatus.assigned).length;
    final active = jobs.where((j) => _activeStatuses.contains(j.status)).length;
    final completed = jobs.where((j) => j.status == JobStatus.completed).length;

    final upNext = jobs
        .where((j) =>
            j.status != JobStatus.completed && j.status != JobStatus.cancelled)
        .toList()
      ..sort((a, b) {
        final x = a.slotStart, y = b.slotStart;
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return x.compareTo(y);
      });
    final next = upNext.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _MiniStat(label: 'Assigned', value: assigned, tone: StatusTone.info)),
            const SizedBox(width: 10),
            Expanded(child: _MiniStat(label: 'In progress', value: active, tone: StatusTone.warning)),
            const SizedBox(width: 10),
            Expanded(child: _MiniStat(label: 'Completed', value: completed, tone: StatusTone.success)),
          ],
        ),
        const SizedBox(height: 16),
        const _WarrantiesCard(),
        const SizedBox(height: 22),
        Text('Up next', style: AppText.cardTitle(context)),
        const SizedBox(height: 10),
        if (next.isEmpty)
          AppCard(
            child: Row(
              children: [
                Icon(LucideIcons.checkCheck, size: 18, color: mutedColor(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No active jobs — you’re all clear.',
                    style: AppText.muted(context),
                  ),
                ),
              ],
            ),
          )
        else
          for (final j in next) ...[
            _UpNextTile(job: j),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

/// Customer-support home: service ticket counts + tickets needing attention.
class _SupportOverview extends ConsumerWidget {
  const _SupportOverview({required this.user});
  final User user;

  static const _activeStatuses = {
    ServiceStatus.assigned,
    ServiceStatus.inspectionPending,
    ServiceStatus.waitingApproval,
    ServiceStatus.partsPending,
    ServiceStatus.inProgress,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(servicesProvider);
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(servicesProvider.notifier).refresh();
        ref.invalidate(unreadCountProvider);
      },
      child: ListView(
        padding: kListPadding.copyWith(top: 0),
        children: [
          _WelcomeHeader(user: user, unread: unread),
          const SizedBox(height: 6),
          _saleRegistryNav(context),
          const SizedBox(height: 12),
          async.when(
            loading: () => const Center(
              child: Padding(padding: EdgeInsets.only(top: 40), child: CircularProgressIndicator()),
            ),
            error: (e, _) => ErrorRetry(
              message: e.toString(),
              onRetry: () => ref.read(servicesProvider.notifier).refresh(),
            ),
            data: (items) => _content(context, items),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, List<ServiceRequest> items) {
    final open = items.where((r) => r.status == ServiceStatus.open).length;
    final active = items.where((r) => _activeStatuses.contains(r.status)).length;
    final closed = items.where((r) => r.status == ServiceStatus.closed).length;

    final upNext = items.where((r) => r.status == ServiceStatus.open || _activeStatuses.contains(r.status)).toList()
      ..sort((a, b) {
        final x = a.scheduledAt, y = b.scheduledAt;
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return x.compareTo(y);
      });
    final next = upNext.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _MiniStat(label: 'Open', value: open, tone: StatusTone.info)),
            const SizedBox(width: 10),
            Expanded(child: _MiniStat(label: 'In progress', value: active, tone: StatusTone.warning)),
            const SizedBox(width: 10),
            Expanded(child: _MiniStat(label: 'Closed', value: closed, tone: StatusTone.success)),
          ],
        ),
        const SizedBox(height: 14),
        const _OrdersCard(),
        const SizedBox(height: 12),
        const _AmcSummaryCard(),
        const SizedBox(height: 12),
        const _WarrantiesCard(),
        const SizedBox(height: 22),
        Text('Needs attention',
            style: AppText.cardTitle(context)),
        const SizedBox(height: 10),
        if (next.isEmpty)
          AppCard(
            child: Row(
              children: [
                Icon(LucideIcons.checkCheck, size: 18, color: mutedColor(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('No open tickets — all clear.',
                      style: AppText.muted(context)),
                ),
              ],
            ),
          )
        else
          for (final r in next) ...[
            _ServiceTile(request: r),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.request});
  final ServiceRequest request;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/services/${request.id}'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(request.customer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.cardTitle(context).copyWith(fontSize: 15)),
                const SizedBox(height: 3),
                Text(
                  [request.serviceNumber, request.serviceType.label].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small(context),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(label: request.status.label, tone: request.status.tone),
          const SizedBox(width: 2),
          Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
        ],
      ),
    );
  }
}

/// Warehouse-executive home: the supply work ASSIGNED to them — POs to obtain
/// (ordered) and dispatches to ship (approved) / in transit (dispatched).
class _WarehouseOverview extends ConsumerWidget {
  const _WarehouseOverview({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posAsync = ref.watch(purchaseOrdersProvider);
    final dispatchAsync = ref.watch(dispatchListProvider(''));
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(purchaseOrdersProvider.notifier).refresh();
        ref.invalidate(dispatchListProvider(''));
        ref.invalidate(unreadCountProvider);
      },
      child: ListView(
        padding: kListPadding.copyWith(top: 0),
        children: [
          _WelcomeHeader(user: user, unread: unread),
          const SizedBox(height: 6),
          _saleRegistryNav(context),
          const SizedBox(height: 12),
          Builder(builder: (context) {
            final pos = posAsync.value ?? const <PurchaseOrder>[];
            final dispatches = dispatchAsync.value ?? const <dispatch.DispatchOrder>[];
            final toObtain = pos
                .where((p) =>
                    p.status.isObtainable &&
                    p.assignedExecutiveId != null &&
                    p.assignedExecutiveId == user.id)
                .toList();
            final mine = dispatches
                .where((o) => o.assignedExecutiveId != null && o.assignedExecutiveId == user.id)
                .toList();
            final toShip =
                mine.where((o) => o.status == dispatch.DispatchStatus.approved).toList();
            final inTransit =
                mine.where((o) => o.status == dispatch.DispatchStatus.dispatched).length;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: _MiniStat(label: 'To obtain', value: toObtain.length, tone: StatusTone.info)),
                const SizedBox(width: 10),
                Expanded(child: _MiniStat(label: 'To ship', value: toShip.length, tone: StatusTone.warning)),
                const SizedBox(width: 10),
                Expanded(child: _MiniStat(label: 'In transit', value: inTransit, tone: StatusTone.success)),
              ]),
              const SizedBox(height: 16),
              AppCard(
                onTap: () => context.push('/products-ledger'),
                child: Row(children: [
                  const IconTile(icon: LucideIcons.boxes),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Product ledger', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                  Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
                ]),
              ),
              const SizedBox(height: 22),
              Text('To obtain', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (toObtain.isEmpty)
                AppCard(child: Row(children: [
                  Icon(LucideIcons.checkCheck, size: 18, color: mutedColor(context)),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Nothing assigned to obtain.', style: TextStyle(color: mutedColor(context)))),
                ]))
              else
                for (final p in toObtain.take(3)) ...[_PoTile(po: p), const SizedBox(height: 10)],
              const SizedBox(height: 12),
              Text('To ship', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (toShip.isEmpty)
                AppCard(child: Row(children: [
                  Icon(LucideIcons.checkCheck, size: 18, color: mutedColor(context)),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Nothing assigned to ship.', style: TextStyle(color: mutedColor(context)))),
                ]))
              else
                for (final o in toShip.take(3)) ...[_DispatchTile(order: o), const SizedBox(height: 10)],
            ]);
          }),
        ],
      ),
    );
  }
}

/// A dashboard preview tile for a dispatch → opens its detail screen.
class _DispatchTile extends StatelessWidget {
  const _DispatchTile({required this.order});
  final dispatch.DispatchOrder order;

  @override
  Widget build(BuildContext context) {
    final qty = order.lines.fold<int>(0, (s, l) => s + l.requestedQty);
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => DispatchDetailScreen(dispatchId: order.id)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(order.dispatchNumber, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
            const SizedBox(height: 3),
            Text('${order.lines.length} product(s) · $qty unit(s)', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
          ]),
        ),
        const SizedBox(width: 8),
        StatusPill(label: order.status.label, tone: order.status.tone),
        const SizedBox(width: 2),
        Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
      ]),
    );
  }
}

class _PoTile extends StatelessWidget {
  const _PoTile({required this.po});
  final PurchaseOrder po;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/procurement/${po.id}'),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(po.poNumber, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
            const SizedBox(height: 3),
            Text(po.vendor?.name ?? '${po.lines.length} items', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
          ]),
        ),
        const SizedBox(width: 8),
        StatusPill(label: po.status.label, tone: po.status.tone),
        const SizedBox(width: 2),
        Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
      ]),
    );
  }
}

/// Dashboard "AMC contracts" quick link (SOW §9) — the entry point to the AMC
/// surface (no dedicated bottom tab). Shows active + renewal-due counts.
class _AmcSummaryCard extends ConsumerWidget {
  const _AmcSummaryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AmcSummary? s = ref.watch(amcSummaryProvider).value;
    final active = s?.active ?? 0;
    final expiring = s?.expiringSoon ?? 0;
    return AppCard(
      onTap: () => context.push('/amc'),
      child: Row(
        children: [
          IconTile(icon: LucideIcons.shieldCheck),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('AMC contracts', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  active == 0
                      ? 'No active contracts'
                      : '$active active${expiring > 0 ? ' · $expiring renewal due' : ''}',
                  style: AppText.small(context),
                ),
              ],
            ),
          ),
          if (expiring > 0) ...[
            const StatusPill(label: 'Renewal due', tone: StatusTone.warning),
            const SizedBox(width: 6),
          ],
          Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
        ],
      ),
    );
  }
}

/// Dashboard "Warranties" quick link (SOW §8) — opens the warranty registry
/// (certificate download, on/off-site, extended cover).
class _WarrantiesCard extends ConsumerWidget {
  const _WarrantiesCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Warranty> ws = ref.watch(warrantiesProvider).value ?? const [];
    final active = ws.where((w) => w.isActive).length;
    return AppCard(
      onTap: () => context.push('/warranty'),
      child: Row(
        children: [
          IconTile(icon: LucideIcons.badgeCheck),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Warranties', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(active == 0 ? 'No active warranties' : '$active active',
                    style: AppText.small(context)),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
        ],
      ),
    );
  }
}

/// Dashboard "Orders" quick link (SOW §3) — the post-sale pipeline. The Order
/// is the central record; open one to run payment/dispatch/delivery/install/invoice.
class _OrdersCard extends ConsumerWidget {
  const _OrdersCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(ordersProvider).value ?? const <Order>[];
    final toDispatch = orders.where((o) => o.dispatchStatus != DispatchStatus.delivered).length;
    return AppCard(
      onTap: () => context.push('/orders'),
      child: Row(
        children: [
          IconTile(icon: LucideIcons.shoppingCart),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Orders', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  orders.isEmpty
                      ? 'No orders yet'
                      : '${orders.length} total${toDispatch > 0 ? ' · $toDispatch in progress' : ''}',
                  style: AppText.small(context),
                ),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, required this.tone});

  final String label;
  final int value;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = AppStatus.foreground(tone, dark);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small(context).copyWith(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.toDouble()),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => Text(
              '${v.round()}',
              style: AppText.number(context).copyWith(fontSize: 28),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpNextTile extends StatelessWidget {
  const _UpNextTile({required this.job});
  final InstallationJob job;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/jobs/${job.id}'),
      child: Row(
        children: [
          TimeTile(time: job.slotStart, tone: job.status.tone),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.customer.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.cardTitle(context),
                ),
                const SizedBox(height: 3),
                Text(
                  job.productName ?? slotLabel(job),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small(context).copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                StatusPill(label: job.status.label, tone: job.status.tone),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(LucideIcons.chevronRight, size: 20, color: mutedColor(context)),
        ],
      ),
    );
  }
}

/// Service Manager home (head of technicians): install-job + service counts,
/// and an Orders link (to schedule installs from invoices).
class _ServiceManagerOverview extends ConsumerWidget {
  const _ServiceManagerOverview({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsAsync = ref.watch(jobsProvider);
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(jobsProvider.notifier).refresh();
        ref.invalidate(unreadCountProvider);
      },
      child: ListView(
        padding: kListPadding.copyWith(top: 0),
        children: [
          _WelcomeHeader(user: user, unread: unread),
          const SizedBox(height: 6),
          jobsAsync.when(
            loading: () => const Center(
              child: Padding(padding: EdgeInsets.only(top: 40), child: CircularProgressIndicator()),
            ),
            error: (e, _) => ErrorRetry(
              message: e.toString(),
              onRetry: () => ref.read(jobsProvider.notifier).refresh(),
            ),
            data: (jobs) {
              final assigned = jobs.where((j) => j.status == JobStatus.assigned).length;
              final active = jobs
                  .where((j) => j.status != JobStatus.completed && j.status != JobStatus.cancelled)
                  .length;
              final done = jobs.where((j) => j.status == JobStatus.completed).length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: _MiniStat(label: 'Assigned', value: assigned, tone: StatusTone.info)),
                    const SizedBox(width: 10),
                    Expanded(child: _MiniStat(label: 'Active', value: active, tone: StatusTone.warning)),
                    const SizedBox(width: 10),
                    Expanded(child: _MiniStat(label: 'Completed', value: done, tone: StatusTone.success)),
                  ]),
                  const SizedBox(height: 16),
                  const _OrdersCard(),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Sales-funnel home: lead status counts + recent open leads.
class _SalesOverview extends ConsumerWidget {
  const _SalesOverview({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leadsAsync = ref.watch(leadsProvider);
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(leadsProvider.notifier).refresh();
        ref.invalidate(unreadCountProvider);
      },
      child: ListView(
        padding: kListPadding.copyWith(top: 0),
        children: [
          _WelcomeHeader(user: user, unread: unread),
          const SizedBox(height: 6),
          _saleRegistryNav(context),
          const SizedBox(height: 12),
          leadsAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 40),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (e, _) => ErrorRetry(
              message: e.toString(),
              onRetry: () => ref.read(leadsProvider.notifier).refresh(),
            ),
            data: (leads) => _content(context, leads),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, List<Lead> leads) {
    final fresh = leads.where((l) => l.status == LeadStatus.newLead).length;
    final active = leads
        .where((l) => l.status != LeadStatus.won && l.status != LeadStatus.lost)
        .length;
    final won = leads.where((l) => l.status == LeadStatus.won).length;
    final recent = leads
        .where((l) => l.status != LeadStatus.won && l.status != LeadStatus.lost)
        .take(3)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _MiniStat(label: 'New', value: fresh, tone: StatusTone.info)),
            const SizedBox(width: 10),
            Expanded(child: _MiniStat(label: 'Active', value: active, tone: StatusTone.warning)),
            const SizedBox(width: 10),
            Expanded(child: _MiniStat(label: 'Won', value: won, tone: StatusTone.success)),
          ],
        ),
        const SizedBox(height: 16),
        const _OrdersCard(),
        const SizedBox(height: 12),
        const _AmcSummaryCard(),
        const SizedBox(height: 12),
        const _WarrantiesCard(),
        const SizedBox(height: 22),
        Text('Recent leads',
            style: AppText.cardTitle(context)),
        const SizedBox(height: 10),
        if (recent.isEmpty)
          AppCard(
            child: Row(
              children: [
                Icon(LucideIcons.target, size: 18, color: mutedColor(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('No open leads — add one from the Leads tab.',
                      style: AppText.muted(context)),
                ),
              ],
            ),
          )
        else
          for (final l in recent) ...[
            _LeadTile(lead: l),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _LeadTile extends StatelessWidget {
  const _LeadTile({required this.lead});
  final Lead lead;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/leads/${lead.id}'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lead.customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.cardTitle(context).copyWith(fontSize: 15)),
                const SizedBox(height: 3),
                Text(
                  [lead.leadNumber, if ((lead.locationLabel ?? '').isNotEmpty) lead.locationLabel!]
                      .join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small(context),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(label: lead.status.label, tone: lead.status.tone),
          const SizedBox(width: 2),
          Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
        ],
      ),
    );
  }
}

class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({required this.user, required this.unread});

  final User user;
  final int unread;

  static String _greeting(DateTime now) {
    if (now.hour < 12) return 'Good morning';
    if (now.hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final soft = Colors.white.withValues(alpha: 0.76);
    return FullBleed(
      child: HeroBand(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InitialsAvatar(
                  initials: user.initials,
                  imageUrl: user.avatarUrl,
                  size: 46,
                  onHero: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _greeting(now),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: soft),
                      ),
                      Text(
                        user.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                if (unread > 0)
                  HeroPill(
                    label: '$unread new',
                    dot: const Color(0xFFFFC46B),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              DateFormat('EEEE, d MMMM').format(now),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
                height: 1.1,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              unread == 0
                  ? 'You’re all caught up.'
                  : 'You have $unread unread notification${unread == 1 ? '' : 's'}.',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: soft),
            ),
          ],
        ),
      ),
    );
  }
}

/// Franchise-executive home: incoming shipments ASSIGNED to them to receive,
/// plus quick links into the branch supply surfaces (inventory tagging + faulty).
class _FranchiseOverview extends ConsumerWidget {
  const _FranchiseOverview({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dispatchAsync = ref.watch(dispatchListProvider(''));
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(dispatchListProvider(''));
        ref.invalidate(unreadCountProvider);
      },
      child: ListView(
        padding: kListPadding.copyWith(top: 0),
        children: [
          _WelcomeHeader(user: user, unread: unread),
          const SizedBox(height: 6),
          Builder(builder: (context) {
            final dispatches = dispatchAsync.value ?? const <dispatch.DispatchOrder>[];
            final mine = dispatches
                .where((o) => o.receiveExecutiveId != null && o.receiveExecutiveId == user.id)
                .toList();
            final toReceive =
                mine.where((o) => o.status == dispatch.DispatchStatus.dispatched).toList();
            final received =
                mine.where((o) => o.status == dispatch.DispatchStatus.received).length;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: _MiniStat(label: 'To receive', value: toReceive.length, tone: StatusTone.warning)),
                const SizedBox(width: 10),
                Expanded(child: _MiniStat(label: 'Received', value: received, tone: StatusTone.success)),
              ]),
              const SizedBox(height: 16),
              Text('Incoming', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (toReceive.isEmpty)
                AppCard(child: Row(children: [
                  Icon(LucideIcons.checkCheck, size: 18, color: mutedColor(context)),
                  const SizedBox(width: 10),
                  Expanded(child: Text('No incoming shipments assigned to you.', style: TextStyle(color: mutedColor(context)))),
                ]))
              else
                for (final o in toReceive.take(3)) ...[_DispatchTile(order: o), const SizedBox(height: 10)],
            ]);
          }),
          const SizedBox(height: 12),
          _saleRegistryNav(context),
          const SizedBox(height: 10),
          NavCard(
            icon: LucideIcons.scanLine,
            title: 'Serial-tracked units',
            subtitle: 'Tag & inspect stock on hand',
            onTap: () => context.push('/inventory/units'),
          ),
          const SizedBox(height: 10),
          NavCard(
            icon: LucideIcons.packageX,
            iconColor: AppStatus.foreground(
                StatusTone.danger, Theme.of(context).brightness == Brightness.dark),
            title: 'Faulty parts',
            subtitle: 'Disposition returned units',
            onTap: () => context.push('/inventory/faulty'),
          ),
        ],
      ),
    );
  }
}

/// Logistics-executive home: delivery pipeline counts off the order list
/// (the full Orders list lives in the bottom tab).
class _LogisticsOverview extends ConsumerWidget {
  const _LogisticsOverview({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(ordersProvider);
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(ordersProvider.notifier).refresh();
        ref.invalidate(unreadCountProvider);
      },
      child: ListView(
        padding: kListPadding.copyWith(top: 0),
        children: [
          _WelcomeHeader(user: user, unread: unread),
          const SizedBox(height: 6),
          ordersAsync.when(
            loading: () => const Center(
              child: Padding(padding: EdgeInsets.only(top: 40), child: CircularProgressIndicator()),
            ),
            error: (e, _) => ErrorRetry(
              message: e.toString(),
              onRetry: () => ref.read(ordersProvider.notifier).refresh(),
            ),
            data: (orders) {
              final delivered =
                  orders.where((o) => o.dispatchStatus == DispatchStatus.delivered).length;
              final toDeliver = orders.length - delivered;
              return Row(
                children: [
                  Expanded(child: _MiniStat(label: 'To deliver', value: toDeliver, tone: StatusTone.warning)),
                  const SizedBox(width: 10),
                  Expanded(child: _MiniStat(label: 'Delivered', value: delivered, tone: StatusTone.success)),
                  const SizedBox(width: 10),
                  Expanded(child: _MiniStat(label: 'Total', value: orders.length, tone: StatusTone.info)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Minimal home for web-only roles (admin / ho_executive / finance /
/// warehouse_manager / franchise_manager). Their operational surfaces live in
/// the web app; the mobile app only carries alerts + profile for them.
class _WebOnlyOverview extends ConsumerWidget {
  const _WebOnlyOverview({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return ListView(
      padding: kListPadding.copyWith(top: 0),
      children: [
        _WelcomeHeader(user: user, unread: unread),
        const SizedBox(height: 6),
        AppCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconTile(icon: LucideIcons.monitor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Use the web app for this role',
                        style: AppText.cardTitle(context).copyWith(fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(
                      'The ${user.role.label} workspace lives on the web app. '
                      'You can still review notifications and manage your profile here.',
                      style: AppText.small(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
