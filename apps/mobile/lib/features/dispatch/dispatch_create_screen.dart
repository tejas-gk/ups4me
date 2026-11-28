import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/product.dart';

/// Create a stock transfer: a franchisee requests from HO, or the warehouse sends
/// stock directly (auto-picking units) to a chosen franchise.
class DispatchCreateScreen extends ConsumerStatefulWidget {
  const DispatchCreateScreen({super.key, required this.warehouse});
  final bool warehouse;

  @override
  ConsumerState<DispatchCreateScreen> createState() => _DispatchCreateScreenState();
}

class _DispatchCreateScreenState extends ConsumerState<DispatchCreateScreen> {
  final _qty = <String, int>{};
  String? _franchiseId;
  String _search = '';
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _submit() async {
    final lines = [
      for (final e in _qty.entries)
        if (e.value > 0) (productId: e.key, quantity: e.value),
    ];
    if (lines.isEmpty) {
      _toast('Add at least one product');
      return;
    }
    if (widget.warehouse && _franchiseId == null) {
      _toast('Choose a destination franchise');
      return;
    }
    setState(() => _busy = true);
    try {
      if (widget.warehouse) {
        await ref.read(dispatchRepositoryProvider).createDirect(
              franchiseId: _franchiseId!,
              lines: lines,
            );
      } else {
        await ref.read(dispatchRepositoryProvider).createRequest(lines);
      }
      ref.invalidate(dispatchListProvider(''));
      if (!mounted) return;
      _toast(widget.warehouse ? 'Dispatch created' : 'Request sent to warehouse');
      Navigator.of(context).pop();
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);
    final franchises = widget.warehouse ? ref.watch(franchisesProvider) : null;
    return Scaffold(
      appBar: HeroAppBar(title: Text(widget.warehouse ? 'Send stock' : 'Request stock')),
      body: Column(
        children: [
          if (widget.warehouse)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: franchises!.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => const Text('Could not load franchises'),
                data: (list) => LabeledField(
                  label: 'Destination franchise',
                  child: DropdownButtonFormField<String>(
                    initialValue: _franchiseId,
                    isExpanded: true,
                    hint: const Text('Choose a franchise'),
                    items: [
                      for (final f in list)
                        DropdownMenuItem(value: f.id, child: Text(f.name)),
                    ],
                    onChanged: (v) => setState(() => _franchiseId = v),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(LucideIcons.search, size: 18),
                hintText: 'Search products…',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: products.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorRetry(message: 'Could not load products', onRetry: () => ref.invalidate(productsProvider)),
              data: (list) {
                final q = _search.trim().toLowerCase();
                final filtered = list
                    .where((p) => q.isEmpty || p.name.toLowerCase().contains(q) || p.code.toLowerCase().contains(q))
                    .toList();
                return ListView.builder(
                  padding: kListPaddingFab,
                  itemCount: filtered.length,
                  itemBuilder: (context, i) => _row(filtered[i]),
                );
              },
            ),
          ),
          SafeArea(
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: PrimaryButton(
              label: widget.warehouse ? 'Create dispatch' : 'Send request',
              icon: LucideIcons.check,
              loading: _busy,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(Product p) {
    // The warehouse can only send HO central stock it actually holds; a
    // franchise request is not stock-bound (HO fulfils it later).
    final bounded = widget.warehouse;
    final cap = p.currentStock;
    final n = _qty[p.id] ?? 0;
    final outOfStock = bounded && cap <= 0;
    final atCap = bounded && n >= cap;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    outOfStock
                        ? '${p.code} · out of stock in HO'
                        : '${p.code} · ${p.currentStock} in HO stock',
                    style: AppText.small(context).copyWith(
                      color: outOfStock ? AppStatus.foreground(StatusTone.danger, Theme.of(context).brightness == Brightness.dark) : null,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: n > 0 ? () => setState(() => _qty[p.id] = n - 1) : null,
              icon: const Icon(LucideIcons.minus, size: 18),
            ),
            Text('$n', style: const TextStyle(fontWeight: FontWeight.w700)),
            IconButton(
              onPressed: atCap ? null : () => setState(() => _qty[p.id] = n + 1),
              icon: const Icon(LucideIcons.plus, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
