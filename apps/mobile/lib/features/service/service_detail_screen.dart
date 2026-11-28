import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/role.dart';
import '../../data/models/service_request.dart';
import '../../data/models/spare_part.dart';
import '../activity/activity_screen.dart';
import '../invoices/pdf_open.dart';
import '../orders/order_detail_screen.dart' show showLinkDialog;
import 'service_assign_screen.dart';
import 'service_checklist_screen.dart';
import 'service_finalize_screen.dart';
import 'spare_part_request_screen.dart';
import 'spare_part_return_screen.dart';

/// Progress rank of a status along the new service flow (used by the stepper).
int _rank(ServiceStatus s) {
  switch (s) {
    case ServiceStatus.open:
    case ServiceStatus.cancelled:
      return 0;
    case ServiceStatus.assigned:
      return 1;
    case ServiceStatus.inspectionPending:
    case ServiceStatus.waitingApproval:
    case ServiceStatus.partsPending:
    case ServiceStatus.inProgress:
      return 2;
    case ServiceStatus.completed:
    case ServiceStatus.closed:
      return 3;
  }
}

class ServiceDetailScreen extends ConsumerStatefulWidget {
  const ServiceDetailScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<ServiceDetailScreen> createState() => _ServiceDetailScreenState();
}

class _ServiceDetailScreenState extends ConsumerState<ServiceDetailScreen> {
  bool _busy = false;

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<ServiceRequest> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      _invalidate();
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _invalidate() {
    ref.invalidate(serviceProvider(widget.requestId));
    ref.read(servicesProvider.notifier).refresh();
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => screen));
    _invalidate();
  }

  Future<void> _openReport() async {
    await context.push('/services/${widget.requestId}/report');
    _invalidate();
    ref.invalidate(serviceReportProvider(widget.requestId));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(serviceProvider(widget.requestId));
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Service request'),
        lip: !async.hasValue,
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(serviceProvider(widget.requestId)),
        ),
        data: (req) => _content(context, req),
      ),
    );
  }

  Widget _content(BuildContext context, ServiceRequest req) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        DetailHero(
          title: req.customer.name,
          subtitle: req.serviceNumber,
          status: req.status.label,
          tone: req.status.tone,
        ),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 6, children: [
          StatusPill(label: '${req.priority.label} priority', tone: req.priority.tone),
          _coveragePill(req.coverageType, req.warrantyCoverage),
        ]),
        const SizedBox(height: 16),

        // Request
        AppCard(
          child: Column(children: [
            _DetailRow(icon: LucideIcons.wrench, label: 'Service type', value: req.serviceType.label),
            _DetailRow(icon: LucideIcons.radio, label: 'Source', value: req.requestSource.label),
            if ((req.serviceCategory ?? '').isNotEmpty)
              _DetailRow(icon: LucideIcons.tag, label: 'Category', value: req.serviceCategory!),
            _DetailRow(
              icon: LucideIcons.messageSquare,
              label: 'Complaint',
              value: (req.complaint ?? '').isNotEmpty ? req.complaint! : '—',
              last: true,
            ),
          ]),
        ),

        // Products under service
        if (req.items.isNotEmpty) ...[
          const SizedBox(height: 14),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _cardLabel(context, 'Products under service'),
              const SizedBox(height: 8),
              for (final it in req.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Icon(LucideIcons.package, size: 15, color: mutedColor(context)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(it.description)),
                    Text('×${it.quantity}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ),
            ]),
          ),
        ],

        // Coverage & charge
        const SizedBox(height: 14),
        AppCard(
          child: Column(children: [
            _DetailRow(
              icon: LucideIcons.shield,
              label: 'Coverage',
              value: switch (req.coverageType) {
                'warranty' => switch (req.warrantyCoverage) {
                    'offsite' => 'Warranty – Offsite (unit brought in, no labour charge)',
                    'onsite' => 'Warranty – Onsite (technician visit, no labour charge)',
                    _ => 'Under warranty (no labour charge)',
                  },
                'amc' => 'Under AMC (no labour charge)',
                _ => 'Chargeable',
              },
            ),
            _DetailRow(
              icon: LucideIcons.receipt,
              label: 'Labour charge',
              value: formatMoney(req.serviceCharge ?? 0),
            ),
            _DetailRow(
              icon: LucideIcons.package,
              label: 'Parts cost',
              value: formatMoney(req.partsCost ?? 0),
              last: true,
            ),
          ]),
        ),

        // Service location & contact
        if ((req.serviceAddress ?? '').isNotEmpty ||
            (req.contactName ?? '').isNotEmpty ||
            (req.contactPhone ?? '').isNotEmpty) ...[
          const SizedBox(height: 14),
          AppCard(
            child: Column(children: [
              if ((req.serviceAddress ?? '').isNotEmpty)
                _DetailRow(icon: LucideIcons.mapPin, label: 'Address', value: req.serviceAddress!),
              if ((req.contactName ?? '').isNotEmpty)
                _DetailRow(icon: LucideIcons.user, label: 'Contact', value: req.contactName!),
              if ((req.contactPhone ?? '').isNotEmpty)
                _DetailRow(icon: LucideIcons.phone, label: 'Phone', value: req.contactPhone!, last: true),
            ]),
          ),
        ],

        // Assignment
        if (req.technician != null || req.scheduledAt != null) ...[
          const SizedBox(height: 14),
          AppCard(
            child: Column(children: [
              _DetailRow(
                icon: LucideIcons.userCheck,
                label: 'Technician',
                value: req.technician?.fullName ?? 'Unassigned',
                last: req.scheduledAt == null,
              ),
              if (req.scheduledAt != null)
                _DetailRow(
                  icon: LucideIcons.calendarClock,
                  label: 'Visit slot',
                  value: formatDateTime(req.scheduledAt),
                  last: true,
                ),
            ]),
          ),
        ],

        // Spare parts
        const SizedBox(height: 14),
        _spareParts(req),

        // Invoice & summary
        if (req.invoiceId != null) ...[
          const SizedBox(height: 14),
          _invoiceCard(req),
        ],

        const SizedBox(height: 20),
        Text('Service progress',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        _ProgressStepper(status: req.status),

        const SizedBox(height: 20),
        ..._actions(req),
        const SizedBox(height: 20),
        ActivityButton(resourceType: 'service', resourceId: req.id),
      ],
    );
  }

  // --- Spare parts card ---
  Widget _spareParts(ServiceRequest req) {
    final role = ref.watch(sessionProvider).value?.role;
    final isTech = role == Role.technician || role == Role.admin;
    final isManager = role == Role.serviceManager || role == Role.admin || role == Role.customerSupport;
    final async = ref.watch(sparePartRequestsProvider(req.id));
    final repo = ref.read(sparePartsRepositoryProvider);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _cardLabel(context, 'Spare parts'),
          const Spacer(),
          if (isTech && _canWork(req.status))
            AppButton.ghost(
              label: 'Request',
              icon: LucideIcons.plus,
              size: AppButtonSize.sm,
              onPressed: () => _push(SparePartRequestScreen(
                serviceId: req.id,
                coverageType: req.coverageType,
              )),
            ),
        ]),
        const SizedBox(height: 6),
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          ),
          error: (e, _) => Text('Could not load spare parts', style: AppText.small(context)),
          data: (list) {
            if (list.isEmpty) {
              return Text('No spare parts requested.', style: AppText.small(context));
            }
            return Column(
              children: [for (final r in list) _spareRow(req, r, isManager, repo)],
            );
          },
        ),
        if (isTech && _canWork(req.status)) ...[
          const SizedBox(height: 10),
          AppButton.outline(
            label: 'Return faulty part',
            icon: LucideIcons.packageX,
            expand: true,
            onPressed: () => _push(SparePartReturnScreen(serviceId: req.id)),
          ),
        ],
      ]),
    );
  }

  Widget _spareRow(ServiceRequest req, SparePartRequest r, bool isManager, dynamic repo) {
    final busy = _busy;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('${r.items.length} part(s) · ${formatMoney(r.total)}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            StatusPill(label: r.status.label, tone: r.status.tone),
          ]),
          for (final it in r.items)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• ${it.quantity}× ${it.productName}', style: AppText.small(context)),
            ),
          if (isManager && r.status == SparePartStatus.pending) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: AppButton.outline(
                  label: 'Reject',
                  size: AppButtonSize.sm,
                  onPressed: busy
                      ? null
                      : () => _runVoid(() => repo.decide(r.id, false), 'Rejected', req.id),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PrimaryButton(
                  label: 'Approve',
                  onPressed: busy
                      ? null
                      : () => _runVoid(() => repo.decide(r.id, true), 'Approved', req.id),
                ),
              ),
            ]),
          ] else if (isManager && r.status == SparePartStatus.approved) ...[
            const SizedBox(height: 8),
            PrimaryButton(
              label: 'Fulfil from stock',
              icon: LucideIcons.packageCheck,
              onPressed: busy ? null : () => _runVoid(() => repo.fulfill(r.id), 'Parts issued', req.id),
            ),
          ] else if (r.status == SparePartStatus.pending) ...[
            const SizedBox(height: 6),
            AppButton.outline(
              label: 'Cancel request',
              size: AppButtonSize.sm,
              onPressed: busy ? null : () => _runVoid(() => repo.cancel(r.id), 'Cancelled', req.id),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _runVoid(Future<void> Function() action, String ok, String serviceId) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(sparePartRequestsProvider(serviceId));
      ref.invalidate(serviceProvider(serviceId));
      _toast(ok);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --- Invoice & summary ---
  Widget _invoiceCard(ServiceRequest req) {
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _cardLabel(context, 'Documents'),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(LucideIcons.receipt),
          title: const Text('Service invoice'),
          subtitle: Text(req.invoiceNumber ?? 'Generated', style: AppText.small(context)),
          trailing: const Icon(LucideIcons.download, size: 18),
          onTap: () => openInvoicePdf(context, ref,
              invoiceId: req.invoiceId!, number: req.invoiceNumber ?? req.serviceNumber),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(LucideIcons.fileText),
          title: const Text('Service summary'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Download',
                icon: const Icon(LucideIcons.download, size: 18),
                onPressed: () async {
                  _toast('Preparing summary…');
                  try {
                    final bytes = await ref.read(serviceRepositoryProvider).summaryPdf(req.id);
                    if (!mounted) return;
                    await openPdfBytes(context, bytes, '${req.serviceNumber}-summary');
                  } on ApiError catch (e) {
                    _toast(e.message);
                  }
                },
              ),
              IconButton(
                tooltip: 'Share',
                icon: const Icon(LucideIcons.link, size: 18),
                onPressed: () async {
                  try {
                    final url = await ref.read(serviceRepositoryProvider).summaryLink(req.id);
                    if (!mounted) return;
                    showLinkDialog(context, url,
                        onShare: (channels) =>
                            ref.read(serviceRepositoryProvider).summaryShare(req.id, channels));
                  } on ApiError catch (e) {
                    _toast(e.message);
                  }
                },
              ),
            ],
          ),
        ),
      ]),
    );
  }

  bool _canWork(ServiceStatus s) =>
      s == ServiceStatus.assigned ||
      s == ServiceStatus.inProgress ||
      s == ServiceStatus.inspectionPending ||
      s == ServiceStatus.partsPending ||
      s == ServiceStatus.waitingApproval;

  List<Widget> _actions(ServiceRequest req) {
    final role = ref.watch(sessionProvider).value?.role;
    final isTech = role == Role.technician || role == Role.admin;
    final isManager = role == Role.serviceManager || role == Role.admin || role == Role.customerSupport;
    final repo = ref.read(serviceRepositoryProvider);
    final report = ref.watch(serviceReportProvider(req.id)).value;
    final reportDone = report?.commissionedAt != null;

    List<Widget> gap(List<Widget> items) => [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            items[i],
          ],
        ];

    // Cost-override approval gate (service manager).
    if (req.overrideStatus == 'pending') {
      if (isManager) {
        return gap([
          PrimaryButton(
            label: 'Approve override ${formatMoney(req.overrideAmount ?? 0)}',
            icon: LucideIcons.check,
            loading: _busy,
            onPressed: () => _run(() => repo.decideOverride(req.id, true), 'Override approved'),
          ),
          AppButton.outline(
            label: 'Reject override',
            icon: LucideIcons.x,
            expand: true,
            onPressed: _busy ? null : () => _run(() => repo.decideOverride(req.id, false), 'Override rejected'),
          ),
        ]);
      }
      return [
        _InfoBanner(
          icon: LucideIcons.clock,
          text: 'Cost override of ${formatMoney(req.overrideAmount ?? 0)} awaiting approval.',
        ),
      ];
    }

    switch (req.status) {
      case ServiceStatus.open:
        return gap([
          if (isManager)
            PrimaryButton(
              label: 'Assign technician',
              icon: LucideIcons.userPlus,
              onPressed: () => _push(ServiceAssignScreen(request: req)),
            ),
          if (isManager)
            AppButton.outline(
              label: 'Cancel request',
              icon: LucideIcons.x,
              expand: true,
              onPressed: _busy ? null : () => _run(() => repo.cancel(req.id), 'Request cancelled'),
            ),
        ]);
      case ServiceStatus.assigned:
      case ServiceStatus.inspectionPending:
      case ServiceStatus.waitingApproval:
      case ServiceStatus.partsPending:
      case ServiceStatus.inProgress:
        return gap([
          if (isTech)
            PrimaryButton(
              label: 'Service checklist',
              icon: LucideIcons.clipboardCheck,
              onPressed: () => _push(ServiceChecklistScreen(serviceId: req.id)),
            ),
          if (isTech)
            AppButton.outline(
              label: reportDone ? 'Edit commissioning report' : 'Commissioning report',
              icon: LucideIcons.clipboardList,
              expand: true,
              onPressed: _openReport,
            ),
          if (isTech && reportDone)
            PrimaryButton(
              label: 'Finalize & invoice',
              icon: LucideIcons.receipt,
              onPressed: () => _push(ServiceFinalizeScreen(serviceId: req.id)),
            ),
          if (isManager)
            AppButton.outline(
              label: 'Reassign technician',
              icon: LucideIcons.userCog,
              expand: true,
              onPressed: _busy ? null : () => _push(ServiceAssignScreen(request: req)),
            ),
        ]);
      case ServiceStatus.completed:
        return gap([
          if (isManager || isTech)
            PrimaryButton(
              label: 'Close ticket',
              icon: LucideIcons.archive,
              loading: _busy,
              onPressed: () => _run(() => repo.close(req.id), 'Ticket closed'),
            ),
        ]);
      case ServiceStatus.closed:
      case ServiceStatus.cancelled:
        return const [];
    }
  }

  Widget _coveragePill(String coverage, String? warrantyCoverage) => StatusPill(
        label: switch (coverage) {
          'warranty' => switch (warrantyCoverage) {
              'offsite' => 'Warranty – Offsite',
              'onsite' => 'Warranty – Onsite',
              _ => 'Warranty',
            },
          'amc' => 'AMC',
          _ => 'Chargeable',
        },
        tone: coverage == 'none' ? StatusTone.info : StatusTone.success,
      );

  Widget _cardLabel(BuildContext context, String text) => Text(
        text.toUpperCase(),
        style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: mutedColor(context)),
      );
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppStatus.foreground(StatusTone.warning, dark);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadii.tile),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ]),
    );
  }
}

