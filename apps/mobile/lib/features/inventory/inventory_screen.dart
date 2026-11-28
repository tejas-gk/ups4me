import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/role.dart';
import '../../data/models/stock_level.dart';

/// The Inventory tab: per-franchise stock levels (SOW §13).
class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(stockProvider);
    final role = ref.watch(sessionProvider).value?.role;
    final canDispatch = role == Role.admin || (role?.isWarehouse ?? false);
    return Scaffold(
      floatingActionButton: canDispatch
          ? FloatingActionButton.extended(heroTag: null, 
              onPressed: () => context.push('/dispatch'),
              icon: const Icon(LucideIcons.truck, size: 18),
              label: const Text('Dispatch'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.read(stockProvider.notifier).refresh(),
        child: async.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorRetry.list(
              message: e.toString(), onRetry: () => ref.read(stockProvider.notifier).refresh()),
          data: (items) => ListView(
            padding: kListPaddingFab,
            children: [
              NavCard(
                icon: LucideIcons.scanLine,
                title: 'View serial-tracked units',
                onTap: () => context.push('/inventory/units'),
              ),
              _UntaggedCard(),
              // Faulty units are listed owner-scoped to every inventory role (warehouse
              // -> HO-owned, franchisee -> their own); fix/discard is gated in-screen.
              if (role == Role.admin ||
                  (role?.isWarehouse ?? false) ||
                  (role?.isFranchisee ?? false)) ...[
                const SizedBox(height: 10),
                NavCard(
                  icon: LucideIcons.packageX,
                  iconColor: AppStatus.foreground(StatusTone.danger, Theme.of(context).brightness == Brightness.dark),
                  title: 'Faulty units',
                  onTap: () => context.push('/inventory/faulty'),
                ),
              ],
              const SizedBox(height: 12),
              if (items.isEmpty)
                const EmptyState(
                  icon: LucideIcons.boxes,
                  title: 'No stock yet',
                  subtitle: 'Receiving a purchase order adds stock here.',
                )
              else
                for (final s in items) ...[_StockCard(stock: s), const SizedBox(height: 10)],
            ],
          ),
        ),
      ),
    );
  }
}

/// A quick-link to serialise untagged stock — shown only when some exists.
class _UntaggedCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(untaggedSummaryProvider).maybeWhen(
          data: (g) => g.fold<int>(0, (s, x) => s + x.count),
          orElse: () => 0,
        );
    if (total == 0) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: NavCard(
        icon: LucideIcons.scanLine,
        iconColor: AppStatus.foreground(StatusTone.warning, dark),
        title: 'Untagged stock · $total to serialise',
        onTap: () => context.push('/inventory/untagged'),
      ),
    );
  }
}

class _StockCard extends StatelessWidget {
  const _StockCard({required this.stock});
  final StockLevel stock;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final low = stock.quantity <= 3;
    final tone = low ? StatusTone.warning : StatusTone.success;
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 42, height: 42, alignment: Alignment.center,
            decoration: BoxDecoration(color: AppStatus.background(tone, dark), borderRadius: BorderRadius.circular(AppRadii.control)),
            child: Icon(LucideIcons.package, size: 20, color: AppStatus.foreground(tone, dark)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(stock.productName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text(stock.productCode, style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${stock.quantity}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppStatus.foreground(tone, dark))),
            Text('in stock', style: TextStyle(fontSize: 11.5, color: mutedColor(context))),
          ]),
        ],
      ),
    );
  }
}
