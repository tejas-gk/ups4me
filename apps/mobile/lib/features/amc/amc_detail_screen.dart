import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/amc.dart';
import 'amc_screen.dart' show amcCanManage;

/// AMC contract detail — coverage, service history, and renew/cancel/log-visit
/// actions (SOW §9).
class AmcDetailScreen extends ConsumerWidget {
  const AmcDetailScreen({super.key, required this.amcId});

  final String amcId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(amcContractProvider(amcId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('AMC contract'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(amcContractProvider(amcId)),
        ),
        data: (c) => _Body(contract: c),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.contract});
  final AmcContract contract;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  bool _busy = false;

  AmcContract get c => widget.contract;

  Future<void> _run(Future<AmcContract> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(amcContractProvider(c.id));
      ref.read(amcContractsProvider.notifier).refresh();
      ref.invalidate(amcSummaryProvider);
      if (!mounted) return;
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

  Future<void> _logVisit() async {
    final summary = await _promptText(
      title: 'Log maintenance visit',
      hint: 'What was done on this visit?',
    );
    if (summary == null) return;
    await _run(
      () => ref.read(amcRepositoryProvider).logVisit(c.id, {
        if (summary.trim().isNotEmpty) 'summary': summary.trim(),
      }),
      'Visit logged',
    );
  }

  Future<void> _renew() async {
    final amount = await _promptText(
      title: 'Renew AMC',
      hint: 'New contract amount (₹)',
      keyboard: const TextInputType.numberWithOptions(decimal: true),
    );
    if (amount == null) return;
    await _run(
      () => ref.read(amcRepositoryProvider).renew(c.id, {
        'amount': amount.trim().isEmpty ? '0' : amount.trim(),
      }),
      'AMC renewed',
    );
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this AMC?'),
        content: const Text('The contract will be marked cancelled. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel AMC')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => ref.read(amcRepositoryProvider).cancel(c.id), 'AMC cancelled');
  }

  Future<String?> _promptText({
    required String title,
    required String hint,
    TextInputType? keyboard,
  }) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: keyboard,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Save')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(sessionProvider).value?.role;
    final manage = canManage != null && amcCanManage(canManage);
    final active = c.status == AmcStatus.active;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        DetailHero(
          title: c.customerName ?? c.contractNumber,
          subtitle: '${c.contractNumber} · ${c.planLabel}',
          status: c.status.label,
          tone: c.status.tone,
          extra: c.isExpiringSoon
              ? HeroPill(
                  label: 'Renewal due within 30 days',
                  dot: heroDotFor(StatusTone.warning),
                )
              : null,
        ),
        const SizedBox(height: 6),
        AppCard(
          title: 'Coverage',
          child: Column(
            children: [
              DetailRow(icon: LucideIcons.calendarRange, label: 'Term',
                  value: '${c.months} months  ·  ${formatDate(c.startDate)} → ${formatDate(c.endDate)}'),
              DetailRow(icon: LucideIcons.indianRupee, label: 'Contract value', value: formatMoney(c.amount)),
              DetailRow(
                  icon: LucideIcons.wrench,
                  label: 'Preventive visits',
                  value: '${c.visitsUsed} used · ${c.visitsRemaining} remaining of ${c.visitsIncluded}'),
              if (c.productName != null)
                DetailRow(icon: LucideIcons.package, label: 'Product', value: c.productName!),
              if (c.ups4meSerial != null)
                DetailRow(icon: LucideIcons.hash, label: 'Serial', value: c.ups4meSerial!),
              DetailRow(
                  icon: LucideIcons.badgeCheck,
                  label: 'Registered',
                  value: formatDate(c.registeredAt),
                  last: c.previousContractId == null),
              if (c.previousContractId != null)
                const DetailRow(
                    icon: LucideIcons.repeat,
                    label: 'Renewal',
                    value: 'Renewed from an earlier contract',
                    last: true),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          title: 'Service history',
          description: '${c.visits.length} visit${c.visits.length == 1 ? '' : 's'} logged',
          child: c.visits.isEmpty
              ? Row(
                  children: [
                    Icon(LucideIcons.calendarOff, size: 18, color: mutedColor(context)),
                    const SizedBox(width: 10),
                    Expanded(child: Text('No visits logged yet.', style: AppText.muted(context))),
                  ],
                )
              : Column(
                  children: [
                    for (final v in c.visits) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(LucideIcons.circleCheck, size: 16, color: mutedColor(context)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(formatDate(v.visitedOn), style: AppText.body(context)),
                                if (v.summary != null && v.summary!.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(v.summary!, style: AppText.small(context)),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (v != c.visits.last) const Divider(height: 20),
                    ],
                  ],
                ),
        ),
        if (manage) ...[
          const SizedBox(height: 18),
          if (active)
            AppButton.outline(
              label: 'Log maintenance visit',
              icon: LucideIcons.wrench,
              expand: true,
              onPressed: _busy ? null : _logVisit,
            ),
          if (active) const SizedBox(height: 10),
          if (c.status == AmcStatus.active || c.status == AmcStatus.expired)
            AppButton.primary(
              label: 'Renew contract',
              icon: LucideIcons.repeat,
              expand: true,
              loading: _busy,
              onPressed: _busy ? null : _renew,
            ),
          // A paid AMC is cancelled only by HO / Finance on the web, where the
          // refund decision is recorded (UAT E2).
          if (active && !c.paymentCompleted) ...[
            const SizedBox(height: 10),
            AppButton.destructive(
              label: 'Cancel contract',
              icon: LucideIcons.ban,
              expand: true,
              onPressed: _busy ? null : _cancel,
            ),
          ],
          if (active && c.paymentCompleted) ...[
            const SizedBox(height: 12),
            Text(
              'This AMC is paid. To cancel it, ask HO or Finance — they record the refund.',
              style: AppText.small(context),
            ),
          ],
        ],
      ],
    );
  }
}
