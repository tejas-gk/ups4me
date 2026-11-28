import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../data/models/product_type.dart';

/// A full-screen, searchable picker of admin-configured product types.
/// Returns the chosen [ProductType] via `Navigator.pop`.
class ProductTypePickerScreen extends ConsumerStatefulWidget {
  const ProductTypePickerScreen({super.key});

  @override
  ConsumerState<ProductTypePickerScreen> createState() => _ProductTypePickerScreenState();
}

class _ProductTypePickerScreenState extends ConsumerState<ProductTypePickerScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productTypesProvider);
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Add requirement')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search product types',
                prefixIcon: Icon(LucideIcons.search, size: 18),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorRetry(
                message: 'Could not load product types',
                onRetry: () => ref.invalidate(productTypesProvider),
              ),
              data: (types) {
                final filtered = _query.isEmpty
                    ? types
                    : types.where((t) => t.name.toLowerCase().contains(_query)).toList();
                if (filtered.isEmpty) {
                  return Center(
                    child: Text('No product types found',
                        style: TextStyle(color: mutedColor(context))),
                  );
                }
                return ListView.separated(
                  padding: kListPadding,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final t = filtered[i];
                    final fieldNames = t.fields.map((f) => f.name).join(' · ');
                    return AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      onTap: () => Navigator.of(context).pop(t),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.package, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(t.name,
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                if (fieldNames.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(fieldNames,
                                        style: TextStyle(
                                            fontSize: 12, color: mutedColor(context))),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(LucideIcons.chevronRight, size: 18),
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
