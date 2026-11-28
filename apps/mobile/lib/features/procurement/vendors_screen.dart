import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import 'vendor_form_screen.dart';

/// Vendor master management (warehouse). Reached from the warehouse dashboard.
class VendorsScreen extends ConsumerWidget {
  const VendorsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(vendorsProvider);
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Vendors')),
      floatingActionButton: FloatingActionButton.extended(heroTag: null, 
        onPressed: () async {
          await Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(builder: (_) => const VendorFormScreen()),
          );
          ref.invalidate(vendorsProvider);
        },
        icon: const Icon(LucideIcons.plus, size: 18),
        label: const Text('New vendor'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(vendorsProvider),
        child: async.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorRetry.list(
            message: e.toString(),
            onRetry: () => ref.invalidate(vendorsProvider),
          ),
          data: (list) {
            if (list.isEmpty) {
              return EmptyState.list(icon: LucideIcons.truck, title: 'No vendors yet');
            }
            return ListView.separated(
              padding: kListPadding,
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final v = list[i];
                return AppCard(
                  child: Row(children: [
                    Icon(LucideIcons.truck, size: 20, color: mutedColor(context)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(v.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text([v.code, if ((v.gstin ?? '').isNotEmpty) 'GSTIN ${v.gstin}'].join(' · '), style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
                      ]),
                    ),
                  ]),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
