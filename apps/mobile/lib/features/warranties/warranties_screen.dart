import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/warranty.dart';
import 'warranty_detail_screen.dart';

/// The Warranty tab: warranties auto-registered from this technician's
/// completed installations.
class WarrantiesScreen extends ConsumerWidget {
  const WarrantiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(warrantiesProvider);
    return RefreshIndicator(
      onRefresh: () => ref.read(warrantiesProvider.notifier).refresh(),
      child: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry.list(
          message: e.toString(),
          onRetry: () => ref.read(warrantiesProvider.notifier).refresh(),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyState.list(
              icon: LucideIcons.shieldCheck,
              title: 'No warranties yet',
              subtitle: 'Completing a job registers its warranty here.',
            );
          }
          return ListView.separated(
            padding: kListPadding,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _WarrantyCard(warranty: items[i]),
          );
        },
      ),
    );
  }
}

class _WarrantyCard extends StatelessWidget {
  const _WarrantyCard({required this.warranty});
  final Warranty warranty;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final success = AppStatus.foreground(StatusTone.success, dark);
    final tone = warranty.isActive ? StatusTone.success : StatusTone.neutral;
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => WarrantyDetailScreen(warranty: warranty)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: success.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadii.tile),
                ),
                child: Icon(LucideIcons.shieldCheck, size: 19, color: success),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      warranty.customerName ?? 'Customer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    if ((warranty.productName ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        warranty.productName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: mutedColor(context)),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(label: warranty.status, tone: tone),
            ],
          ),
          const SizedBox(height: 14),
          if ((warranty.ups4meSerial ?? '').isNotEmpty)
            _row(context, LucideIcons.hash, 'Serial', warranty.ups4meSerial!),
          _row(context, LucideIcons.shield, 'Coverage', '${warranty.effectiveTotalMonths} months'),
          if (warranty.startDate != null && warranty.endDate != null)
            _row(
              context,
              LucideIcons.calendarClock,
              'Valid',
              '${formatDate(warranty.startDate)} → ${formatDate(warranty.endDate)}',
              last: true,
            ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, IconData icon, String label, String value,
      {bool last = false}) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 8),
      child: Row(
        children: [
          Icon(icon, size: 15, color: mutedColor(context)),
          const SizedBox(width: 8),
          SizedBox(
            width: 74,
            child: Text(label, style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
