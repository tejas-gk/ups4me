import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';

/// Warehouse fulfilment view: central items running low + franchise stock that
/// is low/negative (needs a dispatch). SOW §13.
class DemandScreen extends ConsumerWidget {
  const DemandScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(stockDemandProvider);
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Fulfilment / demand')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(stockDemandProvider),
        child: async.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorRetry.list(
              message: e.toString(), onRetry: () => ref.invalidate(stockDemandProvider)),
          data: (d) => ListView(
            padding: kListPadding,
            children: [
              Text('Franchise stock to fulfil',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (d.franchiseLow.isEmpty)
                _empty(context, 'No franchise is low on stock.')
              else
                for (final r in d.franchiseLow)
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.productName, style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text(r.franchiseName,
                                  style: TextStyle(fontSize: 12, color: mutedColor(context))),
                            ],
                          ),
                        ),
                        StatusPill(
                          label: 'On hand ${r.onHand}',
                          tone: r.onHand < 0 ? StatusTone.danger : StatusTone.warning,
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 20),
              Text('Central warehouse low stock',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (d.centralLow.isEmpty)
                _empty(context, 'Central stock levels are healthy.')
              else
                for (final r in d.centralLow)
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(child: Text(r.productName, style: const TextStyle(fontWeight: FontWeight.w600))),
                        StatusPill(label: '${r.centralStock} left', tone: StatusTone.warning),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, String text) => AppCard(
        child: Row(children: [
          Icon(LucideIcons.checkCheck, size: 18, color: mutedColor(context)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: mutedColor(context)))),
        ]),
      );
}
