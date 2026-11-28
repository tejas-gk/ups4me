import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/stages.dart';
import '../../common/ui.dart';
import '../../data/models/installation_job.dart';

String slotLabel(InstallationJob j) {
  if (j.slotStart == null) return 'No time slot set';
  return DateFormat('EEE d MMM · h:mm a').format(j.slotStart!.toLocal());
}

/// Quick status filters shown as chips on the Jobs tab.
enum JobFilter {
  all('All'),
  assigned('Assigned'),
  inProgress('In progress'),
  completed('Completed');

  const JobFilter(this.label);
  final String label;

  bool matches(InstallationJob j) {
    switch (this) {
      case JobFilter.all:
        return true;
      case JobFilter.assigned:
        return j.status == JobStatus.assigned;
      case JobFilter.inProgress:
        return const {
          JobStatus.siteVerified,
          JobStatus.inProgress,
          JobStatus.reportSubmitted,
          JobStatus.onHold,
        }.contains(j.status);
      case JobFilter.completed:
        return j.status == JobStatus.completed;
    }
  }
}

/// A job booked for today that isn't finished yet.
bool _today(InstallationJob j) {
  final t = j.slotStart?.toLocal();
  if (t == null || j.status == JobStatus.completed || j.status == JobStatus.cancelled) return false;
  final now = DateTime.now();
  return t.year == now.year && t.month == now.month && t.day == now.day;
}

/// The Jobs tab: a technician's assigned installation jobs.
class JobsScreen extends ConsumerStatefulWidget {
  const JobsScreen({super.key});

  @override
  ConsumerState<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends ConsumerState<JobsScreen> {
  JobFilter _filter = JobFilter.all;
  String _query = '';

  bool _matches(InstallationJob j) =>
      _filter.matches(j) &&
      matchesQuery(_query, [j.customer.name, j.productName, j.effectiveSiteAddress, j.invoiceNumber]);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(jobsProvider);
    final jobs = async.value;
    final today = jobs?.where(_today).length ?? 0;
    return Column(
      children: [
        ListHeader(
          count: jobs == null ? 'Installation jobs' : countLabel(jobs.length, 'job'),
          attention: today == 0 ? null : '$today today',
          searchHint: 'Search customer, product or site',
          onSearch: (q) => setState(() => _query = q),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref.read(jobsProvider.notifier).refresh(),
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorRetry.list(
                message: e.toString(),
                onRetry: () => ref.read(jobsProvider.notifier).refresh(),
              ),
              data: (jobs) {
                if (jobs.isEmpty) {
                  return EmptyState.list(
                    icon: LucideIcons.hardHat,
                    title: 'No jobs assigned',
                    subtitle: 'Assigned installations will appear here.',
                  );
                }
                final filtered = jobs.where(_matches).toList();
                return Column(
                  children: [
                    FilterChipBar<JobFilter>(
                      values: JobFilter.values,
                      selected: _filter,
                      labelFor: (f) => f.label,
                      countFor: (f) => jobs.where(f.matches).length,
                      onSelected: (f) => setState(() => _filter = f),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? ListNote(
                              text: _query.isNotEmpty
                                  ? 'No jobs match "$_query"'
                                  : 'No ${_filter.label.toLowerCase()} jobs',
                            )
                          : ListView.separated(
                              padding: kListPadding,
                              itemCount: filtered.length + 1,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (context, i) => i == filtered.length
                                  ? const ListEnd()
                                  : _JobCard(job: filtered[i]),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job});
  final InstallationJob job;

  @override
  Widget build(BuildContext context) {
    final j = job;
    final finished = j.status == JobStatus.completed || j.status == JobStatus.cancelled;
    return RecordCard(
      title: j.customer.name,
      subtitle: (j.productName ?? '').isNotEmpty ? j.productName : 'Installation',
      status: jobStage(j.status),
      onTap: () => context.push('/jobs/${j.id}'),
      facts: [
        Fact(
          'Slot',
          j.slotStart == null ? 'Not set' : formatShortDateTime(j.slotStart),
          hot: j.slotStart == null && !finished,
          flex: 14,
        ),
        Fact('Site', (j.effectiveSiteAddress ?? '').isEmpty ? '—' : j.effectiveSiteAddress!, flex: 12),
        Fact('Checks', j.checklistTotal == 0 ? '—' : '${j.checklistDone}/${j.checklistTotal}', flex: 7),
      ],
      footLeft: (j.customer.phone ?? '').isNotEmpty ? j.customer.phone : null,
      footRight: j.invoiceNumber,
    );
  }
}
