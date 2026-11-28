import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/product.dart';

/// Technician requests spare parts against a service ticket (SOW §22).
/// Only "Spare Part" products are shown; the price and the coverage-adjusted
/// charge are surfaced per line so the technician sees the customer impact.
class SparePartRequestScreen extends ConsumerStatefulWidget {
  const SparePartRequestScreen({
    super.key,
    required this.serviceId,
    this.coverageType = 'none',
  });

  final String serviceId;
  final String coverageType;

  @override
  ConsumerState<SparePartRequestScreen> createState() => _SparePartRequestScreenState();
}

class _SparePartRequestScreenState extends ConsumerState<SparePartRequestScreen> {
  final _qty = <String, int>{};
  final _note = TextEditingController();
  String _search = '';
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// Coverage-adjusted charge for one unit of [p].
  double _charge(Product p) {
    final disc = switch (widget.coverageType) {
      'warranty' => p.warrantyDiscountPercent ?? 0,
      'amc' => p.amcDiscountPercent ?? 0,
      _ => 0.0,
    };
    return p.mrp * (1 - disc.clamp(0, 100) / 100);
  }

  Future<void> _submit(List<Product> products) async {
    final items = <({String productId, int quantity})>[];
    for (final p in products) {
      final n = _qty[p.id] ?? 0;
      if (n > 0) items.add((productId: p.id, quantity: n));
    }
    if (items.isEmpty) {
      _toast('Add at least one part');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(sparePartsRepositoryProvider).createRequest(
            serviceRequestId: widget.serviceId,
            items: items,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      ref.invalidate(sparePartRequestsProvider(widget.serviceId));
      if (!mounted) return;
      _toast('Spare-part request sent for approval');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(sparePartProductsProvider);
    final covered = widget.coverageType == 'warranty' || widget.coverageType == 'amc';
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Request spare parts')),
      body: Column(
        children: [
          if (covered)
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Text(
                'Coverage: ${widget.coverageType.toUpperCase()} — part charges are discounted accordingly.',
                style: AppText.small(context),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(LucideIcons.search, size: 18),
                hintText: 'Search spare parts…',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorRetry(
                message: 'Could not load spare parts',
                onRetry: () => ref.invalidate(sparePartProductsProvider),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return EmptyState.list(
                    icon: LucideIcons.wrench,
                    title: 'No spare parts in the catalog',
                    subtitle: 'Add "Spare Part" products in the web admin ledger.',
                  );
                }
                final q = _search.trim().toLowerCase();
                final filtered = list
                    .where((p) =>
                        q.isEmpty ||
                        p.name.toLowerCase().contains(q) ||
                        p.code.toLowerCase().contains(q))
                    .toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  children: [
                    for (final p in filtered) _row(p),
                    const SizedBox(height: 12),
                    LabeledField(
                      label: 'Note (optional)',
                      child: TextField(
                        controller: _note,
                        maxLines: 2,
                        decoration: const InputDecoration(hintText: 'Why these parts are needed'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          SafeArea(
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: PrimaryButton(
              label: 'Send request',
              icon: LucideIcons.send,
              loading: _busy,
              onPressed: () => _submit(async.value ?? const []),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(Product p) {
    final n = _qty[p.id] ?? 0;
    final charge = _charge(p);
    final discounted = charge < p.mrp - 0.5;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Row(children: [
                  Text('${p.code} · ${p.currentStock} in stock', style: AppText.small(context)),
                ]),
                const SizedBox(height: 2),
                Row(children: [
                  if (discounted) ...[
                    Text(
                      formatMoney(p.mrp),
                      style: AppText.small(context).copyWith(
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(formatMoney(charge),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                ]),
              ]),
            ),
            IconButton(
              onPressed: n > 0 ? () => setState(() => _qty[p.id] = n - 1) : null,
              icon: const Icon(LucideIcons.minus, size: 18),
            ),
            Text('$n', style: const TextStyle(fontWeight: FontWeight.w700)),
            IconButton(
              onPressed: () => setState(() => _qty[p.id] = n + 1),
              icon: const Icon(LucideIcons.plus, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
