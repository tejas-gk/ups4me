import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/quotation.dart';
import '../../data/models/role.dart';
import '../activity/activity_screen.dart';
import '../leads/convert_summary_screen.dart';
import 'quotation_actions.dart';
import 'quotation_form_screen.dart';
import 'quotation_revisions_screen.dart';

class QuotationDetailScreen extends ConsumerStatefulWidget {
  const QuotationDetailScreen({super.key, required this.quoteId});
  final String quoteId;

  @override
  ConsumerState<QuotationDetailScreen> createState() => _QuotationDetailScreenState();
}

class _QuotationDetailScreenState extends ConsumerState<QuotationDetailScreen> {
  bool _busy = false;

  Future<void> _transition(Quotation q, QuotationStatus to, String ok) async {
    setState(() => _busy = true);
    try {
      await ref.read(quotationsRepositoryProvider).transition(q.id, to);
      ref.invalidate(quotationProvider(widget.quoteId));
      if (q.leadId != null) ref.invalidate(leadQuotationsProvider(q.leadId!));
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _convert(Quotation q) async {
    if (q.leadId == null) {
      _toast('This quotation has no lead to convert.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ConvertSummaryScreen(leadId: q.leadId!, quote: q),
    ));
    if (!mounted) return;
    ref.invalidate(quotationProvider(widget.quoteId));
    ref.invalidate(leadQuotationsProvider(q.leadId!));
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(quotationProvider(widget.quoteId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Quotation'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(quotationProvider(widget.quoteId)),
        ),
        data: (q) => _content(context, q),
      ),
    );
  }

  Widget _content(BuildContext context, Quotation q) {
    final muted = mutedColor(context);
    return ListView(
      padding: kListPadding.copyWith(top: 0),
      children: [
        DetailHero(
          title: q.customerName,
          subtitle: '${q.quoteNumber} · Rev ${q.revisionNumber}',
          status: q.status.label,
          tone: q.status.tone,
        ),
        if (q.leadId != null || q.orderId != null) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            if (q.leadId != null)
              OutlinedButton.icon(
                onPressed: () => context.push('/leads/${q.leadId}'),
                icon: const Icon(LucideIcons.target, size: 15),
                label: const Text('View lead'),
              ),
            if (q.orderId != null)
              OutlinedButton.icon(
                onPressed: () => context.push('/orders/${q.orderId}'),
                icon: const Icon(LucideIcons.shoppingCart, size: 15),
                label: Text(q.orderNumber ?? 'View order'),
              ),
          ]),
        ],
        if (!q.isCurrent) ...[
          const SizedBox(height: 10),
          _oldRevisionBanner(context),
        ],
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            children: [
              for (final line in q.lines) _LineRow(line: line),
              const Divider(height: 24),
              _totalRow(context, 'Subtotal', q.subtotal),
              if (q.discountTotal > 0) _totalRow(context, 'Discount', -q.discountTotal),
              _totalRow(context, 'GST', q.gstTotal),
              const SizedBox(height: 6),
              _totalRow(context, 'Total', q.total, bold: true),
            ],
          ),
        ),
        if (q.deliveryWithinDays != null) ...[
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(LucideIcons.truck, size: 18, color: muted),
                const SizedBox(width: 10),
                Text('Delivery commitment', style: TextStyle(color: muted)),
                const Spacer(),
                Text('Within ${q.deliveryWithinDays} days',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        _secondary('Revision history', LucideIcons.history, () {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => QuotationRevisionsScreen(quoteId: q.id),
          ));
        }),
        if ((q.notes ?? '').isNotEmpty) ...[
          const SizedBox(height: 14),
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.stickyNote, size: 16, color: muted),
                const SizedBox(width: 10),
                Expanded(child: Text(q.notes!)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        ..._actions(q),
        const SizedBox(height: 20),
        ActivityButton(resourceType: 'quotation', resourceId: q.id),
      ],
    );
  }

  List<Widget> _actions(Quotation q) {
    // Only the current revision is actionable; older revisions are read-only
    // (revert to one from the revision history).
    if (!q.isCurrent) {
      return [
        _pdfAndLink(q),
        const SizedBox(height: 10),
        _infoCard(context, 'This is an older revision. Open Revision history to view or '
            'revert to the current one.'),
      ];
    }

    final role = ref.watch(sessionProvider).value?.role;
    final zeroDiscount = q.discountTotal == 0;
    // A DISCOUNTED quotation is approved by the HO Executive and nobody else
    // (mirrors quotation_service.transition); a zero-discount one may also be
    // approved by finance or by the sales side.
    final canApprove = role == Role.hoExecutive ||
        (zeroDiscount &&
            (role == Role.finance ||
                (role?.isFranchisee ?? false) ||
                role == Role.salesExecutive));
    final canReject =
        role == Role.admin || role == Role.hoExecutive || (role?.isFranchisee ?? false);
    final out = <Widget>[];

    switch (q.status) {
      case QuotationStatus.draft:
        out.add(PrimaryButton(
          label: 'Submit for approval',
          icon: LucideIcons.send,
          loading: _busy,
          onPressed: () => _transition(q, QuotationStatus.submitted, 'Submitted for approval'),
        ));
      case QuotationStatus.submitted:
        if (canApprove) {
          out.add(PrimaryButton(
            label: 'Approve',
            icon: LucideIcons.check,
            loading: _busy,
            onPressed: () => _transition(q, QuotationStatus.approved, 'Quotation approved'),
          ));
        }
        if (canReject) {
          if (canApprove) out.add(const SizedBox(height: 10));
          out.add(_secondary('Reject', LucideIcons.x,
              () => _transition(q, QuotationStatus.rejected, 'Quotation rejected')));
        }
        if (!canApprove) {
          if (out.isNotEmpty) out.add(const SizedBox(height: 10));
          out.add(_infoCard(
              context,
              zeroDiscount
                  ? 'Awaiting approval.'
                  : 'This quote has a discount — only a Head Office Executive '
                      'can approve it.'));
        }
      case QuotationStatus.approved:
        out.add(_pdfAndLink(q));
        out.add(const SizedBox(height: 10));
        out.add(PrimaryButton(
          label: 'Convert to order',
          icon: LucideIcons.packageCheck,
          loading: _busy,
          onPressed: () => _convert(q),
        ));
        out.add(const SizedBox(height: 10));
        out.add(_secondary('Mark as sent', LucideIcons.send,
            () => _transition(q, QuotationStatus.sent, 'Marked as sent')));
      case QuotationStatus.sent:
        out.add(_pdfAndLink(q));
        out.add(const SizedBox(height: 10));
        out.add(PrimaryButton(
          label: 'Convert to order',
          icon: LucideIcons.packageCheck,
          loading: _busy,
          onPressed: () => _convert(q),
        ));
      case QuotationStatus.converted:
        out.add(_pdfAndLink(q));
      case QuotationStatus.expired:
        break;
      case QuotationStatus.rejected:
        break;
    }

    // Amend is available on the current revision at any live stage — it records
    // the prior iteration and creates a new revision.
    if (q.status != QuotationStatus.converted && q.status != QuotationStatus.expired) {
      out.add(const SizedBox(height: 10));
      out.add(_secondary('Amend (new revision)', LucideIcons.pencil, () => _openEdit(q)));
    }
    return out;
  }

  Widget _pdfAndLink(Quotation q) => Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => openQuotationPdf(context, ref, quoteId: q.id, number: q.quoteNumber),
              icon: const Icon(LucideIcons.fileText, size: 18),
              label: const Text('Download PDF'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => shareQuotationLink(context, ref, quoteId: q.id),
              icon: const Icon(LucideIcons.link, size: 18),
              label: const Text('Generate link'),
            ),
          ),
        ],
      );

  Future<void> _openEdit(Quotation q) async {
    final updated = await Navigator.of(context)
        .push<Quotation>(MaterialPageRoute(builder: (_) => QuotationFormScreen(quote: q)));
    if (!mounted) return;
    ref.invalidate(quotationProvider(widget.quoteId));
    ref.invalidate(quotationRevisionsProvider(widget.quoteId));
    if (q.leadId != null) ref.invalidate(leadQuotationsProvider(q.leadId!));
    // The amendment created a new revision — jump to it.
    if (updated != null && updated.id != q.id) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => QuotationDetailScreen(quoteId: updated.id)),
      );
    }
  }

  Widget _oldRevisionBanner(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final info = AppStatus.foreground(StatusTone.info, dark);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: info.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: info.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.history, size: 18, color: info),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'This is an older revision — read-only. Revert to it from the revision '
              'history to make it current.',
              style: TextStyle(color: info, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _secondary(String label, IconData icon, VoidCallback onTap) => SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _busy ? null : onTap,
          icon: Icon(icon, size: 18),
          label: Text(label),
        ),
      );

  Widget _infoCard(BuildContext context, String text) => AppCard(
        child: Row(
          children: [
            Icon(LucideIcons.info, size: 18, color: mutedColor(context)),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: mutedColor(context)))),
          ],
        ),
      );

  Widget _totalRow(BuildContext context, String label, double value, {bool bold = false}) {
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
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line});
  final QuotationLine line;

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    final sub = [
      '${line.quantity} × ${formatMoney(line.unitPrice)}',
      if (line.discountPercent > 0) '−${line.discountPercent.toStringAsFixed(0)}%',
      'GST ${line.gstPercent.toStringAsFixed(0)}%',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.description,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 2),
                Text(sub, style: TextStyle(fontSize: 12.5, color: muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(formatMoney(line.lineTotal),
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
