import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/stages.dart';
import '../../common/ui.dart';
import '../../data/models/service_request.dart';
import 'service_create_screen.dart';

/// Quick status filters for the service list.
enum ServiceFilter {
  all('All'),
  open('Open'),
  active('Active'),
  done('Closed');

  const ServiceFilter(this.label);
  final String label;

  bool matches(ServiceRequest r) {
    switch (this) {
      case ServiceFilter.all:
        return true;
      case ServiceFilter.open:
        return r.status == ServiceStatus.open;
      case ServiceFilter.done:
        return r.status == ServiceStatus.closed || r.status == ServiceStatus.cancelled;
      case ServiceFilter.active:
        return r.status != ServiceStatus.open &&
            r.status != ServiceStatus.closed &&
            r.status != ServiceStatus.cancelled;
    }
  }
}

/// An open request nobody has been sent to yet.
bool _unassigned(ServiceRequest r) => r.status == ServiceStatus.open && r.technician == null;

/// The Service tab: post-sale service / support tickets (SOW §22).
class ServiceScreen extends ConsumerStatefulWidget {
  const ServiceScreen({super.key});

  @override
  ConsumerState<ServiceScreen> createState() => _ServiceScreenState();
}

class _ServiceScreenState extends ConsumerState<ServiceScreen> {
  ServiceFilter _filter = ServiceFilter.all;
  String _query = '';

  bool _matches(ServiceRequest r) =>
      _filter.matches(r) &&
      matchesQuery(_query, [
        r.customer.name,
        r.serviceNumber,
        r.complaint,
        r.contactPhone,
        r.technician?.fullName,
      ]);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(servicesProvider);
    final items = async.value;
    // Support raises tickets; technicians only work their assigned visits.
    final role = ref.watch(sessionProvider).value?.role;
    final isSupport = role?.isSupport ?? false;
    final isManager = role?.isServiceManager ?? false;
    final unassigned = items?.where(_unassigned).length ?? 0;
    final active = items?.where(ServiceFilter.active.matches).length ?? 0;
    return Scaffold(
      floatingActionButton: isSupport
          ? FloatingActionButton(
              heroTag: null,
              tooltip: 'New request',
              onPressed: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(builder: (_) => const ServiceCreateScreen()),
              ),
              child: const Icon(LucideIcons.plus),
            )
          : isManager
              ? FloatingActionButton(
                  heroTag: null,
                  tooltip: 'Review queue',
                  onPressed: () => context.push('/services/inbox'),
                  child: const Icon(LucideIcons.inbox),
                )
              : null,
      body: Column(
        children: [
          ListHeader(
            count: items == null ? 'Service requests' : countLabel(items.length, 'request'),
            attention: isSupport || isManager
                ? (unassigned == 0 ? null : '$unassigned waiting for a technician')
                : (active == 0 ? null : '$active in progress'),
            searchHint: 'Search customer, SR number or issue',
            onSearch: (q) => setState(() => _query = q),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(servicesProvider.notifier).refresh(),
              child: async.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorRetry.list(
                  message: e.toString(),
                  onRetry: () => ref.read(servicesProvider.notifier).refresh(),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return EmptyState.list(
                      icon: LucideIcons.wrench,
                      title: 'No service requests',
                      subtitle: isSupport
                          ? 'Tap + to log a service ticket.'
                          : 'Service visits assigned to you appear here.',
                    );
                  }
                  final filtered = items.where(_matches).toList();
                  return Column(
                    children: [
                      FilterChipBar<ServiceFilter>(
                        values: ServiceFilter.values,
                        selected: _filter,
                        labelFor: (f) => f.label,
                        countFor: (f) => items.where(f.matches).length,
                        onSelected: (f) => setState(() => _filter = f),
                      ),
                      Expanded(
                        child: filtered.isEmpty
                            ? ListNote(
                                text: _query.isNotEmpty
                                    ? 'No requests match "$_query"'
                                    : 'No ${_filter.label.toLowerCase()} requests',
                              )
                            : ListView.separated(
                                padding: kListPaddingFab,
                                itemCount: filtered.length + 1,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, i) => i == filtered.length
                                    ? const ListEnd()
                                    : _ServiceCard(request: filtered[i]),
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

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.request});
  final ServiceRequest request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final finished = r.status == ServiceStatus.closed || r.status == ServiceStatus.cancelled;
    final cover = switch (r.coverageType) {
      'warranty' => 'Warranty',
      'amc' => 'AMC',
      _ => 'Chargeable',
    };
    return RecordCard(
      title: r.customer.name,
      subtitle: '${r.serviceNumber} · ${r.priority.label} priority',
      status: serviceStage(r.status),
      onTap: () => context.push('/services/${r.id}'),
      facts: [
        Fact('Type', r.serviceType.label, flex: 11),
        Fact(
          'Technician',
          r.technician?.fullName ?? 'None',
          hot: r.technician == null && !finished,
          flex: 12,
        ),
        Fact('Cover', cover, flex: 9),
      ],
      footLeft: r.complaint,
      footRight: finished
          ? (r.invoiceNumber ?? '')
          : r.scheduledAt != null
              ? 'Visit ${formatShortDateTime(r.scheduledAt)}'
              : r.priority == ServicePriority.urgent
                  ? 'Urgent'
                  : null,
      footHot: !finished && r.scheduledAt == null && r.priority == ServicePriority.urgent,
    );
  }
}
