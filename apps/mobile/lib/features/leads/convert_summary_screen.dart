import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/quotation.dart';

/// Conversion summary (SOW §7→§8): a read-only overview of the approved quote with
/// its cost + GST breakdown, plus a required billing address, before creating the
/// customer + order + invoice via the unified lead-convert path.
///
/// The billing address is prefilled from the lead's captured address (passed in as
/// [billingAddress], or fetched by [leadId] when not given) and shown read-only;
/// the salesperson only taps "Edit" if it changed.
class ConvertSummaryScreen extends ConsumerStatefulWidget {
  const ConvertSummaryScreen({
    super.key,
    required this.leadId,
    required this.quote,
    this.phone,
    this.billingAddress,
  });

  final String leadId;
  final Quotation quote;
  final String? phone;
  final String? billingAddress;

  @override
  ConsumerState<ConvertSummaryScreen> createState() => _ConvertSummaryScreenState();
}

class _ConvertSummaryScreenState extends ConsumerState<ConvertSummaryScreen> {
  final _billing = TextEditingController();
  final _delivery = TextEditingController();
  bool _sameAsBilling = true;
  bool _busy = false;
  // Read-only card until "Edit" is tapped (or the lead has no address on file).
  bool _editingBilling = false;
  bool _loadingAddress = false;
  String? _phone;

  @override
  void initState() {
    super.initState();
    _phone = widget.phone;
    final given = (widget.billingAddress ?? '').trim();
    if (given.isNotEmpty) {
      _billing.text = given;
    } else {
      _loadLeadAddress();
    }
  }

  /// Opened without an address (e.g. from a quotation) — fetch the lead for it.
  Future<void> _loadLeadAddress() async {
    setState(() => _loadingAddress = true);
    String? address;
    try {
      final lead = await ref.read(leadProvider(widget.leadId).future);
      address = lead.fullAddress;
      _phone ??= lead.phone;
    } catch (_) {
      // Best-effort — fall back to typing the address.
    }
    if (!mounted) return;
    setState(() {
      _loadingAddress = false;
      if ((address ?? '').isNotEmpty && _billing.text.trim().isEmpty) {
        _billing.text = address!;
      } else {
        _editingBilling = true;
      }
    });
  }

  @override
  void dispose() {
    _billing.dispose();
    _delivery.dispose();
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _confirm() async {
    if (_billing.text.trim().isEmpty) {
      _toast('Enter the billing address to continue');
      return;
    }
    final delivery = _sameAsBilling ? _billing.text.trim() : _delivery.text.trim();
    setState(() => _busy = true);
    try {
      final result = await ref.read(leadsRepositoryProvider).convert(
            widget.leadId,
            quotationId: widget.quote.id,
            billingAddress: _billing.text.trim(),
            deliveryAddress: delivery.isEmpty ? null : delivery,
          );
      ref.invalidate(leadProvider(widget.leadId));
      ref.invalidate(leadQuotationsProvider(widget.leadId));
      await ref.read(leadsProvider.notifier).refresh();
      if (!mounted) return;
      _toast('Order ${result.order.orderNumber} created — define serials next');
      context.push('/orders/${result.order.id}');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _kv(String label, double value, {bool bold = false}) {
    final style = TextStyle(
      fontSize: bold ? 16 : 14,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      color: bold ? null : mutedColor(context),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label, style: style), Text(formatMoney(value), style: style)],
      ),
    );
  }

  Widget _billingField(Color muted) {
    if (_loadingAddress) {
      return const LabeledField(label: 'Billing address', child: LinearProgressIndicator());
    }
    if (_editingBilling) {
      return LabeledField(
        label: 'Billing address',
        child: TextFormField(
          controller: _billing,
          maxLines: 3,
          maxLength: 500,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
              hintText: 'Complete billing address for the invoice', counterText: ''),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: SectionLabel('Billing address')),
            TextButton.icon(
              onPressed: () => setState(() => _editingBilling = true),
              icon: const Icon(LucideIcons.pencil, size: 16),
              label: const Text('Edit'),
            ),
          ],
        ),
        AppCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.mapPin, size: 18, color: muted),
              const SizedBox(width: 10),
              Expanded(child: Text(_billing.text)),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quote;
    final muted = mutedColor(context);
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Convert to customer')),
      body: ListView(
        padding: kListPadding,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(q.customerName,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                if ((_phone ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(_phone!, style: TextStyle(color: muted)),
                  ),
                const SizedBox(height: 2),
                Text('${q.quoteNumber} · Rev ${q.revisionNumber}',
                    style: TextStyle(color: muted, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SectionLabel('Quotation overview'),
          const SizedBox(height: 8),
          AppCard(
            child: Column(
              children: [
                for (final l in q.lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Expanded(child: Text('${l.quantity}× ${l.description}')),
                        Text(formatMoney(l.lineTotal),
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                const Divider(height: 20),
                _kv('Subtotal', q.subtotal),
                if (q.discountTotal > 0) _kv('Discount', -q.discountTotal),
                _kv('GST', q.gstTotal),
                const SizedBox(height: 4),
                _kv('Total', q.total, bold: true),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _billingField(muted),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _sameAsBilling,
            onChanged: (v) => setState(() => _sameAsBilling = v ?? true),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: const Text('Delivery address same as billing'),
          ),
          if (!_sameAsBilling)
            LabeledField(
              label: 'Delivery address',
              child: TextFormField(
                controller: _delivery,
                maxLines: 3,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Where the goods ship (shown as Ship-To on the invoice)'),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: 'Confirm & convert',
          icon: LucideIcons.packageCheck,
          loading: _busy,
          onPressed: _confirm,
        ),
      ),
    );
  }
}
