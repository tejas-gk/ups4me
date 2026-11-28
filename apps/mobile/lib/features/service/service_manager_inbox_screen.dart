import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/spare_part.dart';

/// Service-manager review queue (SOW §22): approve/fulfil spare-part requests,
/// accept faulty returns into inventory, and decide technician cost overrides.
class ServiceManagerInboxScreen extends ConsumerStatefulWidget {
  const ServiceManagerInboxScreen({super.key});

  @override
  ConsumerState<ServiceManagerInboxScreen> createState() => _ServiceManagerInboxScreenState();
}

class _ServiceManagerInboxScreenState extends ConsumerState<ServiceManagerInboxScreen> {
  String? _busyId;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _run(String id, Future<void> Function() action, String ok,
      VoidCallback onDone) async {
    setState(() => _busyId = id);
    try {
      await action();
      onDone();
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: HeroAppBar(
          title: const Text('Service inbox'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Parts'),
              Tab(text: 'Returns'),
              Tab(text: 'Overrides'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _partsTab(),
            _returnsTab(),
            _overridesTab(),
          ],
        ),
      ),
    );
  }

  // ---- Spare-part requests ----
  Widget _partsTab() {
    final async = ref.watch(sparePartInboxProvider);
    final repo = ref.read(sparePartsRepositoryProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(sparePartInboxProvider),
      child: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => _errorList(e, () => ref.invalidate(sparePartInboxProvider)),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState.list(icon: LucideIcons.wrench, title: 'No open part requests');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final r = list[i];
              final busy = _busyId == r.id;
              final pending = r.status == SparePartStatus.pending;
              return AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text('${r.items.length} part(s) · ${formatMoney(r.total)}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      StatusPill(label: r.status.label, tone: r.status.tone),
                    ]),
                    const SizedBox(height: 8),
                    for (final it in r.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text('• ${it.quantity}× ${it.productName}  (${formatMoney(it.unitPrice)})',
                            style: AppText.small(context)),
                      ),
                    if ((r.note ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(r.note!, style: AppText.small(context)),
                    ],
                    const SizedBox(height: 12),
                    if (pending)
                      Row(children: [
                        Expanded(
                          child: AppButton.outline(
                            label: 'Reject',
                            icon: LucideIcons.x,
                            onPressed: busy
                                ? null
                                : () => _run(r.id, () => repo.decide(r.id, false), 'Rejected',
                                    () { ref.invalidate(sparePartInboxProvider);ref.invalidate(sparePartRequestsProvider(r.serviceRequestId)); }),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PrimaryButton(
                            label: 'Approve',
                            icon: LucideIcons.check,
                            loading: busy,
                            onPressed: () => _run(r.id, () => repo.decide(r.id, true), 'Approved',
                                () { ref.invalidate(sparePartInboxProvider);ref.invalidate(sparePartRequestsProvider(r.serviceRequestId)); }),
                          ),
                        ),
                      ])
                    else
                      PrimaryButton(
                        label: 'Fulfil from stock',
                        icon: LucideIcons.packageCheck,
                        loading: busy,
                        onPressed: () => _run(r.id, () => repo.fulfill(r.id), 'Parts issued from stock',
                            () { ref.invalidate(sparePartInboxProvider);ref.invalidate(sparePartRequestsProvider(r.serviceRequestId)); }),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ---- Faulty returns ----
  Widget _returnsTab() {
    final async = ref.watch(sparePartReturnInboxProvider);
    final repo = ref.read(sparePartsRepositoryProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(sparePartReturnInboxProvider),
      child: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => _errorList(e, () => ref.invalidate(sparePartReturnInboxProvider)),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState.list(icon: LucideIcons.packageX, title: 'No returns to review');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final r = list[i];
              final busy = _busyId == r.id;
              return AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    if ((r.serial ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Serial ${r.serial}', style: AppText.small(context)),
                      ),
                    const SizedBox(height: 6),
                    Text('Fault: ${r.fault}', style: AppText.small(context)),
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: 'Accept → Faulty stock',
                      icon: LucideIcons.check,
                      loading: busy,
                      onPressed: () => _run(r.id, () => repo.acceptReturn(r.id), 'Return accepted',
                          () { ref.invalidate(sparePartReturnInboxProvider);ref.invalidate(faultyItemsProvider); }),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ---- Cost overrides ----
  Widget _overridesTab() {
    final async = ref.watch(serviceOverrideInboxProvider);
    final repo = ref.read(serviceRepositoryProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(serviceOverrideInboxProvider),
      child: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => _errorList(e, () => ref.invalidate(serviceOverrideInboxProvider)),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState.list(icon: LucideIcons.receipt, title: 'No cost overrides pending');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final s = list[i];
              final busy = _busyId == s.id;
              return AppCard(
                padding: const EdgeInsets.all(14),
                onTap: () => context.push('/services/${s.id}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(s.customer.name,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                      Text(formatMoney(s.overrideAmount ?? 0),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    Text(s.serviceNumber, style: AppText.small(context)),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: AppButton.outline(
                          label: 'Reject',
                          icon: LucideIcons.x,
                          onPressed: busy
                              ? null
                              : () => _run(s.id, () => repo.decideOverride(s.id, false), 'Override rejected',
                                  () { ref.invalidate(serviceOverrideInboxProvider);ref.invalidate(serviceProvider(s.id)); }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: PrimaryButton(
                          label: 'Approve',
                          icon: LucideIcons.check,
                          loading: busy,
                          onPressed: () => _run(s.id, () => repo.decideOverride(s.id, true), 'Override approved',
                              () { ref.invalidate(serviceOverrideInboxProvider);ref.invalidate(serviceProvider(s.id)); }),
                        ),
                      ),
                    ]),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _errorList(Object e, VoidCallback onRetry) =>
      ErrorRetry.list(message: e.toString(), onRetry: onRetry);
}
