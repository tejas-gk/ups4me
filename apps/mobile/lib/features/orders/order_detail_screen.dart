import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/installation_job.dart';
import '../../data/models/invoice.dart';
import '../../data/models/order.dart';
import '../../data/models/role.dart';
import '../../data/models/share_result.dart';
import '../activity/activity_screen.dart';
import '../invoices/pdf_open.dart';
import '../jobs/signature_pad.dart';
import 'order_schedule_screen.dart';
import 'serial_numbers_screen.dart';

/// The post-conversion order spine (SOW §6/§7/§8): Payments, Delivery, Installation.
/// After conversion the order is owned by the assigned service manager (full control),
/// HO exec (full control), Finance (payments only), Customer Support (view only).
class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});
  final String orderId;

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  void _refresh(Order o) {
    ref.invalidate(orderProvider(widget.orderId));
    ref.invalidate(orderPaymentsProvider(widget.orderId));
    ref.invalidate(orderMediaProvider(widget.orderId));
    ref.read(ordersProvider.notifier).refresh();
  }

  Future<void> _run(Future<void> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(orderProvider(widget.orderId));
      ref.invalidate(orderPaymentsProvider(widget.orderId));
      ref.invalidate(orderMediaProvider(widget.orderId));
      await ref.read(ordersProvider.notifier).refresh();
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(orderProvider(widget.orderId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Order'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(orderProvider(widget.orderId)),
        ),
        data: (o) => _content(o),
      ),
    );
  }

  Widget _content(Order o) {
    final user = ref.watch(sessionProvider).value;
    final role = user?.role;
    // Holders of order:manage — franchisees own the orders they convert, so they
    // must be able to reach the serial checkpoint to serialise + invoice them.
    final canManage = role == Role.admin ||
        role == Role.hoExecutive ||
        role == Role.serviceManager ||
        (role?.isFranchisee ?? false);
    // order:serialize — sales can also tag serials on the orders they convert,
    // in addition to the order:manage holders (mirrors the backend capability).
    final canSerialize = canManage || role == Role.salesExecutive;
    // order:deliver — the logistics executive runs the delivery flow (set →
    // dispatch → deliver) on the orders assigned to them (mirrors the backend).
    final canDeliver = role?.canDeliverOrders ?? false;
    // order:assign — the handler assigns a logistics executive for delivery.
    final canAssignLogistics = role?.canAssignOrders ?? false;
    // order:escalate (customer support) / order:manage clears it.
    final canEscalate = role?.canEscalateOrders ?? false;
    // The original handler loses write access once the order is transferred to
    // the service team (mirrors the backend 403 on mutations): exempts admin/HO/
    // franchisee and the assigned service manager.
    final readOnlyOwner = o.transferred &&
        user != null &&
        user.id == o.ownerId &&
        user.id != o.assignedServiceManagerId &&
        !(role?.keepsControlAfterTransfer ?? false);
    final muted = mutedColor(context);

    return ListView(
      padding: kListPadding.copyWith(top: 0),
      children: [
        DetailHero(
          title: o.customerName,
          subtitle: o.orderNumber,
          status: o.dispatchStatus.label,
          tone: o.dispatchStatus.tone,
        ),
        const SizedBox(height: 6),
        // Who's handling it (visible to HO / finance / support / the assigned SM).
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(o.transferred ? LucideIcons.userCheck : LucideIcons.userCog,
                      size: 18, color: muted),
                  const SizedBox(width: 10),
                  Text(o.transferred ? 'Handled by' : 'Service manager',
                      style: TextStyle(color: muted)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      o.transferred
                          ? (o.handledBy ?? o.assignedServiceManagerName ?? 'Service team')
                          : (o.assignedServiceManagerName ?? 'Unassigned'),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if ((o.assignedLogisticsExecutiveName ?? '').isNotEmpty) ...[
                const Divider(height: 20),
                Row(
                  children: [
                    Icon(LucideIcons.truck, size: 18, color: muted),
                    const SizedBox(width: 10),
                    Text('Logistics', style: TextStyle(color: muted)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        o.assignedLogisticsExecutiveName!,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        // Escalation (customer support flag → the handler picks it up).
        const SizedBox(height: 10),
        _EscalationCard(
          orderId: widget.orderId,
          order: o,
          canEscalate: canEscalate,
          canResolve: canManage,
        ),
        // Last action taken on the order (near the header/status).
        if ((o.lastAction ?? '').isNotEmpty) ...[
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.history, size: 18, color: muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Last action', style: TextStyle(fontSize: 12, color: muted)),
                      const SizedBox(height: 2),
                      Text(
                        [
                          o.lastAction!,
                          if ((o.lastActionBy ?? '').isNotEmpty) 'by ${o.lastActionBy}',
                        ].join(' '),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                      if (o.lastActionAt != null)
                        Text(formatDateTime(o.lastActionAt),
                            style: TextStyle(fontSize: 12, color: muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (readOnlyOwner) ...[
          const SizedBox(height: 12),
          _readOnlyNote(context),
        ],
        const SizedBox(height: 20),
        _serialsGate(o,
            canManage: canManage,
            canSerialize: canSerialize,
            readOnly: readOnlyOwner,
            canDeliver: canDeliver,
            canAssignLogistics: canAssignLogistics),
        const SizedBox(height: 20),
        ActivityButton(resourceType: 'order', resourceId: o.id),
      ],
    );
  }

  Widget _readOnlyNote(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final info = AppStatus.foreground(StatusTone.info, dark);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: info.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: info.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.lock, size: 18, color: info),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'This order was transferred to the service team — read-only access.',
              style: TextStyle(color: info, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _serialsGate(Order o,
      {required bool canManage,
      required bool canSerialize,
      required bool readOnly,
      required bool canDeliver,
      required bool canAssignLogistics}) {
    final serials = ref.watch(orderSerialsProvider(widget.orderId));
    final invoiced = serials.value?.invoiced ?? false;
    if (invoiced) {
      // Serials captured + invoice generated → the full order flow is available.
      final children = <Widget>[
        _PaymentsSection(
            orderId: widget.orderId, order: o, canPay: _canPay(o), readOnly: readOnly),
      ];
      if (!readOnly) {
        // Transfer to the service team is offered once invoiced, before hand-off.
        if (canManage && !o.transferred) {
          children.add(const SizedBox(height: 20));
          children.add(_TransferSection(orderId: widget.orderId));
        }
        // The handler assigns a logistics executive to run the delivery.
        if (canAssignLogistics) {
          children.add(const SizedBox(height: 20));
          children.add(_LogisticsSection(orderId: widget.orderId, order: o));
        }
        children.add(const SizedBox(height: 20));
        children.add(_DeliverySection(
          orderId: widget.orderId,
          order: o,
          canManage: canManage,
          canDeliver: canDeliver,
          busy: _busy,
          run: _run,
        ));
        children.add(const SizedBox(height: 20));
        final role = ref.read(sessionProvider).value?.role;
        children.add(_installationSection(o, role?.canScheduleInstallations ?? false));
      }
      return Column(children: children);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle(context, 'Serial numbers'),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.scanBarcode, size: 18, color: mutedColor(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Capture each unit’s UPS4ME serial to generate the invoice. '
                      'Payments, delivery and installation unlock after that.',
                      style: TextStyle(color: mutedColor(context), fontSize: 13),
                    ),
                  ),
                ],
              ),
              if (canSerialize) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: 'Define serial numbers',
                    icon: LucideIcons.scanBarcode,
                    onPressed: () async {
                      await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => SerialNumbersScreen(orderId: widget.orderId),
                      ));
                      if (mounted) {
                        ref.invalidate(orderSerialsProvider(widget.orderId));
                        ref.invalidate(orderProvider(widget.orderId));
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  bool _canPay(Order o) {
    final role = ref.read(sessionProvider).value?.role;
    return role == Role.admin ||
        role == Role.hoExecutive ||
        role == Role.serviceManager ||
        role == Role.finance ||
        role == Role.salesExecutive;
  }

  // --- Installation: enabled only after delivered (SOW §6) ---
  Widget _installationSection(Order o, bool canSchedule) {
    final delivered = o.dispatchStatus == DispatchStatus.delivered;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Installation'),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            children: [
              Row(
                children: [
                  Icon(LucideIcons.wrench, size: 18, color: mutedColor(context)),
                  const SizedBox(width: 10),
                  const Text('Status'),
                  const Spacer(),
                  StatusPill(label: o.installationStatus.label, tone: o.installationStatus.tone),
                ],
              ),
              // Scheduled → show the job details (technician, products, date, site)
              // plus a Reschedule action (edits date/site/products/technician).
              if (o.hasInstallation && o.installationJobId != null)
                ref.watch(jobProvider(o.installationJobId!)).maybeWhen(
                      data: (job) => Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DetailRow(
                                icon: LucideIcons.hardHat,
                                label: 'Technician',
                                value: job.technicianName ?? 'Unassigned'),
                            if ((job.productName ?? '').isNotEmpty)
                              DetailRow(
                                  icon: LucideIcons.package,
                                  label: 'Products',
                                  value: job.productName!),
                            if (job.slotStart != null)
                              DetailRow(
                                  icon: LucideIcons.calendarClock,
                                  label: 'Scheduled',
                                  value: formatDateTime(job.slotStart)),
                            DetailRow(
                                icon: LucideIcons.mapPin,
                                label: 'Site',
                                value: (job.effectiveSiteAddress ?? '').isNotEmpty
                                    ? job.effectiveSiteAddress!
                                    : '—',
                                last: true),
                            if (canSchedule &&
                                (job.status == JobStatus.assigned ||
                                    job.status == JobStatus.onHold)) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: AppButton.outline(
                                  label: 'Reschedule',
                                  icon: LucideIcons.calendarCog,
                                  onPressed: () async {
                                    await Navigator.of(context).push(MaterialPageRoute(
                                      builder: (_) =>
                                          OrderScheduleScreen(orderId: o.id, job: job),
                                    ));
                                    if (mounted) {
                                      ref.invalidate(jobProvider(o.installationJobId!));
                                      _refresh(o);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      orElse: () => const SizedBox.shrink(),
                    ),
              if (canSchedule && !o.hasInstallation) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: delivered ? 'Schedule technician' : 'Available after delivery',
                    icon: LucideIcons.calendarPlus,
                    onPressed: delivered
                        ? () async {
                            await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => OrderScheduleScreen(orderId: o.id),
                            ));
                            if (mounted) _refresh(o);
                          }
                        : null,
                  ),
                ),
                if (!delivered)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Mark the order delivered to schedule the technician.',
                        style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String t) => Text(t,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800));
}

Widget sectionTitle(BuildContext context, String t) => Text(t,
    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800));

// ============================ Payments ============================
class _PaymentsSection extends ConsumerStatefulWidget {
  const _PaymentsSection({
    required this.orderId,
    required this.order,
    required this.canPay,
    this.readOnly = false,
  });
  final String orderId;
  final Order order;
  final bool canPay;
  final bool readOnly;

  @override
  ConsumerState<_PaymentsSection> createState() => _PaymentsSectionState();
}

class _PaymentsSectionState extends ConsumerState<_PaymentsSection> {
  bool _busy = false;

  Future<Invoice?> _liveInvoice() async {
    final invoices = await ref.read(invoicesForOrderProvider(widget.orderId).future);
    for (final i in invoices) {
      if (i.status != InvoiceStatus.cancelled) return i;
    }
    return invoices.isNotEmpty ? invoices.first : null;
  }

  Future<void> _invoicePdf() async {
    final inv = await _liveInvoice();
    if (inv == null) {
      _toast('No invoice for this order yet');
      return;
    }
    if (mounted) {
      await openInvoicePdf(context, ref, invoiceId: inv.id, number: inv.invoiceNumber);
    }
  }

  Future<void> _invoiceLink() async {
    final inv = await _liveInvoice();
    if (inv == null) {
      _toast('No invoice for this order yet');
      return;
    }
    try {
      final url = await ref.read(invoicesRepositoryProvider).link(inv.id);
      if (mounted) {
        showLinkDialog(context, url,
            onShare: (channels) => ref.read(invoicesRepositoryProvider).share(inv.id, channels));
      }
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _recordPayment() async {
    final remaining = widget.order.amountDue;
    if (remaining <= 0) {
      _toast('This order is already fully paid');
      return;
    }
    final body = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RecordPaymentSheet(remaining: remaining),
    );
    if (body == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(ordersRepositoryProvider).recordPayment(
            widget.orderId,
            paymentType: body['payment_type'] as String,
            amount: (body['amount'] as num?)?.toDouble() ?? 0,
            paidOn: body['paid_on'] as String?,
          );
      ref.invalidate(orderProvider(widget.orderId));
      ref.invalidate(orderPaymentsProvider(widget.orderId));
      await ref.read(ordersProvider.notifier).refresh();
      _toast('Payment recorded');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Manually flip the payment status between Unpaid and Credit. "Paid" is never
  /// set here — it is derived from recorded payments server-side.
  Future<void> _setPaymentStatus(PaymentStatus s) async {
    if (s == widget.order.paymentStatus) return;
    setState(() => _busy = true);
    try {
      await ref.read(ordersRepositoryProvider).setPaymentStatus(widget.orderId, s.wire);
      ref.invalidate(orderProvider(widget.orderId));
      ref.invalidate(orderPaymentsProvider(widget.orderId));
      await ref.read(ordersProvider.notifier).refresh();
      _toast('Payment status updated');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final muted = mutedColor(context);
    final payments = ref.watch(orderPaymentsProvider(widget.orderId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle(context, 'Payments'),
        const SizedBox(height: 8),
        // Invoice PDF + link at the top.
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _invoicePdf,
                icon: const Icon(LucideIcons.fileText, size: 18),
                label: const Text('Invoice PDF'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _invoiceLink,
                icon: const Icon(LucideIcons.link, size: 18),
                label: const Text('Invoice link'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            children: [
              _kv(context, 'Total', formatMoney(o.totalAmount)),
              _kv(context, 'Paid', formatMoney(o.amountPaid)),
              const Divider(height: 20),
              if (widget.readOnly)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    StatusPill(label: o.paymentStatus.label, tone: o.paymentStatus.tone),
                    Text(o.amountDue <= 0 ? 'Fully paid' : 'Due ${formatMoney(o.amountDue)}',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ],
                )
              else ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(o.amountDue <= 0 ? 'Fully paid' : 'Due ${formatMoney(o.amountDue)}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 10),
                _PaymentStatusSelector(
                  current: o.paymentStatus,
                  enabled: widget.canPay && !_busy,
                  onSelect: _setPaymentStatus,
                  onPaidTap: () => _toast('Record payments to mark paid'),
                ),
              ],
              payments.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
                data: (list) {
                  if (list.isEmpty) return const SizedBox.shrink();
                  return Column(
                    children: [
                      const Divider(height: 20),
                      for (final p in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Icon(LucideIcons.receipt, size: 15, color: muted),
                              const SizedBox(width: 8),
                              Text(formatDate(p.paidOn)),
                              const SizedBox(width: 8),
                              Text('(${p.paymentType})',
                                  style: TextStyle(fontSize: 12, color: muted)),
                              const Spacer(),
                              Text(formatMoney(p.amount),
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        if (widget.canPay && !widget.readOnly && o.amountDue > 0) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: PrimaryButton(
              label: 'Record payment',
              icon: LucideIcons.indianRupee,
              loading: _busy,
              onPressed: _recordPayment,
            ),
          ),
        ],
      ],
    );
  }
}

/// Three-state payment status control: Unpaid / Credit / Paid. Unpaid & Credit
/// are tappable (they call the backend); "Paid" is greyed and cannot be set
/// manually — tapping it explains that payments must be recorded instead.
class _PaymentStatusSelector extends StatelessWidget {
  const _PaymentStatusSelector({
    required this.current,
    required this.enabled,
    required this.onSelect,
    required this.onPaidTap,
  });

  final PaymentStatus current;
  final bool enabled;
  final ValueChanged<PaymentStatus> onSelect;
  final VoidCallback onPaidTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final s in PaymentStatus.values) ...[
          if (s != PaymentStatus.values.first) const SizedBox(width: 8),
          Expanded(child: _chip(context, s)),
        ],
      ],
    );
  }

  Widget _chip(BuildContext context, PaymentStatus s) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = mutedColor(context);
    final selected = current == s;
    final isPaid = s == PaymentStatus.paid;
    final fg = AppStatus.foreground(s.tone, dark);
    // Paid is never a manual action; unpaid/credit set the status when enabled.
    final VoidCallback? onTap = !enabled
        ? null
        : isPaid
            ? onPaidTap
            : () => onSelect(s);
    final Color border = selected ? fg.withValues(alpha: 0.5) : Theme.of(context).dividerColor;
    final Color bg = selected ? fg.withValues(alpha: 0.12) : Colors.transparent;
    final Color textColor =
        selected ? fg : (isPaid ? muted : Theme.of(context).colorScheme.onSurface);
    return Opacity(
      opacity: (isPaid && !selected) ? 0.6 : 1,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: Border.all(color: border),
            ),
            child: Text(
              s.label,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: textColor),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================ Transfer to service manager ============================
/// The result of the service-manager picker. A null [id] means "auto-assign the
/// least-loaded service manager" (resolved server-side).
class _SmChoice {
  const _SmChoice({this.id});
  final String? id;
}

/// "Transfer to Service Manager" — offered once the order is invoiced/locked and
/// before it has been handed off. Opens a picker (auto-assign + workload list).
class _TransferSection extends ConsumerStatefulWidget {
  const _TransferSection({required this.orderId});
  final String orderId;

  @override
  ConsumerState<_TransferSection> createState() => _TransferSectionState();
}

class _TransferSectionState extends ConsumerState<_TransferSection> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _openPicker() async {
    final choice = await showModalBottomSheet<_SmChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ServiceManagerSheet(orderId: widget.orderId),
    );
    if (choice == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(ordersRepositoryProvider).assignServiceManager(widget.orderId, choice.id);
      ref.invalidate(orderProvider(widget.orderId));
      await ref.read(ordersProvider.notifier).refresh();
      _toast(choice.id == null
          ? 'Auto-assigned to the least-loaded service manager'
          : 'Transferred to the service manager');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle(context, 'Service team'),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.userCog, size: 18, color: muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Transfer this order to a service manager to hand off delivery, '
                      'installation and after-sales service.',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: PrimaryButton(
                  label: 'Transfer to Service Manager',
                  icon: LucideIcons.userCheck,
                  loading: _busy,
                  onPressed: _openPicker,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Bottom-sheet picker for the transfer: an auto-assign shortcut at the top,
/// then the searchable list of service managers with their live workload.
class _ServiceManagerSheet extends ConsumerStatefulWidget {
  const _ServiceManagerSheet({required this.orderId});
  final String orderId;

  @override
  ConsumerState<_ServiceManagerSheet> createState() => _ServiceManagerSheetState();
}

class _ServiceManagerSheetState extends ConsumerState<_ServiceManagerSheet> {
  String _query = '';
  late Future<List<({String id, String name, String role, int workload})>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(ordersRepositoryProvider).listServiceManagers(widget.orderId);
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Transfer to Service Manager',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(const _SmChoice()),
              icon: const Icon(LucideIcons.zap, size: 18),
              label: const Text('Auto-assign the least-loaded manager'),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search service managers',
              prefixIcon: Icon(LucideIcons.search, size: 18),
            ),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: FutureBuilder<List<({String id, String name, String role, int workload})>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Could not load service managers',
                        style: TextStyle(color: muted)),
                  );
                }
                final all = snap.data ?? const [];
                final list = _query.isEmpty
                    ? all
                    : all.where((t) => t.name.toLowerCase().contains(_query)).toList();
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('No service managers found', style: TextStyle(color: muted)),
                  );
                }
                return ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final t = list[i];
                    return AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      onTap: () => Navigator.of(context).pop(_SmChoice(id: t.id)),
                      child: Row(
                        children: [
                          InitialsAvatar(initials: _initials(t.name), size: 38),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(t.name,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Text('${t.workload} active',
                              style: TextStyle(fontSize: 12.5, color: muted)),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ============================ Escalation ============================
/// Customer support flags an in-process order for the handler's attention; an
/// order manager (order:manage) clears it once they've picked it up.
class _EscalationCard extends ConsumerStatefulWidget {
  const _EscalationCard({
    required this.orderId,
    required this.order,
    required this.canEscalate,
    required this.canResolve,
  });
  final String orderId;
  final Order order;
  final bool canEscalate;
  final bool canResolve;

  @override
  ConsumerState<_EscalationCard> createState() => _EscalationCardState();
}

class _EscalationCardState extends ConsumerState<_EscalationCard> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _run(Future<void> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(orderProvider(widget.orderId));
      await ref.read(ordersProvider.notifier).refresh();
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _escalate() async {
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _EscalateSheet(),
    );
    if (note == null) return;
    await _run(
      () => ref.read(ordersRepositoryProvider).escalate(widget.orderId, note),
      'Order escalated',
    );
  }

  Future<void> _resolve() => _run(
        () => ref.read(ordersRepositoryProvider).resolveEscalation(widget.orderId),
        'Escalation resolved',
      );

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final dark = Theme.of(context).brightness == Brightness.dark;

    if (o.escalated) {
      final warn = AppStatus.foreground(StatusTone.warning, dark);
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: warn.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: warn.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.triangleAlert, size: 18, color: warn),
                const SizedBox(width: 10),
                Text('Escalated',
                    style: TextStyle(color: warn, fontWeight: FontWeight.w800)),
              ],
            ),
            if ((o.escalationNote ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(o.escalationNote!, style: TextStyle(color: warn, fontSize: 13)),
            ],
            if (o.escalatedAt != null) ...[
              const SizedBox(height: 4),
              Text(formatDateTime(o.escalatedAt),
                  style: TextStyle(color: warn.withValues(alpha: 0.85), fontSize: 12)),
            ],
            if (widget.canResolve) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: AppButton.outline(
                  label: 'Resolve escalation',
                  icon: LucideIcons.check,
                  loading: _busy,
                  onPressed: _busy ? null : _resolve,
                ),
              ),
            ],
          ],
        ),
      );
    }

    // Not escalated → only order:escalate holders can raise one, and only while
    // the order is in-process (invoiced, not yet delivered/cancelled).
    if (!widget.canEscalate) return const SizedBox.shrink();
    final invoiced =
        ref.watch(orderSerialsProvider(widget.orderId)).value?.invoiced ?? false;
    final delivered = o.dispatchStatus == DispatchStatus.delivered;
    if (!invoiced || delivered) return const SizedBox.shrink();
    return SizedBox(
      width: double.infinity,
      child: AppButton.outline(
        label: 'Escalate',
        icon: LucideIcons.triangleAlert,
        loading: _busy,
        onPressed: _busy ? null : _escalate,
      ),
    );
  }
}

/// Bottom sheet capturing the (required) escalation note.
class _EscalateSheet extends StatefulWidget {
  const _EscalateSheet();

  @override
  State<_EscalateSheet> createState() => _EscalateSheetState();
}

class _EscalateSheetState extends State<_EscalateSheet> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Escalate order',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Flag this order for the handler to act on.',
              style: TextStyle(color: mutedColor(context))),
          const SizedBox(height: 14),
          LabeledField(
            label: 'What needs attention?',
            child: TextField(
              controller: _note,
              maxLines: 3,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Describe the issue'),
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'Escalate',
            icon: LucideIcons.triangleAlert,
            onPressed: () {
              final note = _note.text.trim();
              if (note.isEmpty) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('Add a note')));
                return;
              }
              Navigator.of(context).pop(note);
            },
          ),
        ],
      ),
    );
  }
}

