import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/sale_registry.dart';

/// Sale Registry (spec 6): every product ever sold + units sold, drilling into
/// the customers who own each product (with warranty / AMC coverage).
class SaleRegistryScreen extends ConsumerStatefulWidget {
  const SaleRegistryScreen({super.key});

  @override
  ConsumerState<SaleRegistryScreen> createState() => _SaleRegistryScreenState();
}

class _SaleRegistryScreenState extends ConsumerState<SaleRegistryScreen> {
  final _search = TextEditingController();
  late Future<List<SaleRegistryRow>> _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<SaleRegistryRow>> _load() =>
      ref.read(saleRegistryRepositoryProvider).products(search: _query.isEmpty ? null : _query);

  void _reload() => setState(() => _future = _load());

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Sale Registry')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              onSubmitted: (_) => _reload(),
              decoration: InputDecoration(
                hintText: 'Search by product code or name',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                suffixIcon: IconButton(
                  icon: const Icon(LucideIcons.arrowRight, size: 18),
                  onPressed: _reload,
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<SaleRegistryRow>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const LoadingView();
                }
                if (snap.hasError) {
                  return ErrorRetry(message: 'Could not load the sale registry', onRetry: _reload);
                }
                final rows = snap.data ?? const [];
                if (rows.isEmpty) {
                  return const EmptyState(
                    icon: LucideIcons.packageSearch,
                    title: 'No products sold yet',
                    subtitle: 'Sold products will appear here once orders are invoiced.',
                  );
                }
                return ListView.separated(
                  padding: kListPadding,
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _ProductCard(row: rows[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.row});
  final SaleRegistryRow row;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ProductCustomersScreen(product: row)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Row(children: [
                  Text(row.code, style: TextStyle(fontSize: 12, color: mutedColor(context))),
                  if (row.typeName != null) ...[
                    const SizedBox(width: 8),
                    AppBadge(label: row.typeName!, variant: BadgeVariant.secondary),
                  ],
                ]),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${row.unitsSold}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('units sold', style: TextStyle(fontSize: 11, color: mutedColor(context))),
            ],
          ),
          const SizedBox(width: 6),
          Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
        ],
      ),
    );
  }
}

enum _Cover { all, inWarranty, notInWarranty, amcActive }

extension on _Cover {
  String get label => switch (this) {
        _Cover.all => 'All',
        _Cover.inWarranty => 'In warranty',
        _Cover.notInWarranty => 'Not in warranty',
        _Cover.amcActive => 'AMC active',
      };
}

/// The customers who own a given product, with warranty / AMC filters + search.
class ProductCustomersScreen extends ConsumerStatefulWidget {
  const ProductCustomersScreen({super.key, required this.product});
  final SaleRegistryRow product;

  @override
  ConsumerState<ProductCustomersScreen> createState() => _ProductCustomersScreenState();
}

class _ProductCustomersScreenState extends ConsumerState<ProductCustomersScreen> {
  final _search = TextEditingController();
  _Cover _cover = _Cover.all;
  String _query = '';
  late Future<List<SaleRegistryCustomerRow>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<SaleRegistryCustomerRow>> _load() {
    final repo = ref.read(saleRegistryRepositoryProvider);
    return repo.customers(
      widget.product.productId,
      warranty: _cover == _Cover.inWarranty ? 'in' : (_cover == _Cover.notInWarranty ? 'out' : null),
      amc: _cover == _Cover.amcActive ? 'active' : null,
      search: _query.isEmpty ? null : _query,
    );
  }

  void _reload() => setState(() => _future = _load());

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(
        title: Text(widget.product.name, overflow: TextOverflow.ellipsis),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              onSubmitted: (_) => _reload(),
              decoration: InputDecoration(
                hintText: 'Search customer, order or invoice',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                suffixIcon: IconButton(
                  icon: const Icon(LucideIcons.arrowRight, size: 18),
                  onPressed: _reload,
                ),
              ),
            ),
          ),
          FilterChipBar<_Cover>(
            values: _Cover.values,
            selected: _cover,
            labelFor: (c) => c.label,
            onSelected: (c) {
              setState(() => _cover = c);
              _reload();
            },
          ),
          Expanded(
            child: FutureBuilder<List<SaleRegistryCustomerRow>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const LoadingView();
                }
                if (snap.hasError) {
                  return ErrorRetry(message: 'Could not load customers', onRetry: _reload);
                }
                final rows = snap.data ?? const [];
                if (rows.isEmpty) {
                  return const EmptyState(
                    icon: LucideIcons.users,
                    title: 'No customers',
                    subtitle: 'No customers match this product and filter.',
                  );
                }
                return ListView.separated(
                  padding: kListPadding,
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _CustomerCard(row: rows[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.row});
  final SaleRegistryCustomerRow row;

  @override
  Widget build(BuildContext context) {
    final latest = [row.latestOrderNumber, row.latestInvoiceNumber]
        .where((v) => (v ?? '').isNotEmpty)
        .join(' · ');
    return AppCard(
      onTap: () => context.push('/customers/${row.customerId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if ((row.code ?? '').isNotEmpty)
                      Text(row.code!, style: TextStyle(fontSize: 12, color: mutedColor(context))),
                    if ((row.phone ?? '').isNotEmpty)
                      Text(row.phone!, style: TextStyle(fontSize: 12, color: mutedColor(context))),
                  ],
                ),
              ),
              Text('${row.units} unit${row.units == 1 ? '' : 's'}',
                  style: TextStyle(fontSize: 12, color: mutedColor(context))),
            ],
          ),
          const SizedBox(height: 8),
          Row(children: [
            StatusPill(
              label: row.inWarranty ? 'In warranty' : 'Not in warranty',
              tone: row.inWarranty ? StatusTone.success : StatusTone.neutral,
            ),
            const SizedBox(width: 8),
            if (row.amcActive) const StatusPill(label: 'AMC active', tone: StatusTone.info),
          ]),
          if (latest.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(latest, style: TextStyle(fontSize: 12, color: mutedColor(context))),
          ],
        ],
      ),
    );
  }
}
