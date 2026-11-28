import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/product.dart';

/// A full-screen, searchable product picker with live per-franchise stock. Products
/// with zero stock are warned but still selectable (SOW Note 02). Returns the chosen
/// [Product] via `Navigator.pop`.
class ProductPickerScreen extends ConsumerStatefulWidget {
  const ProductPickerScreen({
    super.key,
    required this.franchiseId,
    this.addedQuantities = const <String, int>{},
  });
  final String franchiseId;

  /// Total quantity of each product already added to the current quotation draft,
  /// keyed by product id — used to show "Y added" and warn when it exceeds stock.
  final Map<String, int> addedQuantities;

  @override
  ConsumerState<ProductPickerScreen> createState() => _ProductPickerScreenState();
}

class _ProductPickerScreenState extends ConsumerState<ProductPickerScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productsProvider);
    final stock =
        ref.watch(quoteStockProvider(widget.franchiseId)).asData?.value ?? const <String, int>{};
    final dark = Theme.of(context).brightness == Brightness.dark;
    final warn = AppStatus.foreground(StatusTone.warning, dark);
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Add product')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search products',
                prefixIcon: Icon(LucideIcons.search, size: 18),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorRetry(
                message: 'Could not load products',
                onRetry: () => ref.invalidate(productsProvider),
              ),
              data: (products) {
                final filtered = _query.isEmpty
                    ? products
                    : products
                        .where((p) =>
                            p.name.toLowerCase().contains(_query) ||
                            p.code.toLowerCase().contains(_query))
                        .toList();
                if (filtered.isEmpty) {
                  return Center(
                    child: Text('No products found', style: TextStyle(color: mutedColor(context))),
                  );
                }
                return ListView.separated(
                  padding: kListPadding,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final p = filtered[i];
                    final qty = stock[p.id] ?? 0;
                    final added = widget.addedQuantities[p.id] ?? 0;
                    final out = qty <= 0;
                    // The draft already claims more of this product than exists —
                    // adding it pushes stock under. Flag amber/red.
                    final over = added > qty;
                    final flagged = out || over;
                    final flagColor = flagged ? warn : mutedColor(context);
                    return AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      onTap: () => Navigator.of(context).pop(p),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.name,
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                Text('${p.code} · ${formatMoney(p.mrp)}',
                                    style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(flagged ? LucideIcons.triangleAlert : LucideIcons.package,
                                      size: 13, color: flagColor),
                                  const SizedBox(width: 3),
                                  Text(
                                    out
                                        ? (added > 0 ? 'Out of stock · $added added' : 'Out of stock')
                                        : (added > 0 ? '$qty in stock · $added added' : '$qty in stock'),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: flagged ? warn : mutedColor(context),
                                        fontWeight: flagged ? FontWeight.w600 : FontWeight.w400),
                                  ),
                                ],
                              ),
                              if (over)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text('Exceeds available stock',
                                      style: TextStyle(
                                          fontSize: 11, fontWeight: FontWeight.w700, color: warn)),
                                ),
                            ],
                          ),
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
