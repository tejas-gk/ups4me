import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/stages.dart';
import '../../common/ui.dart';
import '../../data/models/purchase_order.dart';
import 'po_create_screen.dart';

enum PoFilter {
  all('All'),
  pending('To approve'),
  active('In progress'),
  received('Received');

  const PoFilter(this.label);
  final String label;

  bool matches(PurchaseOrder p) {
    switch (this) {
      case PoFilter.all:
        return true;
      case PoFilter.pending:
        return p.status == PurchaseOrderStatus.requested;
      case PoFilter.received:
        return p.status == PurchaseOrderStatus.received;
      case PoFilter.active:
        return p.status == PurchaseOrderStatus.approved || p.status.isObtainable;
    }
  }
}

/// The Procurement tab: purchase orders (SOW §12).
class ProcurementScreen extends ConsumerStatefulWidget {
  const ProcurementScreen({super.key});

  @override
  ConsumerState<ProcurementScreen> createState() => _ProcurementScreenState();
}

class _ProcurementScreenState extends ConsumerState<ProcurementScreen> {
  PoFilter _filter = PoFilter.all;
  String _query = '';

  bool _search(PurchaseOrder p) => matchesQuery(_query, [
        p.poNumber,
        p.vendor?.name,
        p.assignedExecutiveName,
        ...p.lines.map((l) => l.description),
      ]);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(purchaseOrdersProvider);
    final session = ref.watch(sessionProvider).value;
    final role = session?.role;
    final me = session?.id;
    // The mobile warehouse executive only obtains POs assigned to them. Raising a
    // PO needs procurement:raise, which only the warehouse manager holds.
    final isExec = role?.isWarehouseExecutive ?? false;
    final canRaise = role?.isWarehouseManager ?? false;
    // Executives see only the POs assigned to them to obtain (ordered or part received).
    List<PurchaseOrder> mine(List<PurchaseOrder> all) => isExec
        ? all
            .where((p) =>
                p.status.isObtainable &&
                p.assignedExecutiveId != null &&
                p.assignedExecutiveId == me)
            .toList()
        : all;
    final items = async.value == null ? null : mine(async.value!);
    final attention = items == null
        ? 0
        : isExec
            ? items.length
            : items.where(PoFilter.pending.matches).length;
    return Scaffold(
      floatingActionButton: canRaise
          ? FloatingActionButton(
              heroTag: null,
              tooltip: 'New order',
              onPressed: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(builder: (_) => const PoCreateScreen()),
              ),
              child: const Icon(LucideIcons.plus),
            )
          : null,
      body: Column(
        children: [
          ListHeader(
            count: items == null ? 'Purchase orders' : countLabel(items.length, 'purchase order'),
            attention: attention == 0 ? null : (isExec ? '$attention to obtain' : '$attention to approve'),
            searchHint: 'Search PO number, vendor or product',
            onSearch: (q) => setState(() => _query = q),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(purchaseOrdersProvider.notifier).refresh(),
              child: async.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorRetry.list(
                  message: e.toString(),
                  onRetry: () => ref.read(purchaseOrdersProvider.notifier).refresh(),
                ),
                data: (all) {
                  final items = mine(all);
                  if (items.isEmpty) {
                    return EmptyState.list(
                      icon: LucideIcons.shoppingCart,
                      title: 'No purchase orders',
                      subtitle: isExec
                          ? 'Orders assigned to you to obtain appear here.'
                          : 'Tap + to restock a franchise.',
                    );
                  }
                  Widget list(List<PurchaseOrder> rows, String empty) => rows.isEmpty
                      ? ListNote(text: _query.isNotEmpty ? 'No orders match "$_query"' : empty)
                      : ListView.separated(
                          padding: kListPaddingFab,
                          itemCount: rows.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, i) =>
                              i == rows.length ? const ListEnd() : _PoCard(po: rows[i]),
                        );
                  // Executives get a flat list of their assigned work (ordered /
                  // part received) — the status tabs only add noise there.
                  if (isExec) return list(items.where(_search).toList(), 'Nothing to obtain');
                  final filtered = items.where((p) => _filter.matches(p) && _search(p)).toList();
                  return Column(
                    children: [
                      FilterChipBar<PoFilter>(
                        values: PoFilter.values,
                        selected: _filter,
                        labelFor: (f) => f.label,
                        countFor: (f) => items.where(f.matches).length,
                        onSelected: (f) => setState(() => _filter = f),
                      ),
                      Expanded(child: list(filtered, 'No ${_filter.label.toLowerCase()} orders')),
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

class _PoCard extends StatelessWidget {
  const _PoCard({required this.po});
  final PurchaseOrder po;

  @override
  Widget build(BuildContext context) {
    final units = po.lines.fold<int>(0, (s, l) => s + l.quantity);
    return RecordCard(
      title: po.poNumber,
      subtitle: [
        if (po.vendor != null) po.vendor!.name,
        if (po.createdAt != null) formatShortDate(po.createdAt),
      ].join(' · '),
      status: purchaseStage(po.status),
      onTap: () => context.push('/procurement/${po.id}'),
      facts: [
        Fact('Total', formatMoney(po.totalAmount), strong: true, flex: 13),
        Fact('Items', '${po.lines.length}', flex: 7),
        Fact('Units',
            po.status == PurchaseOrderStatus.partiallyReceived ? '${po.receivedUnits}/$units' : '$units',
            flex: 7),
      ],
      footLeft: po.lines.map((l) => l.description).join(', '),
      footRight: po.assignedExecutiveName,
    );
  }
}
