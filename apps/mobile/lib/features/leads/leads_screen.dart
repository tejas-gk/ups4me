import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/stages.dart';
import '../../common/ui.dart';
import '../../data/models/lead.dart';
import 'lead_form_screen.dart';

/// Whether a lead's follow-up is due/overdue (active lead, date on/before today).
bool leadFollowUpDue(Lead l) {
  final d = l.nextFollowUp;
  if (d == null || l.status == LeadStatus.won || l.status == LeadStatus.lost) return false;
  final today = DateTime.now();
  return !d.isAfter(DateTime(today.year, today.month, today.day, 23, 59, 59));
}

/// Quick status filters for the leads list.
enum LeadFilter {
  all('All'),
  active('Active'),
  due('Due'),
  won('Won'),
  lost('Lost');

  const LeadFilter(this.label);
  final String label;

  bool matches(Lead l) {
    switch (this) {
      case LeadFilter.all:
        return true;
      case LeadFilter.won:
        return l.status == LeadStatus.won;
      case LeadFilter.lost:
        return l.status == LeadStatus.lost;
      case LeadFilter.active:
        return l.status != LeadStatus.won && l.status != LeadStatus.lost;
      case LeadFilter.due:
        return leadFollowUpDue(l);
    }
  }
}

/// The Leads tab: the sales funnel (SOW §2).
class LeadsScreen extends ConsumerStatefulWidget {
  const LeadsScreen({super.key});

  @override
  ConsumerState<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends ConsumerState<LeadsScreen> {
  LeadFilter _filter = LeadFilter.all;
  String _query = '';

  bool _matches(Lead l) =>
      _filter.matches(l) &&
      matchesQuery(_query, [l.customerName, l.leadNumber, l.phone, l.city, l.taluk]);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(leadsProvider);
    final leads = async.value;
    final due = leads?.where(leadFollowUpDue).length ?? 0;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: 'New lead',
        onPressed: () async {
          await Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(builder: (_) => const LeadFormScreen()),
          );
        },
        child: const Icon(LucideIcons.plus),
      ),
      body: Column(
        children: [
          ListHeader(
            count: leads == null ? 'Your sales funnel' : countLabel(leads.length, 'lead'),
            attention: due == 0 ? null : '$due follow-up${due == 1 ? '' : 's'} due',
            searchHint: 'Search name, phone or LD number',
            onSearch: (q) => setState(() => _query = q),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(leadsProvider.notifier).refresh(),
              child: async.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorRetry.list(
                  message: e.toString(),
                  onRetry: () => ref.read(leadsProvider.notifier).refresh(),
                ),
                data: (leads) {
                  if (leads.isEmpty) {
                    return EmptyState.list(
                      icon: LucideIcons.target,
                      title: 'No leads yet',
                      subtitle: 'Tap + to add an inquiry.',
                    );
                  }
                  final filtered = leads.where(_matches).toList();
                  return Column(
                    children: [
                      FilterChipBar<LeadFilter>(
                        values: LeadFilter.values,
                        selected: _filter,
                        labelFor: (f) => f.label,
                        countFor: (f) => leads.where(f.matches).length,
                        onSelected: (f) => setState(() => _filter = f),
                      ),
                      Expanded(
                        child: filtered.isEmpty
                            ? ListNote(
                                text: _query.isNotEmpty
                                    ? 'No leads match "$_query"'
                                    : 'No ${_filter.label.toLowerCase()} leads',
                              )
                            : ListView.separated(
                                padding: kListPaddingFab,
                                itemCount: filtered.length + 1,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, i) => i == filtered.length
                                    ? const ListEnd()
                                    : _LeadCard(lead: filtered[i]),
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

class _LeadCard extends StatelessWidget {
  const _LeadCard({required this.lead});
  final Lead lead;

  @override
  Widget build(BuildContext context) {
    final closed = lead.status == LeadStatus.won || lead.status == LeadStatus.lost;
    final follow = lead.nextFollowUp;
    return RecordCard(
      title: lead.customerName,
      subtitle: lead.leadNumber,
      status: leadStage(lead.status),
      onTap: () => context.push('/leads/${lead.id}'),
      facts: [
        Fact('Phone', (lead.phone ?? '').isEmpty ? '—' : lead.phone!, flex: 13),
        Fact('Location', lead.locationLabel ?? '—', flex: 11),
        Fact('Type', lead.applicationType?.label ?? '—', flex: 8),
      ],
      footLeft: lead.assignedToName ?? 'Unassigned',
      footRight: closed || follow == null ? null : 'Follow-up ${formatDue(follow)}',
      footHot: leadFollowUpDue(lead),
    );
  }
}