// ==================== Logistics-executive assignment ====================
/// The order handler (order:assign) assigns a logistics executive to run the
/// delivery. Auto-assign picks the least-loaded executive server-side.
class _LogisticsSection extends ConsumerStatefulWidget {
  const _LogisticsSection({required this.orderId, required this.order});
  final String orderId;
  final Order order;

  @override
  ConsumerState<_LogisticsSection> createState() => _LogisticsSectionState();
}

class _LogisticsSectionState extends ConsumerState<_LogisticsSection> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _openPicker() async {
    final choice = await showModalBottomSheet<_LogisticsChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LogisticsExecutiveSheet(orderId: widget.orderId),
    );
    if (choice == null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(ordersRepositoryProvider)
          .assignLogisticsExecutive(widget.orderId, choice.id);
      ref.invalidate(orderProvider(widget.orderId));
      await ref.read(ordersProvider.notifier).refresh();
      _toast(choice.id == null
          ? 'Auto-assigned to the least-loaded logistics executive'
          : 'Logistics executive assigned');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    final assigned = widget.order.assignedLogisticsExecutiveName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle(context, 'Logistics'),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.truck, size: 18, color: muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      (assigned ?? '').isNotEmpty
                          ? 'Delivery is with $assigned.'
                          : 'Assign a logistics executive to run this order’s delivery.',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: AppButton.outline(
                  label: (assigned ?? '').isNotEmpty
                      ? 'Reassign logistics executive'
                      : 'Assign logistics executive',
                  icon: LucideIcons.userCheck,
                  loading: _busy,
                  onPressed: _busy ? null : _openPicker,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The result of the logistics-executive picker. A null [id] = auto-assign.
class _LogisticsChoice {
  const _LogisticsChoice({this.id});
  final String? id;
}

/// Bottom-sheet picker: auto-assign shortcut + searchable list with workload.
class _LogisticsExecutiveSheet extends ConsumerStatefulWidget {
  const _LogisticsExecutiveSheet({required this.orderId});
  final String orderId;

  @override
  ConsumerState<_LogisticsExecutiveSheet> createState() =>
      _LogisticsExecutiveSheetState();
}

class _LogisticsExecutiveSheetState extends ConsumerState<_LogisticsExecutiveSheet> {
  String _query = '';
  late Future<List<({String id, String name, String role, int workload})>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(ordersRepositoryProvider).listLogisticsExecutives(widget.orderId);
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Assign logistics executive',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(const _LogisticsChoice()),
              icon: const Icon(LucideIcons.zap, size: 18),
              label: const Text('Auto-assign the least-loaded executive'),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search logistics executives',
              prefixIcon: Icon(LucideIcons.search, size: 18),
            ),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: FutureBuilder<List<({String id, String name, String role, int workload})>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Could not load logistics executives',
                        style: TextStyle(color: muted)),
                  );
                }
                final all = snap.data ?? const [];
                final list = _query.isEmpty
                    ? all
                    : all.where((t) => t.name.toLowerCase().contains(_query)).toList();
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('No logistics executives found',
                        style: TextStyle(color: muted)),
                  );
                }
                return ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final t = list[i];
                    return AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      onTap: () => Navigator.of(context).pop(_LogisticsChoice(id: t.id)),
                      child: Row(
                        children: [
                          InitialsAvatar(initials: _initials(t.name), size: 38),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(t.name,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Text('${t.workload} active',
                              style: TextStyle(fontSize: 12.5, color: muted)),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ============================ Delivery ============================
class _DeliverySection extends ConsumerStatefulWidget {
  const _DeliverySection({
    required this.orderId,
    required this.order,
    required this.canManage,
    required this.canDeliver,
    required this.busy,
    required this.run,
  });
  final String orderId;
  final Order order;
  final bool canManage;
  // The assigned logistics executive (order:deliver) can also run the flow.
  final bool canDeliver;
  final bool busy;
  final Future<void> Function(Future<void> Function(), String) run;

  @override
  ConsumerState<_DeliverySection> createState() => _DeliverySectionState();
}

class _DeliverySectionState extends ConsumerState<_DeliverySection> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _uploadPhoto(String kind) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final ct = file.mimeType ??
        (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
    await _addMedia(kind, base64Encode(bytes), ct);
  }

  Future<void> _captureSignature(String kind) async {
    final b64 = await captureSignature(context);
    if (b64 == null) return;
    await _addMedia(kind, b64, 'image/png');
  }

  Future<void> _addMedia(String kind, String b64, String ct) async {
    setState(() => _busy = true);
    try {
      await ref.read(ordersRepositoryProvider).addMedia(
            widget.orderId,
            kind: kind,
            dataBase64: b64,
            contentType: ct,
          );
      ref.invalidate(orderMediaProvider(widget.orderId));
      _toast('Added');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setDelivery() async {
    final body = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SetDeliverySheet(order: widget.order),
    );
    if (body == null) return;
    await widget.run(
      () => ref.read(ordersRepositoryProvider).setDelivery(widget.orderId, body),
      'Delivery details saved',
    );
  }

  Future<void> _markDispatched() => widget.run(
        () => ref.read(ordersRepositoryProvider).markDispatched(widget.orderId),
        'Marked dispatched',
      );

  Future<void> _markDelivered() async {
    final body = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _DeliverConfirmSheet(),
    );
    if (body == null) return;
    await widget.run(
      () => ref.read(ordersRepositoryProvider).markDelivered(
            widget.orderId,
            receivedBy: body['received_by'] as String,
            damageShortageReport: body['damage_shortage_report'] as String?,
            customerRemarks: body['customer_remarks'] as String?,
          ),
      'Marked delivered',
    );
  }

  Future<void> _receiptPdf() async {
    _toast('Preparing receipt…');
    try {
      final bytes = await ref.read(ordersRepositoryProvider).deliveryReceiptPdf(widget.orderId);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${widget.order.orderNumber}-delivery.pdf');
      await file.writeAsBytes(bytes, flush: true);
      await OpenFilex.open(file.path, type: 'application/pdf');
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _receiptLink() async {
    try {
      final url = await ref.read(ordersRepositoryProvider).deliveryReceiptLink(widget.orderId);
      if (mounted) {
        showLinkDialog(context, url,
            onShare: (channels) =>
                ref.read(ordersRepositoryProvider).deliveryReceiptShare(widget.orderId, channels));
      }
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final muted = mutedColor(context);
    final media = ref.watch(orderMediaProvider(widget.orderId)).value ?? const [];
    final cargo = media.where((m) => m.kind == 'cargo_photo').toList();
    final signatures = media.where((m) => m.kind == 'ack_signature').toList();
    final pod = media.where((m) => m.kind == 'pod_photo').toList();
    final receiverSigs = media.where((m) => m.kind == 'receiver_signature').toList();
    final type = o.delivery;
    final isCarrier =
        type == DeliveryType.thirdParty || type == DeliveryType.companyDispatched;
    final dispatched = o.dispatchStatus == DispatchStatus.dispatched ||
        o.dispatchStatus == DispatchStatus.delivered;
    final delivered = o.dispatchStatus == DispatchStatus.delivered;
    // Order managers and the assigned logistics executive can both operate delivery.
    final canOp = widget.canManage || widget.canDeliver;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle(context, 'Delivery'),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.truck, size: 18, color: muted),
                  const SizedBox(width: 10),
                  const Text('Type'),
                  const Spacer(),
                  Text(type?.label ?? 'Not set',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
              if (o.courierName != null) _kv(context, 'Courier', o.courierName!),
              if (o.transporterName != null) _kv(context, 'Transporter', o.transporterName!),
              if (o.transportNumber != null) _kv(context, 'Transport no.', o.transportNumber!),
              if (o.shippingAddress != null) _kv(context, 'Ship to', o.shippingAddress!),
              if (o.expectedDeliveryOn != null)
                _kv(context, 'Expected', formatDate(o.expectedDeliveryOn!)),
              if (o.dispatchedOn != null)
                _kv(context, 'Dispatched', formatDate(o.dispatchedOn!)),
              if (o.deliveredOn != null)
                _kv(context, 'Delivered', formatDate(o.deliveredOn!)),
              if (o.receivedBy != null) _kv(context, 'Received by', o.receivedBy!),
              if (canOp && !delivered) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy || widget.busy ? null : _setDelivery,
                    icon: const Icon(LucideIcons.settings2, size: 18),
                    label: Text(type == null ? 'Set delivery details' : 'Edit delivery details'),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Carrier flow: cargo photos + acknowledger signature gate dispatch.
        if (canOp && isCarrier && !dispatched) ...[
          const SizedBox(height: 12),
          _mediaBlock(
            title: 'Cargo photos (min 2)',
            items: cargo,
            onAdd: () => _uploadPhoto('cargo_photo'),
          ),
          const SizedBox(height: 12),
          _signatureBlock(
            signatures,
            kind: 'ack_signature',
            title: 'Acknowledger signature',
            hint: 'Capture the acknowledger’s signature.',
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: 'Mark dispatched',
            icon: LucideIcons.packageCheck,
            loading: widget.busy,
            onPressed: (cargo.length >= 2 && signatures.isNotEmpty && !_busy)
                ? _markDispatched
                : null,
          ),
          if (cargo.length < 2 || signatures.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Add at least 2 cargo photos and an acknowledger signature to dispatch.',
                  style: TextStyle(fontSize: 12.5, color: muted)),
            ),
        ],

        // Delivered confirmation: every delivery needs the customer/receiver's
        // signature (+ name on confirm); carrier deliveries also need ≥2 POD photos.
        if (canOp && !delivered && (type == DeliveryType.self || dispatched)) ...[
          const SizedBox(height: 12),
          if (isCarrier)
            _mediaBlock(
              title: 'Proof-of-delivery photos (min 2)',
              items: pod,
              onAdd: () => _uploadPhoto('pod_photo'),
            ),
          if (isCarrier) const SizedBox(height: 12),
          _signatureBlock(
            receiverSigs,
            kind: 'receiver_signature',
            title: 'Customer / receiver signature',
            hint: 'Capture the customer’s (receiver’s) signature.',
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: type == DeliveryType.self ? 'Confirm pickup / delivered' : 'Mark delivered',
            icon: LucideIcons.check,
            loading: widget.busy,
            onPressed: (type != null &&
                    (!isCarrier || pod.length >= 2) &&
                    receiverSigs.isNotEmpty &&
                    !_busy)
                ? _markDelivered
                : null,
          ),
          if ((isCarrier && pod.length < 2) || receiverSigs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  isCarrier
                      ? 'Add at least 2 proof-of-delivery photos and the receiver’s signature.'
                      : 'Capture the receiver’s signature to confirm.',
                  style: TextStyle(fontSize: 12.5, color: muted)),
            ),
        ],

        // Delivery receipt is available once delivery details exist.
        if (type != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _receiptPdf,
                  icon: const Icon(LucideIcons.fileText, size: 18),
                  label: const Text('Receipt PDF'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _receiptLink,
                  icon: const Icon(LucideIcons.link, size: 18),
                  label: const Text('Receipt link'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _mediaBlock({
    required String title,
    required List items,
    required VoidCallback onAdd,
  }) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600))),
              AppButton.ghost(
                label: 'Add',
                icon: LucideIcons.plus,
                size: AppButtonSize.sm,
                onPressed: _busy ? null : onAdd,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text('None yet.', style: AppText.small(context))
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final m in items)
                  _OrderThumb(orderId: widget.orderId, mediaId: m.id, size: 84),
              ],
            ),
        ],
      ),
    );
  }

  Widget _signatureBlock(
    List signatures, {
    required String kind,
    required String title,
    required String hint,
  }) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              AppButton.ghost(
                label: signatures.isEmpty ? 'Capture' : 'Redo',
                icon: LucideIcons.penTool,
                size: AppButtonSize.sm,
                onPressed: _busy ? null : () => _captureSignature(kind),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (signatures.isEmpty)
            Text(hint, style: AppText.small(context))
          else
            Container(
              height: 100,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadii.control),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              clipBehavior: Clip.antiAlias,
              child: _OrderThumb(
                  orderId: widget.orderId, mediaId: signatures.last.id, fit: BoxFit.contain),
            ),
        ],
      ),
    );
  }
}

