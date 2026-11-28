import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/role.dart';
import '../../data/models/warranty.dart';
import 'certificate_open.dart';

/// Roles holding `warranty:manage` (mirrors the backend grants).
bool _canManage(Role role) =>
    role == Role.admin ||
    role == Role.hoExecutive ||
    role.isFranchisee ||
    role.isWarehouse ||
    role == Role.customerSupport;

/// Registered-warranty detail with certificate download, on/off-site
/// classification, and extended-cover management (SOW §8).
class WarrantyDetailScreen extends ConsumerStatefulWidget {
  const WarrantyDetailScreen({super.key, required this.warranty});
  final Warranty warranty;

  @override
  ConsumerState<WarrantyDetailScreen> createState() => _WarrantyDetailScreenState();
}

class _WarrantyDetailScreenState extends ConsumerState<WarrantyDetailScreen> {
  late Warranty w = widget.warranty;
  bool _busy = false;

  String get _number =>
      (w.ups4meSerial != null && w.ups4meSerial!.isNotEmpty)
          ? w.ups4meSerial!
          : w.id.substring(0, 8).toUpperCase();

  Future<void> _run(Future<Warranty> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() {
        w = updated;
        _busy = false;
      });
      ref.read(warrantiesProvider.notifier).refresh();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done)));
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _extend() async {
    final months = await showDialog<int>(
      context: context,
      builder: (ctx) {
        int sel = 24;
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: const Text('Extend warranty'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Add paid extended cover on top of the base warranty.',
                    style: AppText.small(ctx)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in const [12, 24, 36])
                      ChoiceChip(
                        label: Text('+$m mo'),
                        selected: sel == m,
                        onSelected: (_) => setLocal(() => sel = m),
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(ctx, sel), child: const Text('Extend')),
            ],
          ),
        );
      },
    );
    if (months == null) return;
    await _run(() => ref.read(warrantiesRepositoryProvider).extend(w.id, months),
        'Warranty extended by $months months');
  }

  Future<void> _setCoverage(String type) =>
      _run(() => ref.read(warrantiesRepositoryProvider).setCoverage(w.id, type),
          'Marked ${type == 'onsite' ? 'on-site' : 'off-site'}');

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(sessionProvider).value?.role;
    final manage = role != null && _canManage(role);
    final tone = w.isActive ? StatusTone.success : StatusTone.neutral;
    final coverageMonths = w.effectiveTotalMonths;
    final coverageLabel = w.extendedMonths > 0
        ? '$coverageMonths months (${w.months} + ${w.extendedMonths} extended)'
        : '$coverageMonths months';

    final rows = <(IconData, String, String)>[
      if ((w.customerName ?? '').isNotEmpty) (LucideIcons.user, 'Customer', w.customerName!),
      if ((w.productName ?? '').isNotEmpty) (LucideIcons.package, 'Product', w.productName!),
      if ((w.ups4meSerial ?? '').isNotEmpty) (LucideIcons.hash, 'UPS4ME serial', w.ups4meSerial!),
      (LucideIcons.shield, 'Coverage', coverageLabel),
      (LucideIcons.mapPin, 'Warranty type', w.isOnsite ? 'On-site' : 'Off-site (carry-in)'),
      if (w.startDate != null && w.endDate != null)
        (LucideIcons.calendarClock, 'Valid', '${formatDate(w.startDate)} → ${formatDate(w.endDate)}'),
      if (w.registeredAt != null)
        (LucideIcons.calendarCheck, 'Registered', formatDate(w.registeredAt)),
    ];

    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Warranty'),
        lip: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          DetailHero(
            title: (w.productName ?? '').isNotEmpty ? w.productName! : 'Warranty',
            subtitle: w.customerName,
            status: w.status,
            tone: tone,
          ),
          const SizedBox(height: 6),
          AppCard(
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++)
                  DetailRow(
                    icon: rows[i].$1,
                    label: rows[i].$2,
                    value: rows[i].$3,
                    last: i == rows.length - 1,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          AppButton.primary(
            label: 'Download certificate',
            icon: LucideIcons.fileText,
            expand: true,
            onPressed: () =>
                openWarrantyCertificate(context, ref, warrantyId: w.id, number: _number),
          ),
          if (manage) ...[
            const SizedBox(height: 10),
            AppButton.outline(
              label: 'Extend warranty',
              icon: LucideIcons.calendarPlus,
              expand: true,
              onPressed: _busy ? null : _extend,
            ),
            const SizedBox(height: 14),
            SectionLabel('Warranty type',
                padding: const EdgeInsets.only(left: 2, bottom: 8)),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('On-site'), icon: Icon(LucideIcons.house)),
                ButtonSegment(value: false, label: Text('Off-site'), icon: Icon(LucideIcons.truck)),
              ],
              selected: {w.isOnsite},
              onSelectionChanged:
                  _busy ? null : (s) => _setCoverage(s.first ? 'onsite' : 'offsite'),
            ),
          ],
        ],
      ),
    );
  }
}
