import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/dispatch_order.dart';
import '../../data/models/role.dart';
import '../invoices/pdf_open.dart';
import '../orders/order_detail_screen.dart' show showLinkDialog;
import 'dispatch_fulfill_screen.dart';
import 'dispatch_serials_screen.dart';
import 'dispatch_products_summary.dart';
import 'dispatch_ship_screen.dart';

class DispatchDetailScreen extends ConsumerStatefulWidget {
  const DispatchDetailScreen({super.key, required this.dispatchId});
  final String dispatchId;

  @override
  ConsumerState<DispatchDetailScreen> createState() => _DispatchDetailScreenState();
}

class _DispatchDetailScreenState extends ConsumerState<DispatchDetailScreen> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  void _refresh() {
    ref.invalidate(dispatchProvider(widget.dispatchId));
    ref.invalidate(dispatchListProvider(''));
    ref.invalidate(inventoryItemsProvider(''));
  }

  Future<void> _run(Future<void> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      _refresh();
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(dispatchProvider(widget.dispatchId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Dispatch'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(message: e.toString(), onRetry: _refresh),
        data: (o) => _content(o),
      ),
    );
  }

  Widget _content(DispatchOrder o) {
    return ListView(
      padding: kListPadding.copyWith(top: 0),
      children: [
        DetailHero(
          title: o.dispatchNumber,
          status: o.status.label,
          tone: o.status.tone,
        ),
        const SizedBox(height: 6),
        AppCard(
          child: Column(children: [
            if (o.courierName != null)
              DetailRow(icon: LucideIcons.truck, label: 'Courier', value: o.courierName!),
            if (o.transportNumber != null)
              DetailRow(icon: LucideIcons.hash, label: 'Transport #', value: o.transportNumber!),
            if (o.dispatchedAt != null)
              DetailRow(icon: LucideIcons.send, label: 'Dispatched', value: formatDateTime(o.dispatchedAt)),
            if (o.receivedBy != null)
              DetailRow(icon: LucideIcons.userCheck, label: 'Received by', value: o.receivedBy!),
            DetailRow(icon: LucideIcons.package, label: 'Products', value: '${o.lines.length}', last: true),
          ]),
        ),
        const SizedBox(height: 14),
        Text('Items', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        AppCard(
          child: Column(children: [
            for (var i = 0; i < o.lines.length; i++) ...[
              if (i > 0) const Divider(height: 18),
              Row(children: [
                Expanded(child: Text(o.lines[i].productName)),
                Text('${o.lines[i].fulfilledQty}/${o.lines[i].requestedQty}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ],
          ]),
        ),
        if (o.status != DispatchStatus.requested && o.status != DispatchStatus.cancelled) ...[
          const SizedBox(height: 16),
          Text('Products summary',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Serials per unit — untagged units can be tagged here.', style: AppText.small(context)),
          const SizedBox(height: 10),
          DispatchProductsSummary(dispatchId: o.id),
        ],
        const SizedBox(height: 20),
        ..._actions(o),
      ],
    );
  }

  List<Widget> _actions(DispatchOrder o) {
    final user = ref.watch(sessionProvider).value;
    final role = user?.role;
    final me = user?.id;
    final isWarehouseExec = role?.isWarehouseExecutive ?? false;
    final isFranchiseExec = role?.isFranchiseExecutive ?? false;
    // The HO supply desk (admin / warehouse manager) fulfils requests — a web /
    // admin action; on mobile only the executives reach this screen.
    final isWarehouseDesk = role == Role.admin || role == Role.warehouseManager;
    // The mobile warehouse executive ships the dispatch ASSIGNED to them; the
    // mobile franchise executive receives the one they're the receive-assignee of.
    final isShipExec = isWarehouseExec && o.assignedExecutiveId != null && o.assignedExecutiveId == me;
    final isReceiveExec = isFranchiseExec && o.receiveExecutiveId != null && o.receiveExecutiveId == me;
    final repo = ref.read(dispatchRepositoryProvider);
    final out = <Widget>[];

    void add(Widget w) {
      if (out.isNotEmpty) out.add(const SizedBox(height: 10));
      out.add(w);
    }

    if (isWarehouseDesk && o.status == DispatchStatus.requested) {
      add(PrimaryButton(
        label: 'Fulfill — auto-pick',
        icon: LucideIcons.wandSparkles,
        loading: _busy,
        onPressed: () => _run(() => repo.fulfill(o.id, auto: true), 'Fulfilled — stock reserved'),
      ));
      add(_secondary('Assign serials & lock', LucideIcons.scanLine, () async {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => DispatchSerialsScreen(dispatchId: o.id)),
        );
        _refresh();
      }));
      add(_secondary('Choose units', LucideIcons.listChecks, () async {
        final done = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => DispatchFulfillScreen(order: o)),
        );
        if (done == true) _refresh();
      }));
      add(_secondary('Cancel', LucideIcons.x, () => _run(() => repo.cancel(o.id), 'Cancelled')));
    } else if ((isShipExec || isWarehouseDesk) && o.status == DispatchStatus.approved) {
      add(PrimaryButton(
        label: 'Mark dispatched',
        icon: LucideIcons.send,
        onPressed: () async {
          final done = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => DispatchShipScreen(order: o)),
          );
          if (done == true) _refresh();
        },
      ));
      // Serial re-edit ("product locking system"): the assigned executive may
      // change the picked serialised units while the dispatch is still approved.
      if (isShipExec) {
        add(_secondary('Edit picked units', LucideIcons.scanLine, () async {
          await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => DispatchSerialsScreen(dispatchId: o.id, reedit: true)),
          );
          _refresh();
        }));
      }
      // Cancel survives in the APPROVED state only for a DIRECT dispatch, which
      // never passed an approval step; a fulfilled franchise request is committed.
      if (isWarehouseDesk && o.direct) {
        add(_secondary('Cancel (revert stock)', LucideIcons.x, () => _run(() => repo.cancel(o.id), 'Cancelled — stock returned')));
      }
    } else if (isReceiveExec && o.status == DispatchStatus.dispatched) {
      add(PrimaryButton(
        label: 'Receive shipment',
        icon: LucideIcons.packageCheck,
        onPressed: () async {
          final done = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => DispatchShipScreen(order: o, receive: true)),
          );
          if (done == true) _refresh();
        },
      ));
    }

    if (o.status == DispatchStatus.approved ||
        o.status == DispatchStatus.dispatched ||
        o.status == DispatchStatus.received) {
      add(_secondary('Download PDF', LucideIcons.fileText, () => _openPdf(o)));
      add(_secondary('Share link', LucideIcons.link, () => _share(o)));
    }
    return out;
  }

  Widget _secondary(String label, IconData icon, VoidCallback? onTap) => SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(onPressed: _busy ? null : onTap, icon: Icon(icon, size: 18), label: Text(label)),
      );

  Future<void> _openPdf(DispatchOrder o) async {
    try {
      final bytes = await ref.read(dispatchRepositoryProvider).pdf(o.id);
      if (mounted) await openPdfBytes(context, bytes, o.dispatchNumber);
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _share(DispatchOrder o) async {
    try {
      final url = await ref.read(dispatchRepositoryProvider).link(o.id);
      if (mounted) showLinkDialog(context, url);
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }
}
