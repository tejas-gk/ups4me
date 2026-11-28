import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../procurement/serial_wizard_screen.dart';

/// Serialise untagged inventory at any time (warehouse for HO stock, franchisee
/// for their own). Each product group opens the serial wizard over its untagged
/// units, tagging them one by one on the server.
class UntaggedInventoryScreen extends ConsumerStatefulWidget {
  const UntaggedInventoryScreen({super.key});

  @override
  ConsumerState<UntaggedInventoryScreen> createState() => _UntaggedInventoryScreenState();
}

class _UntaggedInventoryScreenState extends ConsumerState<UntaggedInventoryScreen> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _tagProduct(String productId, String productName) async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(inventoryRepositoryProvider);
      final page = await repo.items(
          productId: productId, status: 'in_stock', tagged: false, pageSize: 200); // API max 200
      final products = await ref.read(productsProvider.future);
      final types = await ref.read(productTypesProvider.future);
      if (!mounted) return;
      if (page.items.isEmpty) {
        _toast('Nothing left to tag');
        ref.invalidate(untaggedSummaryProvider);
        return;
      }
      final p = products.where((x) => x.id == productId).firstOrNull;
      final typeName = p?.productTypeId == null
          ? null
          : types.where((t) => t.id == p!.productTypeId).firstOrNull?.name;
      final slots = [
        for (final it in page.items)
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
            onTag: (id, ups, vendor) =>
                repo.tagItem(id, ups, vendorSerial: vendor).then((_) {}),
          ),
        ),
      );
      ref.invalidate(untaggedSummaryProvider);
      ref.invalidate(stockProvider);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(untaggedSummaryProvider);
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Untagged stock')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(untaggedSummaryProvider),
        child: async.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorRetry.list(
              message: e.toString(), onRetry: () => ref.invalidate(untaggedSummaryProvider)),
          data: (groups) {
            if (groups.isEmpty) {
              return EmptyState.list(
                icon: LucideIcons.badgeCheck,
                title: 'Everything is serialised',
                subtitle: 'Units received without serials show up here to tag.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: groups.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final g = groups[i];
                return AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: _busy || g.productId == null
                      ? null
                      : () => _tagProduct(g.productId!, g.productName),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppStatus.background(StatusTone.warning, Theme.of(context).brightness == Brightness.dark),
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                        child: Text('${g.count}',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppStatus.foreground(StatusTone.warning, Theme.of(context).brightness == Brightness.dark))),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(g.productName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                          Text('${g.count} unit(s) need a serial', style: AppText.small(context)),
                        ]),
                      ),
                      Icon(LucideIcons.scanLine, size: 20, color: mutedColor(context)),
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

