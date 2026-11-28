import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/support_case.dart';
import 'support_assignee_sheet.dart';

/// A single support case: details + status transitions + reassign (batch12).
class SupportCaseDetailScreen extends ConsumerStatefulWidget {
  const SupportCaseDetailScreen({super.key, required this.caseId});
  final String caseId;

  @override
  ConsumerState<SupportCaseDetailScreen> createState() => _SupportCaseDetailScreenState();
}

class _SupportCaseDetailScreenState extends ConsumerState<SupportCaseDetailScreen> {
  bool _busy = false;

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
      ref.invalidate(supportCaseProvider(widget.caseId));
      await ref.read(supportCasesProvider.notifier).refresh();
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markInProgress() => _run(
        () => ref
            .read(supportCasesRepositoryProvider)
            .update(widget.caseId, status: SupportCaseStatus.inProgress.wire),
        'Case moved to in progress',
      );

  Future<void> _resolve() async {
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ResolveSheet(),
    );
    if (note == null) return;
    await _run(
      () => ref.read(supportCasesRepositoryProvider).update(
            widget.caseId,
            status: SupportCaseStatus.resolved.wire,
            resolutionNote: note,
          ),
      'Case resolved',
    );
  }

  Future<void> _reassign(SupportCase c) async {
    final choice = await showSupportAssigneeSheet(context, c.franchiseId);
    if (choice == null) return;
    await _run(
      () => ref.read(supportCasesRepositoryProvider).assign(widget.caseId, choice.id),
      choice.id == null ? 'Auto-assigned' : 'Reassigned',
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(supportCaseProvider(widget.caseId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Support case'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: 'Could not load the case',
          onRetry: () => ref.invalidate(supportCaseProvider(widget.caseId)),
        ),
        data: (c) => _content(c),
      ),
    );
  }

  Widget _content(SupportCase c) {
    final muted = mutedColor(context);
    final user = ref.watch(sessionProvider).value;
    final canManage = user?.role.canManageSupportCases ?? false;
    final showFranchise = user?.franchiseId == null;
    return ListView(
      padding: kListPadding.copyWith(top: 0),
      children: [
        DetailHero(
          title: c.subject,
          subtitle: c.caseNumber,
          status: c.status.label,
          tone: c.status.tone,
        ),
        const SizedBox(height: 6),
        AppCard(
          child: Column(
            children: [
              if (c.customerLabel.isNotEmpty)
                DetailRow(icon: LucideIcons.user, label: 'Customer', value: c.customerLabel),
              if ((c.customerPhone ?? '').isNotEmpty)
                DetailRow(icon: LucideIcons.phone, label: 'Phone', value: c.customerPhone!),
              if (showFranchise && (c.franchiseName ?? '').isNotEmpty)
                DetailRow(
                    icon: LucideIcons.building2, label: 'Franchise', value: c.franchiseName!),
              DetailRow(
                icon: LucideIcons.userCheck,
                label: 'Assigned to',
                value: (c.assignedToName ?? '').isNotEmpty ? c.assignedToName! : 'Unassigned',
              ),
              if (c.createdAt != null)
                DetailRow(
                    icon: LucideIcons.calendar, label: 'Created', value: formatDateTime(c.createdAt)),
              DetailRow(
                icon: LucideIcons.fileText,
                label: 'Details',
                value: c.details,
                last: true,
              ),
            ],
          ),
        ),
        if ((c.resolutionNote ?? '').isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Resolution',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          AppCard(child: Text(c.resolutionNote!, style: TextStyle(color: muted))),
        ],
        if (c.refOrderId != null) ...[
          const SizedBox(height: 12),
          AppCard(
            onTap: () => context.push('/orders/${c.refOrderId}'),
            child: Row(
              children: [
                Icon(LucideIcons.shoppingCart, size: 18, color: muted),
                const SizedBox(width: 10),
                const Expanded(child: Text('Linked order')),
                Icon(LucideIcons.chevronRight, size: 16, color: muted),
              ],
            ),
          ),
        ],
        if (canManage) ...[
          const SizedBox(height: 20),
          if (c.status == SupportCaseStatus.open)
            SizedBox(
              width: double.infinity,
              child: PrimaryButton(
                label: 'Mark in progress',
                icon: LucideIcons.play,
                loading: _busy,
                onPressed: _busy ? null : _markInProgress,
              ),
            ),
          if (c.status != SupportCaseStatus.resolved) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: AppButton.outline(
                label: 'Resolve case',
                icon: LucideIcons.checkCheck,
                loading: _busy,
                onPressed: _busy ? null : _resolve,
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: AppButton.outline(
              label: (c.assignedToName ?? '').isNotEmpty ? 'Reassign' : 'Assign',
              icon: LucideIcons.userCog,
              loading: _busy,
              onPressed: _busy ? null : () => _reassign(c),
            ),
          ),
        ],
      ],
    );
  }
}

/// Bottom sheet capturing the (required) resolution note.
class _ResolveSheet extends StatefulWidget {
  const _ResolveSheet();

  @override
  State<_ResolveSheet> createState() => _ResolveSheetState();
}

class _ResolveSheetState extends State<_ResolveSheet> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Resolve case',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          LabeledField(
            label: 'Resolution note',
            child: TextField(
              controller: _note,
              maxLines: 3,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'How was it resolved?'),
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'Resolve',
            icon: LucideIcons.checkCheck,
            onPressed: () {
              final note = _note.text.trim();
              if (note.isEmpty) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('Add a resolution note')));
                return;
              }
              Navigator.of(context).pop(note);
            },
          ),
        ],
      ),
    );
  }
}
