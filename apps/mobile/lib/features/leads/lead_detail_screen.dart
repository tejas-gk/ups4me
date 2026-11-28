import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/followup.dart';
import '../../data/models/lead.dart';
import '../../data/models/quotation.dart';
import '../../data/models/role.dart';
import '../activity/activity_screen.dart';
import '../quotations/quotation_form_screen.dart';
import 'convert_summary_screen.dart';
import 'leads_screen.dart' show leadFollowUpDue;

LeadStatus? _advanceTarget(LeadStatus s) {
  switch (s) {
    case LeadStatus.newLead:
      return LeadStatus.contacted;
    case LeadStatus.contacted:
    case LeadStatus.requirementCollected:
      return LeadStatus.qualified;
    case LeadStatus.qualified:
      return LeadStatus.quotationSent;
    // Negotiation is NOT part of the normal flow — it is offered separately,
    // and only when the live quotation carries a discount.
    case LeadStatus.quotationSent:
      return LeadStatus.won;
    case LeadStatus.negotiation:
      return LeadStatus.won;
    case LeadStatus.won:
    case LeadStatus.lost:
      return null;
  }
}

class LeadDetailScreen extends ConsumerStatefulWidget {
  const LeadDetailScreen({super.key, required this.leadId});
  final String leadId;

  @override
  ConsumerState<LeadDetailScreen> createState() => _LeadDetailScreenState();
}

