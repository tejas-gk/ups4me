import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/amc.dart';
import '../../data/models/role.dart';
import 'amc_form_screen.dart';

/// Quick filters for the AMC list.
enum AmcFilter {
  active('Active'),
  expiring('Expiring'),
  expired('Expired'),
  all('All');

  const AmcFilter(this.label);
  final String label;
}

/// The AMC tab — annual maintenance contracts (SOW §9).
class AmcScreen extends ConsumerStatefulWidget {
  const AmcScreen({super.key});

  @override
  ConsumerState<AmcScreen> createState() => _AmcScreenState();
}

class _AmcScreenState extends ConsumerState<AmcScreen> {
  AmcFilter _filter = AmcFilter.active;

  bool _matches(AmcFilter f, AmcContract c) {
    switch (f) {
      case AmcFilter.active:
        return c.status == AmcStatus.active;
      case AmcFilter.expiring:
        return c.isExpiringSoon;
      case AmcFilter.expired:
        return c.status == AmcStatus.expired;
      case AmcFilter.all:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(amcContractsProvider);
    final user = ref.watch(sessionProvider).value;
    final canManage = user != null && amcCanManage(user.role);
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(heroTag: null, 
              onPressed: () async {
                await Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(builder: (_) => const AmcFormScreen()),
                );
                ref.read(amcContractsProvider.notifier).refresh();
                ref.invalidate(amcSummaryProvider);
              },
              icon: const Icon(LucideIcons.plus, size: 18),
              label: const Text('New AMC'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.read(amcContractsProvider.notifier).refresh(),
        child: async.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorRetry.list(
              message: e.toString(),
              onRetry: () => ref.read(amcContractsProvider.notifier).refresh()),
          data: (contracts) {
            final filtered = contracts.where((c) => _matches(_filter, c)).toList();
            return Column(
              children: [
                FilterChipBar<AmcFilter>(
                  values: AmcFilter.values,
                  selected: _filter,
                  labelFor: (f) => f.label,
                  countFor: (f) => contracts.where((c) => _matches(f, c)).length,
                  onSelected: (f) => setState(() => _filter = f),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text('No ${_filter.label.toLowerCase()} contracts',
                              style: TextStyle(color: mutedColor(context))))
                      : ListView.separated(
                          padding: kListPaddingFab,
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, i) => _AmcCard(contract: filtered[i]),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Roles that hold `amc:manage` (mirrors the backend grants) — used to gate the
/// create/renew/cancel actions in the UI.
bool amcCanManage(Role role) =>
    role == Role.admin ||
    role == Role.hoExecutive ||
    role.isFranchisee ||
    role == Role.salesExecutive ||
    role == Role.customerSupport;

class _AmcCard extends StatelessWidget {
  const _AmcCard({required this.contract});
  final AmcContract contract;

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: () => context.push('/amc/${contract.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(contract.customerName ?? contract.contractNumber,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              const SizedBox(width: 8),
              StatusPill(label: contract.status.label, tone: contract.status.tone),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(LucideIcons.shieldCheck, size: 14, color: muted),
              const SizedBox(width: 6),
              Text('${contract.contractNumber} · ${contract.planLabel}',
                  style: TextStyle(fontSize: 12.5, color: muted)),
            ],
          ),
          if (contract.endDate != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(LucideIcons.calendarClock,
                    size: 14, color: contract.isExpiringSoon ? const Color(0xFF8A5000) : muted),
                const SizedBox(width: 6),
                Text('Expires ${formatDate(contract.endDate)}',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: contract.isExpiringSoon ? const Color(0xFF8A5000) : muted)),
                if (contract.isExpiringSoon) ...[
                  const SizedBox(width: 8),
                  const StatusPill(label: 'Renewal due', tone: StatusTone.warning),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