// ============================ shared bits ============================
Widget _kv(BuildContext context, String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: mutedColor(context))),
          const SizedBox(width: 12),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

/// The shared document-share dialog. Shows the (already-minted) shareable [url]
/// with a Copy button. When [onShare] is supplied (the customer-facing docs),
/// it also offers "WhatsApp" and "Email" buttons that send the document to the
/// customer server-side and toast the per-channel result. When [onShare] is
/// null (dispatch note / purchase order) it stays copy-only.
void showLinkDialog(
  BuildContext context,
  String url, {
  Future<List<ShareResult>> Function(List<String>)? onShare,
}) {
  final messenger = ScaffoldMessenger.of(context);
  showDialog<void>(
    context: context,
    builder: (_) => _LinkDialog(url: url, onShare: onShare, messenger: messenger),
  );
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.url, required this.onShare, required this.messenger});
  final String url;
  final Future<List<ShareResult>> Function(List<String>)? onShare;
  final ScaffoldMessengerState messenger;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  String? _sending; // 'whatsapp' | 'email' | null while sending

  void _snack(String message) => widget.messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _share(String channel) async {
    setState(() => _sending = channel);
    try {
      final results = await widget.onShare!([channel]);
      for (final r in results) {
        _snack(r.ok
            ? 'Sent to customer on ${r.channelLabel}'
            : (r.detail ?? 'Could not send on ${r.channelLabel}'));
      }
    } on ApiError catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onShare = widget.onShare;
    return AlertDialog(
      title: Text(onShare != null ? 'Share document' : 'Shareable link'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(widget.url),
          if (onShare != null) ...[
            const SizedBox(height: 16),
            Text('Send this document to the customer',
                style: TextStyle(fontSize: 13, color: mutedColor(context))),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _sending != null ? null : () => _share('whatsapp'),
              icon: _sending == 'whatsapp'
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(LucideIcons.messageCircle, size: 18),
              label: const Text('WhatsApp'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _sending != null ? null : () => _share('email'),
              icon: _sending == 'email'
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(LucideIcons.mail, size: 18),
              label: const Text('Email'),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.url));
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Copy'),
        ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
      ],
    );
  }
}