/// Vertical stepper of the service milestones with done/current/upcoming.
class _ProgressStepper extends StatelessWidget {
  const _ProgressStepper({required this.status});
  final ServiceStatus status;

  @override
  Widget build(BuildContext context) {
    final rank = _rank(status);
    final side = status == ServiceStatus.cancelled;
    final steps = <({String title, String subtitle, IconData icon, int reached})>[
      (title: 'Assigned', subtitle: 'Technician takes the ticket', icon: LucideIcons.userCheck, reached: 1),
      (title: 'On-site work', subtitle: 'Checklist + commissioning report', icon: LucideIcons.wrench, reached: 2),
      (title: 'Completed', subtitle: 'Invoice issued, ticket closed', icon: LucideIcons.checkCheck, reached: 3),
    ];
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(children: [
        for (var i = 0; i < steps.length; i++)
          _StepTile(
            step: steps[i],
            done: rank >= steps[i].reached,
            current: !side && rank == steps[i].reached - 1,
            isLast: i == steps.length - 1,
          ),
      ]),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.step,
    required this.done,
    required this.current,
    required this.isLast,
  });

  final ({String title, String subtitle, IconData icon, int reached}) step;
  final bool done;
  final bool current;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final success = AppStatus.foreground(StatusTone.success, dark);
    final muted = mutedColor(context);

    final Color nodeColor = done ? success : (current ? accent : muted.withValues(alpha: 0.35));
    final Color railColor = done ? success.withValues(alpha: 0.5) : muted.withValues(alpha: 0.2);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: nodeColor.withValues(alpha: done || current ? 0.16 : 0.08),
                shape: BoxShape.circle,
                border: Border.all(color: nodeColor, width: current ? 2 : 1),
              ),
              child: Icon(done ? LucideIcons.check : step.icon, size: 15, color: nodeColor),
            ),
            if (!isLast) Expanded(child: Container(width: 2, color: railColor)),
          ]),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: isLast ? 8 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(step.title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: current ? FontWeight.w700 : FontWeight.w600,
                        color: (done || current) ? null : muted,
                      )),
                  const SizedBox(height: 2),
                  Text(step.subtitle, style: TextStyle(fontSize: 12.5, color: muted)),
                ],
              ),
            ),
          ),
          if (current)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: StatusPill(label: 'Now', tone: StatusTone.info),
            ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) =>
      DetailRow(icon: icon, label: label, value: value, last: last);
}
