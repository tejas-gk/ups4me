import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/product.dart';
import 'product_form_screen.dart';

/// HO warehouse product ledger — add/edit the catalog products stock is tracked for.
class ProductLedgerScreen extends ConsumerStatefulWidget {
  const ProductLedgerScreen({super.key});

  @override
  ConsumerState<ProductLedgerScreen> createState() => _ProductLedgerScreenState();
}

class _ProductLedgerScreenState extends ConsumerState<ProductLedgerScreen> {
  String _search = '';
  late Future<List<Product>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Product>> _load() async =>
      (await ref.read(productsRepositoryProvider).list(activeOnly: false, search: _search)).items;

  void _reload() => setState(() => _future = _load());

  Future<void> _openForm([Product? p]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProductFormScreen(product: p)),
    );
    if (saved == true) {
      ref.invalidate(productsProvider);
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Product ledger')),
      floatingActionButton: FloatingActionButton.extended(heroTag: null, 
        onPressed: () => _openForm(),
        icon: const Icon(LucideIcons.plus),
        label: const Text('New product'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(LucideIcons.search, size: 18),
                hintText: 'Search products…',
                isDense: true,
              ),
              onChanged: (v) {
                _search = v;
                _reload();
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Product>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const LoadingView();
                }
                if (snap.hasError) {
                  return ErrorRetry(message: 'Could not load products', onRetry: _reload);
                }
                final list = snap.data ?? const [];
                if (list.isEmpty) {
                  return Center(child: Text('No products yet.', style: TextStyle(color: mutedColor(context))));
                }
                return ListView.builder(
                  padding: kListPaddingFab,
                  itemCount: list.length,
                  itemBuilder: (context, i) => _tile(list[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(Product p) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          onTap: () => _openForm(p),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('${p.code} · ${p.currentStock} in stock · ${p.warrantyMonths}mo warranty',
                        style: AppText.small(context)),
                  ],
                ),
              ),
              Text(formatMoney(p.mrp), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 6),
              if (p.isOwnBrand)
                const AppBadge(label: 'UPS4ME', variant: BadgeVariant.secondary)
              else
                const AppBadge(label: 'Vendor', variant: BadgeVariant.outline),
            ],
          ),
        ),
      );
}