/// Fetches an order-media item's bytes (authenticated) and renders it.
class _OrderThumb extends ConsumerWidget {
  const _OrderThumb({required this.orderId, required this.mediaId, this.size, this.fit = BoxFit.cover});
  final String orderId;
  final String mediaId;
  final double? size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final img = FutureBuilder<List<int>>(
      future: ref.read(ordersRepositoryProvider).mediaBytes(orderId, mediaId),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (!snap.hasData || snap.data!.isEmpty) {
          return Icon(LucideIcons.imageOff, color: mutedColor(context));
        }
        return Image.memory(Uint8List.fromList(snap.data!), fit: fit);
      },
    );
    if (size == null) return img;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.control),
      child: Container(
        width: size,
        height: size,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: img,
      ),
    );
  }
}

// ============================ sheets ============================
class _RecordPaymentSheet extends StatefulWidget {
  const _RecordPaymentSheet({required this.remaining});
  final double remaining;

  @override
  State<_RecordPaymentSheet> createState() => _RecordPaymentSheetState();
}

class _RecordPaymentSheetState extends State<_RecordPaymentSheet> {
  String _type = 'partial';
  final _amount = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final isFull = _type == 'full';
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Record payment',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Remaining ${formatMoney(widget.remaining)}',
              style: TextStyle(color: mutedColor(context))),
          const SizedBox(height: 14),
          LabeledField(
            label: 'Type',
            child: DropdownButtonFormField<String>(
              initialValue: _type,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: 'partial', child: Text('Partial')),
                DropdownMenuItem(value: 'full', child: Text('Full (settles balance)')),
              ],
              onChanged: (v) => setState(() => _type = v ?? 'partial'),
            ),
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Amount',
            child: TextFormField(
              controller: _amount,
              enabled: !isFull,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              decoration: InputDecoration(
                hintText: isFull ? formatMoney(widget.remaining) : 'Amount received',
              ),
            ),
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Date',
            child: InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _date = picked);
              },
              child: InputDecorator(
                decoration: const InputDecoration(),
                child: Text(formatDate(_date)),
              ),
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'Record',
            icon: LucideIcons.check,
            onPressed: () {
              final amt = isFull ? widget.remaining : (double.tryParse(_amount.text.trim()) ?? 0);
              if (!isFull && amt <= 0) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('Enter an amount')));
                return;
              }
              Navigator.of(context).pop({
                'payment_type': _type,
                'amount': amt,
                'paid_on': _ymd(_date),
              });
            },
          ),
        ],
      ),
    );
  }
}

