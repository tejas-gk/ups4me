import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/stages.dart';
import '../../common/ui.dart';
import '../../data/models/order.dart';

/// Quick filters for the orders list (the post-sale pipeline, SOW §3/§8).
enum OrderFilter {
  all('All'),
  toDispatch('To dispatch'),
  toInstall('To install'),
  unpaid('Unpaid'),
  delivered('Delivered');

  const OrderFilter(this.label);
  final String label;

  bool matches(Order o) {
    switch (this) {
      case OrderFilter.all:
        return true;
      case OrderFilter.toDispatch:
        return o.dispatchStatus == DispatchStatus.pending ||
            o.dispatchStatus == DispatchStatus.dispatched ||
            o.dispatchStatus == DispatchStatus.inTransit;
      case OrderFilter.toInstall:
        return o.installationStatus == InstallStatus.pending ||
            o.installationStatus == InstallStatus.scheduled;
      case OrderFilter.unpaid:
        return o.paymentStatus != PaymentStatus.paid;
      case OrderFilter.delivered:
        return o.dispatchStatus == DispatchStatus.delivered;
    }
  }
}

/// The Orders tab/screen — the central post-sale record (SOW §3). Reached from
/// the dashboard "Orders" card; open any order to run its stages.
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key, this.embedded = false});

  /// When true the screen omits its own AppBar — the nav shell supplies one
  /// (used when Orders is a bottom-nav branch, e.g. the logistics executive).
  final bool embedded;

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  OrderFilter _filter = OrderFilter.all;
  String _query = '';

  bool _matches(Order o) =>
      _filter.matches(o) &&
      matchesQuery(_query, [o.customerName, o.orderNumber, o.courierName, o.transportNumber]);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(ordersProvider);
    // The logistics executive only sees the orders assigned to them for delivery.
    final user = ref.watch(sessionProvider).value;
    final isLogistics = user?.role.isLogisticsExecutive ?? false;
    List<Order> mine(List<Order> all) => isLogistics
        ? all.where((o) => o.assignedLogisticsExecutiveId == user?.id).toList()
        : all;
    final orders = async.value == null ? null : mine(async.value!);
    final toDispatch = orders?.where(OrderFilter.toDispatch.matches).length ?? 0;
    final escalated = orders?.where((o) => o.escalated && o.dispatchStatus != DispatchStatus.delivered).length ?? 0;
    return Scaffold(
      appBar: widget.embedded ? null : HeroAppBar(title: const Text('Orders'), lip: false),
      body: Column(
        children: [
          ListHeader(
            count: orders == null ? 'Orders' : countLabel(orders.length, 'order'),
            attention: escalated > 0
                ? '$escalated escalated'
                : toDispatch == 0
                    ? null
                    : '$toDispatch to dispatch',
            searchHint: 'Search customer or order number',
            onSearch: (q) => setState(() => _query = q),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(ordersProvider.notifier).refresh(),
              child: async.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorRetry.list(
                  message: e.toString(),
                  onRetry: () => ref.read(ordersProvider.notifier).refresh(),
                ),
                data: (all) {
                  final orders = mine(all);
                  if (orders.isEmpty) {
                    return EmptyState.list(
                      icon: LucideIcons.shoppingCart,
                      title: isLogistics ? 'No deliveries assigned' : 'No orders yet',
                      subtitle: isLogistics
                          ? 'Orders assigned to you for delivery will appear here.'
                          : 'Convert an approved quotation to create one.',
                    );
                  }
                  final filtered = orders.where(_matches).toList();
                  return Column(
                    children: [
                      FilterChipBar<OrderFilter>(
                        values: OrderFilter.values,
                        selected: _filter,
                        labelFor: (f) => f.label,
                        countFor: (f) => orders.where(f.matches).length,
                        onSelected: (f) => setState(() => _filter = f),
                      ),
                      Expanded(
                        child: filtered.isEmpty
                            ? ListNote(
                                text: _query.isNotEmpty
                                    ? 'No orders match "$_query"'
                                    : 'No ${_filter.label.toLowerCase()} orders',
                              )
                            : ListView.separated(
                                padding: kListPadding,
                                itemCount: filtered.length + 1,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, i) => i == filtered.length
                                    ? const ListEnd()
                                    : _OrderCard(order: filtered[i]),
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

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final due = (o.totalAmount - o.amountPaid).clamp(0, double.infinity);
    final delivery = switch (o.deliveryType) {
      'self' => 'Self pickup',
      'third_party' => (o.courierName ?? '').isNotEmpty ? o.courierName! : 'Courier',
      'company_dispatched' => (o.transporterName ?? '').isNotEmpty ? o.transporterName! : 'Company',
      _ => 'Not set',
    };
    return RecordCard(
      title: o.customerName,
      subtitle: [o.orderNumber, if (o.createdAt != null) formatShortDate(o.createdAt)].join(' · '),
      status: orderStage(o),
      onTap: () async {
        await context.push('/orders/${o.id}');
      },
      facts: [
        Fact('Total', formatMoney(o.totalAmount), strong: true, flex: 12),
        Fact('Delivery', delivery, flex: 11),
        Fact('Install', o.installationStatus.label, flex: 11),
      ],
      footLeft: o.escalated && o.dispatchStatus != DispatchStatus.delivered
          ? 'Escalated'
          : (o.assignedLogisticsExecutiveName ?? o.handledBy ?? o.ownerName),
      footRight: due <= 0 ? 'Paid in full' : 'Due ${formatMoney(due)}',
      footHot: due > 0 && o.dispatchStatus == DispatchStatus.delivered,
    );
  }
}
