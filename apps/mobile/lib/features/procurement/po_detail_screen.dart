import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/purchase_order.dart';
import '../../data/models/role.dart';
import '../invoices/pdf_open.dart';
import '../orders/order_detail_screen.dart' show showLinkDialog;
import 'po_obtain_screen.dart';

int _rank(PurchaseOrderStatus s) {
  switch (s) {
    case PurchaseOrderStatus.requested:
    case PurchaseOrderStatus.rejected:
    case PurchaseOrderStatus.cancelled:
      return 0;
    case PurchaseOrderStatus.approved:
      return 1;
    case PurchaseOrderStatus.ordered:
    case PurchaseOrderStatus.partiallyReceived:
      return 2;
    case PurchaseOrderStatus.received:
      return 3;
  }
}

class PoDetailScreen extends ConsumerStatefulWidget {
  const PoDetailScreen({super.key, required this.poId});
  final String poId;

  @override
  ConsumerState<PoDetailScreen> createState() => _PoDetailScreenState();
}

class _PoDetailScreenState extends ConsumerState<PoDetailScreen> {
  bool _busy = false;

  Future<void> _run(Future<PurchaseOrder> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(purchaseOrderProvider(widget.poId));
      await ref.read(purchaseOrdersProvider.notifier).refresh();
      ref.invalidate(stockProvider);
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _placeOrder(PurchaseOrder po) async {
    // The vendor is fixed at creation; only legacy POs without one pick it here.
    String? vendorId;
    if (po.vendor == null) {
      vendorId = await showModalBottomSheet<String>(
        context: context,
        builder: (_) => _VendorPicker(),
      );
      if (vendorId == null) return;
    }
    if (!mounted) return;
    // Optional: set/adjust the vendor's expected delivery date (Skip = keep).
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = po.expectedDeliveryOn;
    final expected = await showDatePicker(
      context: context,
      helpText: 'Expected delivery (optional)',
      cancelText: 'Skip',
      initialDate: current != null && !current.isBefore(today) ? current : today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    await _run(
      () => ref.read(procurementRepositoryProvider)
          .order(po.id, vendorId: vendorId, expectedDeliveryOn: expected),
      'Order placed with vendor',
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(purchaseOrderProvider(widget.poId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Purchase order'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(message: e.toString(), onRetry: () => ref.invalidate(purchaseOrderProvider(widget.poId))),
        data: (po) => _content(context, po),
      ),
    );
  }

  Widget _content(BuildContext context, PurchaseOrder po) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        DetailHero(
          title: po.poNumber,
          subtitle: po.vendor?.name,
          status: po.status.label,
          tone: po.status.tone,
        ),
        const SizedBox(height: 6),
        AppCard(
          child: Column(children: [
            DetailRow(icon: LucideIcons.indianRupee, label: 'Subtotal (excl. GST)', value: formatMoney(po.totalAmount)),
            DetailRow(icon: LucideIcons.percent, label: 'GST', value: formatMoney(_poGst(po))),
            DetailRow(icon: LucideIcons.wallet, label: 'Grand total', value: formatMoney(po.totalAmount + _poGst(po))),
            DetailRow(icon: LucideIcons.truck, label: 'Vendor', value: po.vendor?.name ?? 'Not assigned'),
            DetailRow(
                icon: LucideIcons.calendarClock,
                label: 'Expected delivery',
                value: po.expectedDeliveryOn == null ? '—' : formatDate(po.expectedDeliveryOn)),
            if (_showReceipt(po))
              DetailRow(
                  icon: LucideIcons.packageCheck,
                  label: 'Received',
                  value: '${po.receivedUnits} of ${po.totalUnits} units'),
            if (po.receivedAt != null)
              DetailRow(icon: LucideIcons.calendarCheck, label: 'Completed', value: formatDateTime(po.receivedAt)),
            DetailRow(icon: LucideIcons.package, label: 'Items', value: '${po.lines.length}', last: (po.notes ?? '').isEmpty),
            if ((po.notes ?? '').isNotEmpty)
              DetailRow(icon: LucideIcons.messageSquare, label: 'Notes', value: po.notes!, last: true),
          ]),
        ),
        const SizedBox(height: 14),
        Text('Line items', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        AppCard(
          child: Column(children: [
            for (var i = 0; i < po.lines.length; i++) ...[
              if (i > 0) const Divider(height: 18),
              _lineRow(context, po.lines[i], showReceipt: _showReceipt(po)),
            ],
          ]),
        ),
        const SizedBox(height: 20),
        Text('Progress', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        _Stepper(status: po.status),
        const SizedBox(height: 20),
        ..._actions(po),
      ],
    );
  }

  double _poGst(PurchaseOrder po) =>
      po.lines.fold<double>(0, (s, l) => s + l.lineTotal * ((l.gstPercent ?? 0) / 100));

  bool _showReceipt(PurchaseOrder po) =>
      po.status.isObtainable || po.status == PurchaseOrderStatus.received;

  Widget _lineRow(BuildContext context, PurchaseOrderLine ln, {bool showReceipt = false}) => Row(
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ln.description, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('${ln.quantity} × ${formatMoney(ln.unitCost)}${ln.gstPercent != null ? ' · GST ${ln.gstPercent!.toStringAsFixed(0)}%' : ''}', style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
              if (showReceipt) ...[
                const SizedBox(height: 2),
                Text('Received ${ln.receivedQty} of ${ln.quantity}',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: ln.isComplete
                            ? AppStatus.foreground(StatusTone.success, Theme.of(context).brightness == Brightness.dark)
                            : mutedColor(context))),
              ],
            ]),
          ),
          Text(formatMoney(ln.lineTotal), style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      );

