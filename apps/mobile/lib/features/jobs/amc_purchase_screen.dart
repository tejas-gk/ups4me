import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/amc.dart';
import '../../data/models/amc_plan.dart';
import '../invoices/pdf_open.dart';
import '../orders/order_detail_screen.dart' show showLinkDialog;

/// Technician sells an AMC from an admin-configured plan (no approval, SOW §8):
/// pick a plan → confirm the amount → purchase → mark the customer's payment
/// complete → the AMC invoice (PDF + shareable link) is generated.
class AmcPurchaseScreen extends ConsumerStatefulWidget {
  const AmcPurchaseScreen({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<AmcPurchaseScreen> createState() => _AmcPurchaseScreenState();
}

class _AmcPurchaseScreenState extends ConsumerState<AmcPurchaseScreen> {
  AmcPlanConfig? _plan;
  final _amount = TextEditingController();
  AmcContract? _contract;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  void _selectPlan(AmcPlanConfig p) {
    setState(() {
      _plan = p;
      _amount.text = p.cost == 0 ? '' : p.cost.toStringAsFixed(0);
    });
  }

  Future<void> _purchase() async {
    final plan = _plan;
    if (plan == null) return;
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      _toast('Enter the contract amount');
      return;
    }
    setState(() => _busy = true);
    try {
      final c = await ref.read(amcRepositoryProvider).purchase(
            customerId: widget.customerId,
            amcPlanId: plan.id,
            amount: amount,
          );
      setState(() => _contract = c);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markPaid() async {
    final c = _contract;
    if (c == null) return;
    setState(() => _busy = true);
    try {
      final updated = await ref.read(amcRepositoryProvider).markPaid(c.id);
      ref.invalidate(amcContractsProvider);
      setState(() => _contract = updated);
      _toast('Payment recorded — invoice generated');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareInvoice(String invoiceId) async {
    try {
      final url = await ref.read(invoicesRepositoryProvider).link(invoiceId);
      if (mounted) showLinkDialog(context, url);
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Sell an AMC')),
      body: SafeArea(
        child: _contract != null
            ? _purchasedView(_contract!)
            : _pickView(),
      ),
    );
  }

  // --- Step 1/2: choose plan + confirm amount ---
  Widget _pickView() {
    final plans = ref.watch(amcPlansProvider);
    return plans.when(
      loading: () => const LoadingView(),
      error: (_, _) => ErrorRetry(
        message: 'Could not load AMC plans',
        onRetry: () => ref.invalidate(amcPlansProvider),
      ),
      data: (list) {
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('No AMC plans are configured yet.',
                  style: TextStyle(color: mutedColor(context))),
            ),
          );
        }
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                children: [
                  Text('Select a plan',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  for (final p in list) _planCard(p),
                  if (_plan != null) ...[
                    const SizedBox(height: 8),
                    LabeledField(
                      label: 'Contract amount (₹)',
                      child: TextField(
                        controller: _amount,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        decoration: const InputDecoration(hintText: '0'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: PrimaryButton(
                label: 'Purchase AMC',
                icon: LucideIcons.calendarCheck,
                loading: _busy,
                onPressed: _plan == null ? null : _purchase,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _planCard(AmcPlanConfig p) {
    final selected = _plan?.id == p.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => _selectPlan(p),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              selected ? LucideIcons.circleCheck : LucideIcons.circle,
              size: 20,
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : mutedColor(context),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    '${p.months} months · ${p.visitsIncluded} visits',
                    style: TextStyle(fontSize: 12.5, color: mutedColor(context)),
                  ),
                ],
              ),
            ),
            Text('₹${p.cost.toStringAsFixed(0)}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  // --- Step 3/4: mark paid + invoice ---
  Widget _purchasedView(AmcContract c) {
    final paid = c.paymentCompleted;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.fileCheck,
                      size: 20, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('AMC ${c.contractNumber}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                  StatusPill(
                    label: paid ? 'Paid' : 'Payment pending',
                    tone: paid ? StatusTone.success : StatusTone.warning,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _kv('Plan', c.planLabel),
              _kv('Coverage', '${c.months} months · ${c.visitsIncluded} visits'),
              _kv('Amount', '₹${c.amount.toStringAsFixed(0)}', last: true),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (!paid)
          PrimaryButton(
            label: 'Mark payment completed',
            icon: LucideIcons.indianRupee,
            loading: _busy,
            onPressed: _markPaid,
          )
        else if (c.invoiceId != null) ...[
          SizedBox(
            width: double.infinity,
            child: AppButton.primary(
              label: 'Download invoice',
              icon: LucideIcons.fileText,
              onPressed: () => openInvoicePdf(context, ref,
                  invoiceId: c.invoiceId!, number: 'amc-${c.contractNumber}'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: AppButton.outline(
              label: 'Share invoice link',
              icon: LucideIcons.link,
              onPressed: () => _shareInvoice(c.invoiceId!),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: AppButton.ghost(
              label: 'Done',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _kv(String k, String v, {bool last = false}) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(k,
                style: TextStyle(fontSize: 13, color: mutedColor(context))),
          ),
          Expanded(
            child: Text(v,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