class _SetDeliverySheet extends StatefulWidget {
  const _SetDeliverySheet({required this.order});
  final Order order;

  @override
  State<_SetDeliverySheet> createState() => _SetDeliverySheetState();
}

class _SetDeliverySheetState extends State<_SetDeliverySheet> {
  late DeliveryType _type;
  final _courier = TextEditingController();
  final _transporter = TextEditingController();
  final _transportNo = TextEditingController();
  DateTime? _expected;

  @override
  void initState() {
    super.initState();
    _type = widget.order.delivery ?? DeliveryType.self;
    _courier.text = widget.order.courierName ?? '';
    _transporter.text = widget.order.transporterName ?? '';
    _transportNo.text = widget.order.transportNumber ?? '';
    _expected = widget.order.expectedDeliveryOn;
  }

  @override
  void dispose() {
    _courier.dispose();
    _transporter.dispose();
    _transportNo.dispose();
    super.dispose();
  }

  String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final isThird = _type == DeliveryType.thirdParty;
    final isCompany = _type == DeliveryType.companyDispatched;
    final isCarrier = isThird || isCompany;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Delivery details',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Type',
              child: DropdownButtonFormField<DeliveryType>(
                initialValue: _type,
                isExpanded: true,
                items: [
                  for (final t in DeliveryType.values)
                    DropdownMenuItem(value: t, child: Text(t.label)),
                ],
                onChanged: (v) => setState(() => _type = v ?? _type),
              ),
            ),
            if (_type == DeliveryType.self)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Customer collects the goods — confirm pickup on the delivery step.',
                    style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
              ),
            if (isThird) ...[
              const SizedBox(height: 12),
              LabeledField(
                label: 'Courier name',
                child: TextFormField(controller: _courier),
              ),
            ],
            if (isCompany) ...[
              const SizedBox(height: 12),
              LabeledField(
                label: 'Transporter name',
                child: TextFormField(controller: _transporter),
              ),
            ],
            // Delivery address is captured at order creation and cannot be edited
            // here — shown read-only for reference across every delivery type.
            const SizedBox(height: 12),
            LabeledField(
              label: 'Delivery address (set at order creation)',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Builder(builder: (context) {
                  final addr = (widget.order.shippingAddress ?? '').trim();
                  return Text(
                    addr.isEmpty ? 'Not set' : addr,
                    style: TextStyle(color: addr.isEmpty ? mutedColor(context) : null),
                  );
                }),
              ),
            ),
            if (isCarrier) ...[
              const SizedBox(height: 12),
              LabeledField(
                label: 'Transport number',
                child: TextFormField(controller: _transportNo),
              ),
              const SizedBox(height: 12),
              LabeledField(
                label: 'Expected delivery',
                child: InkWell(
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _expected ?? now.add(const Duration(days: 3)),
                      firstDate: now,
                      lastDate: now.add(const Duration(days: 365)),
                    );
                    if (picked != null) setState(() => _expected = picked);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(),
                    child: Text(_expected == null ? 'Optional' : formatDate(_expected!)),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Save',
              icon: LucideIcons.check,
              onPressed: () {
                Navigator.of(context).pop({
                  'delivery_type': _type.wire,
                  if (isThird) 'courier_name': _courier.text.trim(),
                  if (isCompany) 'transporter_name': _transporter.text.trim(),
                  if (isCarrier) 'transport_number': _transportNo.text.trim(),
                  if (isCarrier && _expected != null) 'expected_delivery_on': _ymd(_expected!),
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DeliverConfirmSheet extends StatefulWidget {
  const _DeliverConfirmSheet();

  @override
  State<_DeliverConfirmSheet> createState() => _DeliverConfirmSheetState();
}

class _DeliverConfirmSheetState extends State<_DeliverConfirmSheet> {
  final _receivedBy = TextEditingController();
  final _damage = TextEditingController();
  final _remarks = TextEditingController();

  @override
  void dispose() {
    _receivedBy.dispose();
    _damage.dispose();
    _remarks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Delivery confirmation',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Received by',
              child: TextFormField(
                controller: _receivedBy,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Name of the person who received it'),
              ),
            ),
            const SizedBox(height: 12),
            LabeledField(
              label: 'Damage / shortage (optional)',
              child: TextFormField(controller: _damage, maxLines: 2),
            ),
            const SizedBox(height: 12),
            LabeledField(
              label: 'Customer remarks (optional)',
              child: TextFormField(controller: _remarks, maxLines: 2),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Confirm delivered',
              icon: LucideIcons.check,
              onPressed: () {
                if (_receivedBy.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(const SnackBar(content: Text('Enter who received it')));
                  return;
                }
                Navigator.of(context).pop({
                  'received_by': _receivedBy.text.trim(),
                  'damage_shortage_report': _damage.text.trim(),
                  'customer_remarks': _remarks.text.trim(),
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}
