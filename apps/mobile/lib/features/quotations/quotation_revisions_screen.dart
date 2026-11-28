import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/quotation.dart';
import 'quotation_detail_screen.dart';

/// The revision chain for a quotation (#12 / SOW §7). Each revision is a real row;
/// an older one can be reverted to (which clones it as a new current revision).
class QuotationRevisionsScreen extends ConsumerStatefulWidget {
  const QuotationRevisionsScreen({super.key, required this.quoteId});
  final String quoteId;

  @override
  ConsumerState<QuotationRevisionsScreen> createState() =>
      _QuotationRevisionsScreenState();
}

class _QuotationRevisionsScreenState extends ConsumerState<QuotationRevisionsScreen> {
  bool _busy = false;

  Future<void> _revert(Quotation rev) async {
    setState(() => _busy = true);
    try {
      final current = await ref.read(quotationsRepositoryProvider).revert(rev.id);
      ref.invalidate(quotationRevisionsProvider(widget.quoteId));
      if (rev.leadId != null) ref.invalidate(leadQuotationsProvider(rev.leadId!));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Reverted — now Rev ${current.revisionNumber}')));
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => QuotationDetailScreen(quoteId: current.id)),
      );
    } on ApiError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(quotationRevisionsProvider(widget.quoteId));
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Revision history')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(quotationRevisionsProvider(widget.quoteId)),
        ),
        data: (revisions) {
          if (revisions.isEmpty) {
            return Center(
              child: Text('No revisions yet.', style: TextStyle(color: mutedColor(context))),
            );
          }
          final canRevert = !revisions.any((r) =>
              r.status == QuotationStatus.converted || r.status == QuotationStatus.expired);
          return ListView(
            padding: kListPadding,
            children: [
              for (final r in revisions) ...[
                _revisionCard(context, r, canRevert),
                const SizedBox(height: 12),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _revisionCard(BuildContext context, Quotation r, bool canRevert) {
    final muted = mutedColor(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Revision ${r.revisionNumber}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(width: 8),
              StatusPill(label: r.status.label, tone: r.status.tone),
              const Spacer(),
              if (r.isCurrent)
                const AppBadge(label: 'Current', variant: BadgeVariant.accent),
            ],
          ),
          if (r.createdAt != null) ...[
            const SizedBox(height: 2),
            Text(formatDateTime(r.createdAt),
                style: TextStyle(fontSize: 12.5, color: muted)),
          ],
          const Divider(height: 20),
          for (final l in r.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${l.quantity} × ${l.description}',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 8),
                  Text(formatMoney(l.lineTotal),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total', style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
              Text(formatMoney(r.total),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ],
          ),
          if (!r.isCurrent && canRevert) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _revert(r),
                icon: const Icon(LucideIcons.rotateCcw, size: 18),
                label: const Text('Revert to this revision'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
