import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/warranty_extension.dart';

/// Finance/HO inbox for technician extended-warranty requests (SOW §8):
/// approve — optionally raising a warranty invoice — or reject.
class WarrantyApprovalsScreen extends ConsumerWidget {
  const WarrantyApprovalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(warrantyExtensionQueueProvider);
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Warranty approvals')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(warrantyExtensionQueueProvider),
        child: queue.when(
          loading: () => const LoadingView(),
          error: (_, _) => ErrorRetry.list(
            message: 'Could not load the approval queue',
            onRetry: () => ref.invalidate(warrantyExtensionQueueProvider),
          ),
          data: (list) {
            if (list.isEmpty) {
              return EmptyState.list(
                icon: LucideIcons.shieldCheck,
                title: 'Nothing to approve',
                subtitle: 'Extended-warranty requests will appear here.',
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [for (final r in list) _RequestCard(request: r)],
            );
          },
        ),
      ),
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.request});
  final WarrantyExtensionRequest request;
  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _decide({required bool approve, double? amount, String? note}) async {
    setState(() => _busy = true);
    try {
      await ref.read(warrantiesRepositoryProvider).decideExtension(
            widget.request.id,
            approve: approve,
            amount: amount,
            note: note,
          );
      ref.invalidate(warrantyExtensionQueueProvider);
      _toast(approve
          ? (amount != null ? 'Approved — warranty invoice generated' : 'Approved')
          : 'Request rejected');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approveFlow() async {
    final amountCtrl = TextEditingController();
    var invoice = true;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Approve extension',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: invoice,
                onChanged: (v) => setSheet(() => invoice = v),
                title: const Text('Raise a warranty invoice'),
                subtitle: Text(invoice
                    ? 'Enter the amount to charge the customer.'
                    : 'Grant the extension free of charge.'),
              ),
              if (invoice) ...[
                const SizedBox(height: 4),
                LabeledField(
                  label: 'Invoice amount (₹)',
                  child: TextField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    decoration: const InputDecoration(hintText: '0'),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Confirm approval',
                icon: LucideIcons.check,
                onPressed: () {
                  if (invoice && (double.tryParse(amountCtrl.text.trim()) ?? 0) <= 0) {
                    _toast('Enter the invoice amount');
                    return;
                  }
                  Navigator.of(ctx).pop(true);
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    final amount = invoice ? double.tryParse(amountCtrl.text.trim()) : null;
    await _decide(approve: true, amount: amount);
  }

  Future<void> _rejectFlow() async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject request'),
        content: TextField(
          controller: noteCtrl,
          decoration: const InputDecoration(labelText: 'Reason (optional)'),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _decide(approve: false, note: noteCtrl.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.shieldPlus, size: 18, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(r.customerName ?? 'Customer',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
                Text('${r.totalMonths} mo',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 8),
            if (r.productNames.isNotEmpty)
              Text(r.productNames.join(', '),
                  style: TextStyle(fontSize: 13, color: mutedColor(context))),
            if ((r.note ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('“${r.note}”',
                  style: TextStyle(
                      fontSize: 13, fontStyle: FontStyle.italic, color: mutedColor(context))),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: AppButton.outline(
                    label: 'Reject',
                    icon: LucideIcons.x,
                    onPressed: _busy ? null : _rejectFlow,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton.primary(
                    label: 'Approve',
                    icon: LucideIcons.check,
                    loading: _busy,
                    onPressed: _busy ? null : _approveFlow,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
