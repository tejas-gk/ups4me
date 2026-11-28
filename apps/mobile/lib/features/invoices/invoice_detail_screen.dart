import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/invoice.dart';
import 'pdf_open.dart';

class InvoiceDetailScreen extends ConsumerStatefulWidget {
  const InvoiceDetailScreen({super.key, required this.invoiceId});
  final String invoiceId;

  @override
  ConsumerState<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends ConsumerState<InvoiceDetailScreen> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _markPaid() async {
    setState(() => _busy = true);
    try {
      await ref.read(invoicesRepositoryProvider).updateStatus(widget.invoiceId, 'paid');
      ref.invalidate(invoiceProvider(widget.invoiceId));
      await ref.read(invoicesProvider.notifier).refresh();
      _toast('Invoice marked paid');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(invoiceProvider(widget.invoiceId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Invoice'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(invoiceProvider(widget.invoiceId)),
        ),
        data: (inv) => _content(context, inv),
      ),
    );
  }

  Widget _content(BuildContext context, Invoice inv) {
    final role = ref.watch(sessionProvider).value?.role;
    final canManage = role != null && (role.isHeadOffice || role.isFranchisee);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        DetailHero(
          title: inv.invoiceNumber,
          status: inv.status.label,
          tone: inv.status.tone,
        ),
        const SizedBox(height: 6),
        AppCard(
          child: Column(
            children: [
              DetailRow(icon: LucideIcons.user, label: 'Customer', value: inv.customerName),
              DetailRow(icon: LucideIcons.hash, label: 'GSTIN', value: inv.customerGstin ?? '—'),
              if ((inv.customerAddress ?? '').isNotEmpty)
                DetailRow(icon: LucideIcons.receipt, label: 'Bill to', value: inv.customerAddress!),
              if (((inv.shipToAddress ?? inv.customerAddress) ?? '').isNotEmpty)
                DetailRow(icon: LucideIcons.truck, label: 'Ship to', value: (inv.shipToAddress ?? inv.customerAddress)!),
              DetailRow(
                icon: LucideIcons.calendar,
                label: 'Date',
                value: formatDate(inv.issuedAt),
                last: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text('Line items',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        AppCard(
          child: Column(
            children: [
              for (var i = 0; i < inv.lines.length; i++) ...[
                if (i > 0) const Divider(height: 20),
                _LineRow(line: inv.lines[i]),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            children: [
              _total(context, 'Subtotal', inv.subtotal),
              _total(context, 'Discount', -inv.discountTotal),
              if (inv.isInterState)
                _total(context, 'IGST', inv.igst)
              else ...[
                _total(context, 'CGST', inv.cgst),
                _total(context, 'SGST', inv.sgst),
              ],
              const Divider(height: 20),
              _total(context, 'Grand total', inv.total, bold: true),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'View PDF',
          icon: LucideIcons.fileText,
          onPressed: () =>
              openInvoicePdf(context, ref, invoiceId: inv.id, number: inv.invoiceNumber),
        ),
        if (canManage && inv.status == InvoiceStatus.issued) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _markPaid,
              icon: const Icon(LucideIcons.check, size: 18),
              label: const Text('Mark paid'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _total(BuildContext context, String label, double value, {bool bold = false}) {
    final style = TextStyle(
      fontSize: bold ? 16 : 14,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: bold ? null : mutedColor(context), fontSize: bold ? 16 : 14)),
          Text(formatMoney(value), style: style),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line});
  final InvoiceLine line;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(line.description, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${line.quantity} × ${formatMoney(line.unitPrice)}'
              '${line.discountPercent > 0 ? ' · -${line.discountPercent.toStringAsFixed(0)}%' : ''}'
              ' · GST ${line.gstPercent.toStringAsFixed(0)}%',
              style: TextStyle(fontSize: 12.5, color: mutedColor(context)),
            ),
            Text(formatMoney(line.lineTotal),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ],
    );
  }
}
