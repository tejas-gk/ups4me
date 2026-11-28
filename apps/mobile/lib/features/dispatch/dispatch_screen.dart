import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/stages.dart';
import '../../common/ui.dart';
import '../../data/models/dispatch_order.dart';
import '../../data/models/role.dart';
import 'dispatch_create_screen.dart';
import 'dispatch_detail_screen.dart';

/// Stock dispatch hub — HO warehouse fulfils/ships; franchisee requests/receives.
class DispatchScreen extends ConsumerStatefulWidget {
  const DispatchScreen({super.key, this.embedded = false});

  /// When true the screen omits its own AppBar — the nav shell supplies one
  /// (used when Dispatch is a bottom-nav branch for the supply executives).
  final bool embedded;

  @override
  ConsumerState<DispatchScreen> createState() => _DispatchScreenState();
}

class _DispatchScreenState extends ConsumerState<DispatchScreen> {
  String _status = '';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    final role = session?.role;
    final me = session?.id;
    final isWarehouseExec = role?.isWarehouseExecutive ?? false;
    final isFranchiseExec = role?.isFranchiseExecutive ?? false;
    final isExec = isWarehouseExec || isFranchiseExec;
    final isWarehouse = role == Role.admin || (role?.isWarehouse ?? false);
    final async = ref.watch(dispatchListProvider(_status));

    final tabs = isWarehouseExec
        ? const [('', 'All'), ('approved', 'To ship'), ('dispatched', 'In transit'), ('received', 'Received')]
        : isFranchiseExec
            ? const [('', 'All'), ('dispatched', 'Incoming'), ('received', 'Received')]
            : isWarehouse
                ? const [('', 'All'), ('requested', 'Requests'), ('approved', 'Approved'), ('dispatched', 'In transit'), ('received', 'Received')]
                : const [('', 'All'), ('dispatched', 'Incoming'), ('requested', 'Requested'), ('approved', 'Approved'), ('received', 'Received')];

    // Executives see only the dispatches assigned to them — the warehouse
    // executive ships (assigned_executive_id), the franchise executive receives
    // (receive_executive_id).
    List<DispatchOrder> mine(List<DispatchOrder> all) => isWarehouseExec
        ? all.where((o) => o.assignedExecutiveId != null && o.assignedExecutiveId == me).toList()
        : isFranchiseExec
            ? all.where((o) => o.receiveExecutiveId != null && o.receiveExecutiveId == me).toList()
            : all;
    final list = async.value == null ? null : mine(async.value!);
    final waiting = list == null
        ? 0
        : list
            .where((o) => isFranchiseExec
                ? o.status == DispatchStatus.dispatched
                : isWarehouseExec
                    ? o.status == DispatchStatus.approved
                    : o.status == DispatchStatus.requested)
            .length;
    final waitingLabel = isFranchiseExec
        ? 'to receive'
        : isWarehouseExec
            ? 'to ship'
            : 'to review';

    return Scaffold(
      appBar: widget.embedded
          ? null
          : HeroAppBar(title: Text(isWarehouse ? 'Dispatch' : 'Stock transfers'), lip: false),
      // Executives only act on records assigned to them — creating/assigning a
      // dispatch is a manager (web) action, so they don't get the create FAB.
      floatingActionButton: isExec
          ? null
          : FloatingActionButton(
              heroTag: null,
              tooltip: isWarehouse ? 'Send stock' : 'Request stock',
              onPressed: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
                builder: (_) => DispatchCreateScreen(warehouse: isWarehouse),
              )),
              child: Icon(isWarehouse ? LucideIcons.send : LucideIcons.plus),
            ),
      body: Column(
        children: [
          ListHeader(
            count: list == null ? 'Stock transfers' : countLabel(list.length, 'dispatch', 'dispatches'),
            attention: waiting == 0 ? null : '$waiting $waitingLabel',
            searchHint: 'Search dispatch number or product',
            onSearch: (q) => setState(() => _query = q),
          ),
          FilterChipBar<(String, String)>(
            values: tabs,
            selected: tabs.firstWhere((t) => t.$1 == _status, orElse: () => tabs.first),
            labelFor: (t) => t.$2,
            onSelected: (t) => setState(() => _status = t.$1),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => ref.invalidate(dispatchListProvider(_status)),
              child: async.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorRetry.list(
                  message: 'Could not load dispatches',
                  onRetry: () => ref.invalidate(dispatchListProvider(_status)),
                ),
                data: (all) {
                  final list = mine(all)
                      .where((o) => matchesQuery(_query, [
                            o.dispatchNumber,
                            o.courierName,
                            o.transportNumber,
                            ...o.lines.map((l) => l.productName),
                          ]))
                      .toList();
                  if (list.isEmpty) {
                    if (_query.isNotEmpty) return ListNote(text: 'No dispatches match "$_query"');
                    return EmptyState.list(
                      icon: LucideIcons.truck,
                      title: isExec ? 'Nothing assigned to you' : 'No dispatches here',
                    );
                  }
                  return ListView.separated(
                    padding: kListPaddingFab,
                    itemCount: list.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) =>
                        i == list.length ? const ListEnd() : _DispatchCard(order: list[i]),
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

class _DispatchCard extends StatelessWidget {
  const _DispatchCard({required this.order});
  final DispatchOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final qty = o.lines.fold<int>(0, (s, l) => s + l.requestedQty);
    final products = o.lines.map((l) => l.productName).join(', ');
    final carrier = (o.courierName ?? '').isNotEmpty
        ? o.courierName!
        : (o.transporterName ?? '').isNotEmpty
            ? o.transporterName!
            : '—';
    final when = o.receivedAt ?? o.dispatchedAt ?? o.createdAt;
    return RecordCard(
      title: o.dispatchNumber,
      subtitle: products.isEmpty ? null : products,
      status: dispatchStage(o.status),
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => DispatchDetailScreen(dispatchId: o.id)),
      ),
      facts: [
        Fact('Units', '$qty', strong: true, flex: 7),
        Fact('Carrier', carrier, flex: 12),
        Fact(
          o.receivedAt != null
              ? 'Received'
              : o.dispatchedAt != null
                  ? 'Shipped'
                  : 'Raised',
          formatShortDate(when),
          flex: 10,
        ),
      ],
      footLeft: o.status == DispatchStatus.received
          ? (o.receivedBy != null ? 'Received by ${o.receivedBy}' : null)
          : (o.assignedExecutiveName ?? o.receiveExecutiveName),
      footRight: (o.transportNumber ?? '').isEmpty ? null : o.transportNumber,
    );
  }
}