class _LeadDetailScreenState extends ConsumerState<LeadDetailScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(leadProvider(widget.leadId));
      await ref.read(leadsProvider.notifier).refresh();
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// Convert an accepted lead: pick its approved quote → create customer + order +
  /// invoice, then open the order. Installation is scheduled later by HO/Service Manager.
  Future<void> _convert(Lead lead) async {
    setState(() => _busy = true);
    try {
      final quotes = await ref.read(leadQuotationsProvider(lead.id).future);
      final approved = quotes
          .where((q) =>
              q.status == QuotationStatus.approved || q.status == QuotationStatus.sent)
          .toList();
      if (approved.isEmpty) {
        _toast('Approve a quotation first, then convert.');
        return;
      }
      Quotation? chosen = approved.length == 1 ? approved.first : null;
      if (chosen == null && mounted) {
        chosen = await showModalBottomSheet<Quotation>(
          context: context,
          builder: (_) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Choose the accepted quotation',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                for (final q in approved)
                  ListTile(
                    title: Text(q.quoteNumber),
                    subtitle: Text(formatMoney(q.total)),
                    onTap: () => Navigator.of(context).pop(q),
                  ),
              ],
            ),
          ),
        );
      }
      if (chosen == null || !mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ConvertSummaryScreen(
          leadId: lead.id,
          quote: chosen!,
          phone: lead.phone,
          billingAddress: lead.fullAddress,
        ),
      ));
      ref.invalidate(leadProvider(widget.leadId));
      ref.invalidate(leadQuotationsProvider(lead.id));
      await ref.read(leadsProvider.notifier).refresh();
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(leadProvider(widget.leadId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Lead'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(leadProvider(widget.leadId)),
        ),
        data: (lead) => _content(context, lead),
      ),
    );
  }

  Widget _content(BuildContext context, Lead lead) {
    final owner = lead.assignedToName ??
        (lead.assignedToId == null ? 'Unassigned' : 'Assigned');
    return ListView(
      padding: kListPadding.copyWith(top: 0),
      children: [
        DetailHero(
          title: lead.customerName,
          subtitle: lead.leadNumber,
          status: lead.status.label,
          tone: lead.status.tone,
        ),
        const SizedBox(height: 6),
        AppCard(
          child: Column(
            children: [
              _row(context, LucideIcons.userCheck, 'Owner', owner),
              if ((lead.phone ?? '').isNotEmpty)
                _row(context, LucideIcons.phone, 'Phone', lead.phone!),
              if ((lead.locationLabel ?? '').isNotEmpty)
                _row(context, LucideIcons.mapPin, 'Location', lead.locationLabel!),
              if ((lead.address ?? '').isNotEmpty)
                _row(context, LucideIcons.house, 'Address', lead.address!),
              if ((lead.pincode ?? '').isNotEmpty)
                _row(context, LucideIcons.hash, 'Pincode', lead.pincode!),
              if ((lead.email ?? '').isNotEmpty)
                _row(context, LucideIcons.mail, 'Email', lead.email!),
              if (lead.source != null)
                _row(context, LucideIcons.inbox, 'Source', lead.source!.label),
              if (lead.applicationType != null)
                _row(context, LucideIcons.building2, 'Application', lead.applicationType!.label),
              if (lead.requirementSummary != null)
                _row(context, LucideIcons.zap, 'Requirements', lead.requirementSummary!),
              if (lead.inquiryDate != null)
                _row(context, LucideIcons.calendarDays, 'Inquiry date',
                    formatDate(lead.inquiryDate)),
              if (lead.nextFollowUp != null)
                _row(context, LucideIcons.calendarClock, 'Next follow-up',
                    formatDate(lead.nextFollowUp),
                    trailing: leadFollowUpDue(lead)
                        ? const StatusPill(label: 'Overdue', tone: StatusTone.danger)
                        : null),
              _row(
                context,
                LucideIcons.stickyNote,
                'Notes',
                (lead.notes ?? '').isNotEmpty ? lead.notes! : '—',
                last: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _FollowupsSection(leadId: lead.id, locked: lead.isConverted),
        const SizedBox(height: 20),
        _QuotationsSection(lead: lead),
        const SizedBox(height: 20),
        ..._actions(lead),
        const SizedBox(height: 20),
        ActivityButton(resourceType: 'lead', resourceId: lead.id),
      ],
    );
  }

  List<Widget> _actions(Lead lead) {
    final widgets = <Widget>[];
    final target = _advanceTarget(lead.status);
    final role = ref.read(sessionProvider).value?.role;
    final canReassign = role == Role.hoExecutive || role == Role.admin;
    final live = lead.status != LeadStatus.won && lead.status != LeadStatus.lost;
    // Convert is available only once the lead is WON and one of its quotations
    // has been approved (SOW §5). Until then the button stays hidden.
    final quotes = ref.watch(leadQuotationsProvider(lead.id)).value ?? const [];
    // A lead can be marked WON once its current quotation is APPROVED (sharing
    // is optional). The stock check happens later, at convert-to-order.
    Quotation? currentQuote;
    for (final q in quotes) {
      if (q.isCurrent) {
        currentQuote = q;
        break;
      }
    }
    final approvedQuote = currentQuote != null &&
        (currentQuote.status == QuotationStatus.approved ||
            currentQuote.status == QuotationStatus.sent);
    final canConvert = lead.status == LeadStatus.won && approvedQuote;
    // Negotiation only applies once a discount is actually on the table.
    final canNegotiate = lead.status == LeadStatus.quotationSent &&
        (currentQuote?.hasDiscount ?? false);

    if (lead.isConverted) {
      widgets.add(AppCard(
        child: Row(children: [
          Icon(LucideIcons.checkCheck, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          const Expanded(child: Text('Converted — customer, order & invoice created.')),
        ]),
      ));
      return widgets;
    }

    if (lead.status == LeadStatus.lost) {
      widgets.add(PrimaryButton(
        label: 'Reopen lead',
        icon: LucideIcons.rotateCcw,
        loading: _busy,
        onPressed: () => _run(
          () => ref.read(leadsRepositoryProvider).transition(lead.id, LeadStatus.newLead),
          'Lead reopened',
        ),
      ));
      return widgets;
    }

    // Convert (create order + invoice) — only once won + an approved quotation.
    if (canConvert) {
      widgets.add(PrimaryButton(
        label: 'Convert (create order + invoice)',
        icon: LucideIcons.fileCheck,
        loading: _busy,
        onPressed: () => _convert(lead),
      ));
    }

    if (live && target != null) {
      final isWon = target == LeadStatus.won;
      final label = isWon ? 'Mark as won' : 'Move to ${target.label}';
      // Both "quotation sent" and "won" need an APPROVED quotation behind them —
      // disable (with a hint) until one exists.
      final needsApproved = isWon || target == LeadStatus.quotationSent;
      final stepBlocked = needsApproved && !approvedQuote;
      if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 10));
      widgets.add(SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: (_busy || stepBlocked)
              ? null
              : () => _run(
                    () => ref.read(leadsRepositoryProvider).transition(lead.id, target),
                    'Lead updated',
                  ),
          icon: const Icon(LucideIcons.arrowRight, size: 18),
          label: Text(label),
        ),
      ));
      if (stepBlocked) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              currentQuote == null
                  ? 'Generate a quotation for this lead first.'
                  : 'Approve the quotation before moving this lead forward.',
              style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
        ));
      }
    }

    // Optional, discount-only side step.
    if (live && canNegotiate) {
      widgets.add(const SizedBox(height: 10));
      widgets.add(SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run(
                    () => ref
                        .read(leadsRepositoryProvider)
                        .transition(lead.id, LeadStatus.negotiation),
                    'Lead updated',
                  ),
          icon: const Icon(LucideIcons.handshake, size: 18),
          label: const Text('Move to negotiation'),
        ),
      ));
    }

    if (live) {
      // Reassign owner is head-office only (auto-assign covers everyone else).
      if (canReassign) {
        widgets.add(const SizedBox(height: 10));
        widgets.add(SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _openAssign(lead),
            icon: const Icon(LucideIcons.userCheck, size: 18),
            label: Text(lead.assignedToId == null ? 'Assign owner' : 'Reassign owner'),
          ),
        ));
      }
      widgets.add(const SizedBox(height: 10));
      widgets.add(SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run(
                    () => ref.read(leadsRepositoryProvider).transition(lead.id, LeadStatus.lost),
                    'Lead marked lost',
                  ),
          icon: const Icon(LucideIcons.x, size: 18),
          label: const Text('Mark lost'),
        ),
      ));
    }
    return widgets;
  }

  Future<void> _openAssign(Lead lead) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AssignSheet(currentId: lead.assignedToId),
    );
    if (picked != null && picked != lead.assignedToId) {
      await _run(
        () => ref.read(leadsRepositoryProvider).assign(lead.id, picked),
        'Lead reassigned',
      );
    }
  }

  Widget _row(BuildContext context, IconData icon, String label, String value,
      {bool last = false, Widget? trailing}) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 14),
      // Same visual as the shared DetailRow (tinted icon tile), plus a trailing slot.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IconTile(icon: icon, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600, color: mutedColor(context))),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ],
      ),
    );
  }

}

