import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/inventory_item.dart';
import '../procurement/serial_wizard_screen.dart';

/// A compact per-product serial summary for a dispatch — one block per product,
/// its units listed as dense serial chips (untagged units flagged). Untagged
/// units can be serialised inline (works for whoever currently owns them:
/// warehouse before shipping, franchisee after receiving).
class DispatchProductsSummary extends ConsumerStatefulWidget {
  const DispatchProductsSummary({super.key, required this.dispatchId, this.canTag = true});

  final String dispatchId;
  final bool canTag;

  @override
  ConsumerState<DispatchProductsSummary> createState() => _DispatchProductsSummaryState();
}

class _DispatchProductsSummaryState extends ConsumerState<DispatchProductsSummary> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _tag(String productName, List<InventoryItem> untagged) async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(inventoryRepositoryProvider);
      final products = await ref.read(productsProvider.future);
      final types = await ref.read(productTypesProvider.future);
      if (!mounted) return;
      final p = products.where((x) => x.id == untagged.first.productId).firstOrNull;
      final typeName = p?.productTypeId == null
          ? null
          : types.where((t) => t.id == p!.productTypeId).firstOrNull?.name;
      final slots = [
        for (final it in untagged)
          SerialSlot(
            productName: p?.name ?? it.productName,
            code: p?.code,
            model: p?.model,
            typeName: typeName,
            description: p?.description,
            specs: p?.values ?? const {},
            itemId: it.id,
          ),
      ];
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => SerialWizardScreen(
            title: 'Tag $productName',
            slots: slots,
            requireUps: true,
            onTag: (id, ups, vendor) => repo.tagItem(id, ups, vendorSerial: vendor).then((_) {}),
          ),
        ),
      );
      ref.invalidate(dispatchItemsProvider(widget.dispatchId));
      ref.invalidate(untaggedSummaryProvider);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(dispatchItemsProvider(widget.dispatchId));
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      ),
      error: (e, _) => Text('Could not load products', style: AppText.small(context)),
      data: (items) {
        if (items.isEmpty) {
          return Text('No units allocated yet.', style: AppText.small(context));
        }
        // Group by product, preserving name.
        final byProduct = <String, List<InventoryItem>>{};
        for (final it in items) {
          byProduct.putIfAbsent(it.productName, () => []).add(it);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in byProduct.entries) ...[
              _productBlock(entry.key, entry.value),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }

  Widget _productBlock(String name, List<InventoryItem> units) {
    final untagged = units.where((u) => (u.ups4meSerial ?? '').isEmpty).toList();
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(name,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            Text(
              untagged.isEmpty
                  ? '${units.length} unit(s)'
                  : '${units.length} · ${untagged.length} untagged',
              style: AppText.small(context),
            ),
            if (widget.canTag && untagged.isNotEmpty) ...[
              const SizedBox(width: 6),
              AppButton.ghost(
                label: 'Tag',
                icon: LucideIcons.scanLine,
                size: AppButtonSize.sm,
                onPressed: _busy ? null : () => _tag(name, untagged),
              ),
            ],
          ]),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final u in units) _chip(u)],
          ),
        ],
      ),
    );
  }

  Widget _chip(InventoryItem u) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tagged = (u.ups4meSerial ?? '').isNotEmpty;
    final tone = tagged ? StatusTone.neutral : StatusTone.warning;
    final fg = AppStatus.foreground(tone, dark);
    final vendor = (u.vendorSerial ?? '').trim();
    final style = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      fontStyle: tagged ? FontStyle.normal : FontStyle.italic,
      color: fg,
    );
    // Label each serial so it is unambiguous which is the UPS4ME serial and
    // which is the vendor's (both are shown together for tagged units).
    final Widget content;
    if (!tagged) {
      content = Text('untagged', style: style);
    } else if (vendor.isNotEmpty) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('UPS4ME: ${u.ups4meSerial}', style: style),
          Text('Vendor: $vendor', style: style),
        ],
      );
    } else {
      content = Text('UPS4ME: ${u.ups4meSerial}', style: style);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppStatus.background(tone, dark),
        borderRadius: BorderRadius.circular(6),
      ),
      child: content,
    );
  }
}
