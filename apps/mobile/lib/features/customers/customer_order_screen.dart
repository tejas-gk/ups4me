import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/customer.dart';
import '../../data/models/product.dart';
import '../../data/models/quotation.dart';

/// Create an order for an EXISTING customer: build a quotation (reusing the
/// approval + order-creation flow), seeded from the customer (SOW §3/§5).
class CustomerOrderScreen extends ConsumerStatefulWidget {
  const CustomerOrderScreen({super.key, required this.customer});
  final Customer customer;

  @override
  ConsumerState<CustomerOrderScreen> createState() => _CustomerOrderScreenState();
}

class _CustomerOrderScreenState extends ConsumerState<CustomerOrderScreen> {
  final _qty = <String, int>{};
  final _price = <String, TextEditingController>{};
  String _search = '';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _price.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  TextEditingController _priceCtl(Product p) =>
      _price.putIfAbsent(p.id, () => TextEditingController(text: p.mrp.toStringAsFixed(0)));

  Future<void> _submit(List<Product> products) async {
    final lines = <QuotationLine>[];
    for (final p in products) {
      final n = _qty[p.id] ?? 0;
      if (n > 0) {
        lines.add(QuotationLine(
          productId: p.id,
          description: p.name,
          quantity: n,
          unitPrice: double.tryParse(_priceCtl(p).text.trim()) ?? p.mrp,
        ));
      }
    }
    if (lines.isEmpty) {
      _toast('Add at least one product');
      return;
    }
    setState(() => _busy = true);
    try {
      final quotes = ref.read(quotationsRepositoryProvider);
      final quote = await quotes.create(
        customerName: widget.customer.name,
        customerId: widget.customer.id,
        deliveryWithinDays: 7,
        lines: lines,
      );
      if (quote.status == QuotationStatus.approved) {
        final orderId = await quotes.convert(quote.id);
        if (!mounted) return;
        _toast('Order created');
        Navigator.of(context).pop();
        context.push('/orders/$orderId');
      } else {
        if (!mounted) return;
        _toast('Quotation ${quote.quoteNumber} created — awaiting approval');
        Navigator.of(context).pop();
      }
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);
    return Scaffold(
      appBar: HeroAppBar(title: Text('New order · ${widget.customer.name}')),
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
              label: 'Create order',
              icon: LucideIcons.check,
              loading: _busy,
              onPressed: () => _submit(products.value ?? const []),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(Product p) {
    final n = _qty[p.id] ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('${p.code} · ${p.currentStock} in stock', style: AppText.small(context)),
                ]),
              ),
              IconButton(onPressed: n > 0 ? () => setState(() => _qty[p.id] = n - 1) : null, icon: const Icon(LucideIcons.minus, size: 18)),
              Text('$n', style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(onPressed: () => setState(() => _qty[p.id] = n + 1), icon: const Icon(LucideIcons.plus, size: 18)),
            ]),
            if (n > 0) ...[
              const SizedBox(height: 6),
              SizedBox(
                width: 160,
                child: TextField(
                  controller: _priceCtl(p),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  decoration: const InputDecoration(labelText: 'Unit price (₹)', isDense: true),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