/// Follow-ups on a lead: schedule new ones, reschedule or mark complete. The
/// lead's denormalised next_follow_up updates as these change.
class _FollowupsSection extends ConsumerStatefulWidget {
  const _FollowupsSection({required this.leadId, this.locked = false});
  final String leadId;

  /// When the lead is converted, no new follow-ups can be scheduled.
  final bool locked;

  @override
  ConsumerState<_FollowupsSection> createState() => _FollowupsSectionState();
}

class _FollowupsSectionState extends ConsumerState<_FollowupsSection> {
  bool _busy = false;

  String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _run(Future<void> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(leadFollowupsProvider(widget.leadId));
      ref.invalidate(leadProvider(widget.leadId));
      await ref.read(leadsProvider.notifier).refresh();
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Follow-up dates are commitments, so the picker starts at today — a date
  /// that has already passed cannot be actioned (the backend rejects it too).
  Future<DateTime?> _pickDate(DateTime initial) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: today,
      lastDate: now.add(const Duration(days: 365)),
    );
  }

  Future<void> _add() async {
    final picked = await _pickDate(DateTime.now().add(const Duration(days: 3)));
    if (picked == null) return;
    await _run(
      () => ref.read(leadsRepositoryProvider).createFollowup(widget.leadId, dueOn: _ymd(picked)),
      'Follow-up scheduled',
    );
  }

  Future<void> _reschedule(Followup f) async {
    final picked = await _pickDate(f.dueOn);
    if (picked == null) return;
    await _run(
      () => ref.read(leadsRepositoryProvider).rescheduleFollowup(f.id, dueOn: _ymd(picked)),
      'Follow-up rescheduled',
    );
  }

  Future<void> _complete(Followup f) => _run(
        () => ref.read(leadsRepositoryProvider).completeFollowup(f.id),
        'Follow-up completed',
      );

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(leadFollowupsProvider(widget.leadId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Follow-ups',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const Spacer(),
            if (!widget.locked)
              TextButton.icon(
                onPressed: _busy ? null : _add,
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('Add'),
              ),
          ],
        ),
        const SizedBox(height: 4),
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(8),
            child: Center(child: SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))),
          ),
          error: (e, _) => Text('Could not load follow-ups', style: TextStyle(color: mutedColor(context))),
          data: (items) {
            if (items.isEmpty) {
              return Text('No follow-ups scheduled.',
                  style: TextStyle(color: mutedColor(context), fontSize: 13));
            }
            final today = DateTime.now();
            return Column(
              children: [
                for (final f in items) ...[
                  AppCard(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Row(
                      children: [
                        Icon(
                          f.isDone ? LucideIcons.checkCheck : LucideIcons.calendarClock,
                          size: 18,
                          color: mutedColor(context),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(formatDate(f.dueOn),
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              if ((f.note ?? '').isNotEmpty)
                                Text(f.note!, style: TextStyle(fontSize: 12, color: mutedColor(context))),
                            ],
                          ),
                        ),
                        if (f.isDone)
                          const StatusPill(label: 'Done', tone: StatusTone.success)
                        else if (!f.dueOn.isAfter(today))
                          const StatusPill(label: 'Due', tone: StatusTone.danger),
                        if (!f.isDone) ...[
                          IconButton(
                            tooltip: 'Reschedule',
                            visualDensity: VisualDensity.compact,
                            onPressed: _busy ? null : () => _reschedule(f),
                            icon: const Icon(LucideIcons.calendarClock, size: 18),
                          ),
                          IconButton(
                            tooltip: 'Mark complete',
                            visualDensity: VisualDensity.compact,
                            onPressed: _busy ? null : () => _complete(f),
                            icon: const Icon(LucideIcons.check, size: 18),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Bottom sheet to pick a lead owner from the eligible executives, showing each
/// one's current active-lead load (least-loaded first — the auto-assign order).
class _AssignSheet extends ConsumerWidget {
  const _AssignSheet({this.currentId});
  final String? currentId;

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(leadAssigneesProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Assign owner',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ),
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(12),
                child:
                    Text('Could not load executives', style: TextStyle(color: mutedColor(context))),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('No assignable executives',
                        style: TextStyle(color: mutedColor(context))),
                  );
                }
                final sorted = [...list]..sort((a, b) => a.activeLeadCount.compareTo(b.activeLeadCount));
                return Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final a in sorted)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: InitialsAvatar(initials: _initials(a.name), size: 38),
                          title: Text(a.name),
                          subtitle: Text(
                            '${a.role.replaceAll('_', ' ')} · ${a.activeLeadCount} active',
                            style: TextStyle(color: mutedColor(context)),
                          ),
                          trailing: a.id == currentId
                              ? Icon(LucideIcons.check,
                                  size: 18, color: Theme.of(context).colorScheme.primary)
                              : null,
                          onTap: () => Navigator.of(context).pop(a.id),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Quotations for a lead + a "New quotation" entry point (SOW §6 — quotations
/// are reachable inside Lead detail).
class _QuotationsSection extends ConsumerWidget {
  const _QuotationsSection({required this.lead});
  final Lead lead;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(leadQuotationsProvider(lead.id));
    // A lead has ONE quotation chain: if it already has a current quote, adding
    // "another" is really a REVISION of it (amend), not a brand-new quotation.
    final currentList = (async.value ?? const <Quotation>[]).where((q) => q.isCurrent).toList();
    final current = currentList.isEmpty ? null : currentList.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Quotations',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ),
            if (!lead.isConverted)
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => current != null
                        ? QuotationFormScreen(quote: current)
                        : QuotationFormScreen(lead: lead),
                  ),
                ),
                icon: Icon(current != null ? LucideIcons.pencil : LucideIcons.plus, size: 16),
                label: Text(current != null ? 'Revise' : 'New'),
              ),
          ],
        ),
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(8),
            child: LinearProgressIndicator(),
          ),
          error: (e, _) => Text('Could not load quotations',
              style: TextStyle(color: mutedColor(context))),
          data: (quotes) {
            if (quotes.isEmpty) {
              return AppCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(LucideIcons.fileText, size: 16, color: mutedColor(context)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('No quotations yet.',
                          style: TextStyle(color: mutedColor(context))),
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: [
                for (final q in quotes) ...[
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    onTap: () => context.push('/quotations/${q.id}'),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(q.quoteNumber,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(formatMoney(q.total),
                                  style: TextStyle(fontSize: 13, color: mutedColor(context))),
                            ],
                          ),
                        ),
                        StatusPill(label: q.status.label, tone: q.status.tone),
                        const SizedBox(width: 2),
                        Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}
