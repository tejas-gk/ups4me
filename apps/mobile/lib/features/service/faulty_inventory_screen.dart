import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/inventory_item.dart';
import '../../data/models/role.dart';

/// Faulty inventory (SOW §22 + UAT): returned faulty spare parts and units marked
/// Faulty/Damaged from stock. Owner-scoped (warehouse -> HO units, franchisee ->
/// their own). Roles holding faulty:manage repair a unit back into stock
/// ("Fixed") or write it off ("Discard"); others see the list read-only.
/// Faulty units are never pickable for fulfilment.
class FaultyInventoryScreen extends ConsumerStatefulWidget {
  const FaultyInventoryScreen({super.key});

  @override
  ConsumerState<FaultyInventoryScreen> createState() => _FaultyInventoryScreenState();
}

class _FaultyInventoryScreenState extends ConsumerState<FaultyInventoryScreen> {
  String? _busyId;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _run(String id, Future<InventoryItem> Function() action, String ok) async {
    setState(() => _busyId = id);
    try {
      await action();
      ref.invalidate(faultyItemsProvider);
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(faultyItemsProvider);
    final repo = ref.read(sparePartsRepositoryProvider);
    // Mirrors backend Perm.FAULTY_MANAGE (admin, franchise manager, warehouse manager).
    final role = ref.watch(sessionProvider).value?.role;
    final canManage = role == Role.admin ||
        role == Role.franchiseManager ||
        role == Role.warehouseManager;
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Faulty inventory')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(faultyItemsProvider),
        child: async.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorRetry.list(
              message: e.toString(), onRetry: () => ref.invalidate(faultyItemsProvider)),
          data: (items) {
            if (items.isEmpty) {
              return EmptyState.list(
                icon: LucideIcons.packageCheck,
                title: 'No faulty units',
                subtitle: 'Accepted faulty returns and units marked faulty land here.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final it = items[i];
                final busy = _busyId == it.id;
                return AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(it.productName,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                          ),
                          StatusPill(label: 'Faulty', tone: StatusTone.danger),
                        ],
                      ),
                      if ((it.ups4meSerial ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(children: [
                            Icon(LucideIcons.hash, size: 14, color: mutedColor(context)),
                            const SizedBox(width: 6),
                            Text(it.ups4meSerial!, style: AppText.small(context)),
                          ]),
                        ),
                      if (canManage) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: AppButton.outline(
                                label: 'Discard',
                                icon: LucideIcons.trash2,
                                onPressed: busy ? null : () => _run(it.id, () => repo.discard(it.id), 'Written off'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: PrimaryButton(
                                label: 'Fixed',
                                icon: LucideIcons.wrench,
                                loading: busy,
                                onPressed: () => _run(it.id, () => repo.markFixed(it.id), 'Returned to stock'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
