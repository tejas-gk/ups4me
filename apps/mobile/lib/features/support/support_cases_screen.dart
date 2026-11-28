import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/stages.dart';
import '../../common/ui.dart';
import '../../data/models/support_case.dart';
import 'support_case_detail_screen.dart';
import 'support_case_form_screen.dart';

/// Quick filters for the support-case list.
enum _CaseFilter {
  all('All'),
  open('Open'),
  inProgress('In progress'),
  resolved('Resolved');

  const _CaseFilter(this.label);
  final String label;

  bool matches(SupportCase c) {
    switch (this) {
      case _CaseFilter.all:
        return true;
      case _CaseFilter.open:
        return c.status == SupportCaseStatus.open;
      case _CaseFilter.inProgress:
        return c.status == SupportCaseStatus.inProgress;
      case _CaseFilter.resolved:
        return c.status == SupportCaseStatus.resolved;
    }
  }
}

/// Customer-support "Support cases" tab (batch12). The shell supplies the AppBar.
class SupportCasesScreen extends ConsumerStatefulWidget {
  const SupportCasesScreen({super.key});

  @override
  ConsumerState<SupportCasesScreen> createState() => _SupportCasesScreenState();
}

class _SupportCasesScreenState extends ConsumerState<SupportCasesScreen> {
  _CaseFilter _filter = _CaseFilter.all;
  String _query = '';

  bool _matches(SupportCase c) =>
      _filter.matches(c) &&
      matchesQuery(_query, [c.subject, c.caseNumber, c.customerLabel, c.customerPhone, c.assignedToName]);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(supportCasesProvider);
    final cases = async.value;
    final user = ref.watch(sessionProvider).value;
    final canManage = user?.role.canManageSupportCases ?? false;
    // All-franchises (HO/unscoped) support sees which franchise each case is in.
    final showFranchise = user?.franchiseId == null;
    final open = cases?.where((c) => c.status != SupportCaseStatus.resolved).length ?? 0;
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton(
              heroTag: null,
              tooltip: 'New case',
              onPressed: () async {
                final created = await Navigator.of(context, rootNavigator: true).push<bool>(
                  MaterialPageRoute(builder: (_) => const SupportCaseFormScreen()),
                );
                if (created == true) {
                  ref.read(supportCasesProvider.notifier).refresh();
                }
              },
              child: const Icon(LucideIcons.plus),
            )
          : null,
      body: Column(
        children: [
          ListHeader(
            count: cases == null ? 'Support cases' : countLabel(cases.length, 'case'),
            attention: open == 0 ? null : '$open not resolved',
            searchHint: 'Search subject, customer or case number',
            onSearch: (q) => setState(() => _query = q),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(supportCasesProvider.notifier).refresh(),
              child: async.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorRetry.list(
                  message: e.toString(),
                  onRetry: () => ref.read(supportCasesProvider.notifier).refresh(),
                ),
                data: (cases) {
                  if (cases.isEmpty) {
                    return EmptyState.list(
                      icon: LucideIcons.lifeBuoy,
                      title: 'No support cases',
                      subtitle: 'Log a case to track a customer issue.',
                    );
                  }
                  final filtered = cases.where(_matches).toList();
                  return Column(
                    children: [
                      FilterChipBar<_CaseFilter>(
                        values: _CaseFilter.values,
                        selected: _filter,
                        labelFor: (f) => f.label,
                        countFor: (f) => cases.where(f.matches).length,
                        onSelected: (f) => setState(() => _filter = f),
                      ),
                      Expanded(
                        child: filtered.isEmpty
                            ? ListNote(
                                text: _query.isNotEmpty
                                    ? 'No cases match "$_query"'
                                    : 'No ${_filter.label.toLowerCase()} cases',
                              )
                            : ListView.separated(
                                padding: kListPaddingFab,
                                itemCount: filtered.length + 1,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, i) => i == filtered.length
                                    ? const ListEnd()
                                    : _CaseCard(supportCase: filtered[i], showFranchise: showFranchise),
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaseCard extends ConsumerWidget {
  const _CaseCard({required this.supportCase, required this.showFranchise});
  final SupportCase supportCase;
  final bool showFranchise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = supportCase;
    final resolved = c.status == SupportCaseStatus.resolved;
    final unassigned = (c.assignedToName ?? '').isEmpty;
    return RecordCard(
      title: c.subject,
      subtitle: [
        c.caseNumber,
        if (showFranchise && (c.franchiseName ?? '').isNotEmpty) c.franchiseName!,
      ].join(' · '),
      status: supportStage(c.status),
      onTap: () async {
        final changed = await Navigator.of(context, rootNavigator: true).push<bool>(
          MaterialPageRoute(builder: (_) => SupportCaseDetailScreen(caseId: c.id)),
        );
        if (changed == true) {
          ref.read(supportCasesProvider.notifier).refresh();
        }
      },
      facts: [
        Fact('Customer', c.customerLabel.isEmpty ? '—' : c.customerLabel, flex: 13),
        Fact('Assigned to', unassigned ? 'Unassigned' : c.assignedToName!, hot: unassigned && !resolved, flex: 12),
        Fact('Opened', formatShortDate(c.createdAt), flex: 8),
      ],
      footLeft: resolved ? c.resolutionNote : c.details,
    );
  }
}
