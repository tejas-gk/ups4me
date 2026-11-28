import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';

/// Technician reviews the auto-computed service invoice and either accepts it
/// (invoice + summary generated, ticket completed) or proposes a cost override
/// that the service manager must approve (SOW §22).
class ServiceFinalizeScreen extends ConsumerStatefulWidget {
  const ServiceFinalizeScreen({super.key, required this.serviceId});

  final String serviceId;

  @override
  ConsumerState<ServiceFinalizeScreen> createState() => _ServiceFinalizeScreenState();
}

class _ServiceFinalizeScreenState extends ConsumerState<ServiceFinalizeScreen> {
  final _override = TextEditingController();
  final _note = TextEditingController();
  bool _overriding = false;
  bool _busy = false;

  @override
  void dispose() {
    _override.dispose();
    _note.dispose();
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await ref.read(serviceRepositoryProvider).finalize(widget.serviceId);
      ref.invalidate(serviceProvider(widget.serviceId));
      ref.invalidate(serviceInvoicePreviewProvider(widget.serviceId));
      await ref.read(servicesProvider.notifier).refresh();
      if (!mounted) return;
      _toast('Invoice generated — service completed');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitOverride() async {
    final amount = double.tryParse(_override.text.trim());
    if (amount == null) {
      _toast('Enter a valid amount');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(serviceRepositoryProvider).requestOverride(
            widget.serviceId,
            amount,
            note: _note.text.trim(),
          );
      ref.invalidate(serviceProvider(widget.serviceId));
      ref.invalidate(serviceInvoicePreviewProvider(widget.serviceId));
      await ref.read(servicesProvider.notifier).refresh();
      if (!mounted) return;
      _toast('Override sent for approval');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(serviceInvoicePreviewProvider(widget.serviceId));
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Finalize & invoice')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(serviceInvoicePreviewProvider(widget.serviceId)),
        ),
        data: (p) {
          final pending = p.overrideStatus == 'pending';
          final done = p.invoiceId != null;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text('Coverage', style: TextStyle(color: mutedColor(context))),
                      const Spacer(),
                      StatusPill(
                        label: switch (p.coverageType) {
                          'warranty' => 'Warranty',
                          'amc' => 'AMC',
                          _ => 'Chargeable',
                        },
                        tone: p.coverageType == 'none' ? StatusTone.info : StatusTone.success,
                      ),
                    ]),
                    const Divider(height: 22),
                    for (final l in p.lines) ...[
                      Row(children: [
                        Expanded(child: Text(l.description)),
                        Text(formatMoney(l.amount)),
                      ]),
                      const SizedBox(height: 8),
                    ],
                    const Divider(height: 12),
                    Row(children: [
                      const Expanded(child: Text('Subtotal', style: TextStyle(fontWeight: FontWeight.w700))),
                      Text(formatMoney(p.subtotal),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    ]),
                    if (p.overrideAmount != null) ...[
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: Text('Override (${p.overrideStatus})',
                              style: TextStyle(color: mutedColor(context))),
                        ),
                        Text(formatMoney(p.overrideAmount)),
                      ]),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (done)
                _banner(context, LucideIcons.checkCheck, 'Invoice already generated for this service.',
                    StatusTone.success)
              else if (pending)
                _banner(context, LucideIcons.clock,
                    'A cost override is awaiting the service manager’s approval.', StatusTone.warning)
              else if (_overriding) ...[
                LabeledField(
                  label: 'Override total (₹)',
                  child: TextField(
                    controller: _override,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    decoration: InputDecoration(hintText: p.subtotal.toStringAsFixed(0)),
                  ),
                ),
                const SizedBox(height: 12),
                LabeledField(
                  label: 'Reason',
                  child: TextField(
                    controller: _note,
                    maxLines: 2,
                    decoration: const InputDecoration(hintText: 'Why the total differs'),
                  ),
                ),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'Send override for approval',
                  icon: LucideIcons.send,
                  loading: _busy,
                  onPressed: _submitOverride,
                ),
                const SizedBox(height: 10),
                AppButton.outline(
                  label: 'Cancel override',
                  onPressed: _busy ? null : () => setState(() => _overriding = false),
                  expand: true,
                ),
              ] else ...[
                PrimaryButton(
                  label: 'Accept & generate invoice',
                  icon: LucideIcons.receipt,
                  loading: _busy,
                  onPressed: _accept,
                ),
                const SizedBox(height: 10),
                AppButton.outline(
                  label: 'Override the total',
                  icon: LucideIcons.pencil,
                  onPressed: _busy ? null : () => setState(() => _overriding = true),
                  expand: true,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _banner(BuildContext context, IconData icon, String text, StatusTone tone) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppStatus.foreground(tone, dark);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadii.tile),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ]),
    );
  }
}