  List<Widget> _actions(PurchaseOrder po) {
    final user = ref.watch(sessionProvider).value;
    final role = user?.role;
    // Mirrors backend perms: procurement:approve (finance / HO executive) approves,
    // rejects and cancels; procurement:fulfill (warehouse manager) places the order.
    // Admin holds neither, so gets no procurement actions.
    final canApprove = role == Role.finance || role == Role.hoExecutive;
    final canPlaceOrder = role == Role.warehouseManager;
    // The mobile warehouse executive obtains the stock on the PO ASSIGNED to them.
    final canObtain = (role?.isWarehouseExecutive ?? false) &&
        po.assignedExecutiveId != null &&
        po.assignedExecutiveId == user?.id;
    final repo = ref.read(procurementRepositoryProvider);

    List<Widget> gap(List<Widget> items) => [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            items[i],
          ],
        ];

    switch (po.status) {
      case PurchaseOrderStatus.requested:
        return gap([
          if (canApprove)
            PrimaryButton(label: 'Approve', icon: LucideIcons.check, loading: _busy, onPressed: () => _run(() => repo.approve(po.id), 'Approved')),
          if (canApprove)
            _Secondary(label: 'Reject', icon: LucideIcons.x, onPressed: _busy ? null : () => _run(() => repo.reject(po.id), 'Rejected')),
          if (canApprove)
            _Secondary(label: 'Cancel', icon: LucideIcons.ban, onPressed: _busy ? null : () => _run(() => repo.cancel(po.id), 'Cancelled')),
        ]);
      case PurchaseOrderStatus.approved:
        return gap([
          if (canPlaceOrder)
            PrimaryButton(label: 'Place order with vendor', icon: LucideIcons.truck, loading: _busy, onPressed: () => _placeOrder(po)),
          // Approved = a financial commitment: no cancel from here on (server rule).
        ]);
      case PurchaseOrderStatus.ordered:
      case PurchaseOrderStatus.partiallyReceived:
        final partial = po.status == PurchaseOrderStatus.partiallyReceived;
        return gap([
          if (canObtain)
            PrimaryButton(
              label: partial ? 'Receive more stock' : 'Obtain stock',
              icon: LucideIcons.packageCheck,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => PoObtainScreen(po: po)),
              ),
            ),
          _Secondary(label: 'Download PDF', icon: LucideIcons.fileText, onPressed: () => _openPdf(po)),
          _Secondary(label: 'Share link', icon: LucideIcons.link, onPressed: () => _share(po)),
        ]);
      case PurchaseOrderStatus.received:
        return gap([
          _Secondary(label: 'Download PDF', icon: LucideIcons.fileText, onPressed: () => _openPdf(po)),
          _Secondary(label: 'Share link', icon: LucideIcons.link, onPressed: () => _share(po)),
        ]);
      case PurchaseOrderStatus.rejected:
      case PurchaseOrderStatus.cancelled:
        return const [];
    }
  }

  Future<void> _openPdf(PurchaseOrder po) async {
    try {
      final bytes = await ref.read(procurementRepositoryProvider).pdf(po.id);
      if (mounted) await openPdfBytes(context, bytes, po.poNumber);
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _share(PurchaseOrder po) async {
    try {
      final url = await ref.read(procurementRepositoryProvider).link(po.id);
      if (mounted) showLinkDialog(context, url);
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }
}

class _VendorPicker extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vendors = ref.watch(vendorsProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: vendors.when(
          loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Text('Could not load vendors', style: TextStyle(color: mutedColor(context))),
          data: (list) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionLabel('Choose a vendor'),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Text('No vendors yet — add one first.', style: TextStyle(color: mutedColor(context)))
              else
                for (final v in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(LucideIcons.truck, size: 20),
                    title: Text(v.name),
                    subtitle: Text(v.code),
                    onTap: () => Navigator.of(context).pop(v.id),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.status});
  final PurchaseOrderStatus status;

  @override
  Widget build(BuildContext context) {
    final rank = _rank(status);
    final side = status == PurchaseOrderStatus.rejected || status == PurchaseOrderStatus.cancelled;
    final steps = <({String title, IconData icon, int reached})>[
      (title: 'Approved', icon: LucideIcons.check, reached: 1),
      (title: 'Ordered', icon: LucideIcons.truck, reached: 2),
      (title: 'Obtained', icon: LucideIcons.packageCheck, reached: 3),
    ];
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(children: [
        for (var i = 0; i < steps.length; i++)
          _StepTile(step: steps[i], done: rank >= steps[i].reached, current: !side && rank == steps[i].reached - 1, isLast: i == steps.length - 1),
      ]),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.step, required this.done, required this.current, required this.isLast});
  final ({String title, IconData icon, int reached}) step;
  final bool done;
  final bool current;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final success = AppStatus.foreground(StatusTone.success, dark);
    final muted = mutedColor(context);
    final node = done ? success : (current ? accent : muted.withValues(alpha: 0.35));
    final rail = done ? success.withValues(alpha: 0.5) : muted.withValues(alpha: 0.2);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(children: [
          Container(
            width: 30, height: 30, alignment: Alignment.center,
            decoration: BoxDecoration(color: node.withValues(alpha: done || current ? 0.16 : 0.08), shape: BoxShape.circle, border: Border.all(color: node, width: current ? 2 : 1)),
            child: Icon(done ? LucideIcons.check : step.icon, size: 15, color: node),
          ),
          if (!isLast) Expanded(child: Container(width: 2, color: rail)),
        ]),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 5, bottom: isLast ? 8 : 18),
            child: Text(step.title, style: TextStyle(fontSize: 14.5, fontWeight: current ? FontWeight.w700 : FontWeight.w600, color: (done || current) ? null : muted)),
          ),
        ),
        if (current) Padding(padding: const EdgeInsets.only(top: 6), child: StatusPill(label: 'Now', tone: StatusTone.info)),
      ]),
    );
  }
}

class _Secondary extends StatelessWidget {
  const _Secondary({required this.label, required this.icon, this.onPressed});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label)),
      );
}
