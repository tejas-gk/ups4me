import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/installation_job.dart';
import '../../data/models/warranty_extension.dart';
import '../invoices/pdf_open.dart';
import 'amc_purchase_screen.dart';
import 'jobs_screen.dart' show slotLabel;

/// Progress rank of a status along the happy-path flow (used by the stepper).
int _rank(JobStatus s) {
  switch (s) {
    case JobStatus.assigned:
    case JobStatus.onHold:
    case JobStatus.cancelled:
      return 0;
    case JobStatus.siteVerified:
      return 1;
    case JobStatus.inProgress:
      return 2;
    case JobStatus.reportSubmitted:
      return 3;
    case JobStatus.completed:
      return 4;
  }
}

class JobDetailScreen extends ConsumerStatefulWidget {
  const JobDetailScreen({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends ConsumerState<JobDetailScreen> {
  bool _busy = false;

  Future<void> _run(
    Future<InstallationJob> Function() action,
    String okMessage,
  ) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(jobProvider(widget.jobId));
      await ref.read(jobsProvider.notifier).refresh();
      ref.invalidate(warrantiesProvider); // completing a job registers a warranty
      _toast(okMessage);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Navigate to a child step, then refresh the detail when it returns.
  Future<void> _openStep(String suffix) async {
    await context.push('/jobs/${widget.jobId}/$suffix');
    ref.invalidate(jobProvider(widget.jobId));
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(jobProvider(widget.jobId));
    final job = async.value;
    final actions = job == null
        ? const <Widget>[]
        : _actions(job).where((w) => w is! SizedBox).toList();
    return Scaffold(
      appBar: HeroAppBar(
        leading: detailBackLeading(context),
        title: const Text('Installation'),
        lip: job == null,
      ),
      bottomNavigationBar: actions.isEmpty ? null : _ActionBar(children: actions),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: e.toString(),
          onRetry: () => ref.invalidate(jobProvider(widget.jobId)),
        ),
        data: (job) => _content(context, job),
      ),
    );
  }

  Widget _content(BuildContext context, InstallationJob job) {
    return ListView(
      padding: kListPadding.copyWith(top: 0),
      children: [
        FullBleed(
          child: HeroBand(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HeroPill(label: job.status.label, dot: heroDotFor(job.status.tone)),
                const SizedBox(height: 12),
                Text(
                  job.customer.name,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                    height: 1.1,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if ((job.productName ?? '').isNotEmpty) job.productName!,
                    'Installation',
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 20),
                _HeroProgress(job: job),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        AppCard(
          child: Column(
            children: [
              _DetailRow(icon: LucideIcons.calendarClock, label: 'Time slot', value: slotLabel(job)),
              if ((job.effectiveSiteAddress ?? '').isNotEmpty)
                _DetailRow(icon: LucideIcons.mapPin, label: 'Site', value: job.effectiveSiteAddress!),
              if ((job.customer.phone ?? '').isNotEmpty)
                _DetailRow(icon: LucideIcons.phone, label: 'Customer phone', value: job.customer.phone!),
              if ((job.invoiceNumber ?? '').isNotEmpty)
                _DetailRow(icon: LucideIcons.receipt, label: 'Invoice', value: job.invoiceNumber!),
              _DetailRow(
                icon: LucideIcons.package,
                label: 'Product',
                value: (job.productName ?? '').isNotEmpty ? job.productName! : '—',
                last: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SectionHeader('Steps'),
        const SizedBox(height: 12),
        _ProgressStepper(job: job),
        if (job.status == JobStatus.reportSubmitted ||
            job.status == JobStatus.completed) ...[
          const SizedBox(height: 20),
          _WarrantySection(job: job),
          const SizedBox(height: 20),
          _AmcSection(job: job),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  List<Widget> _actions(InstallationJob job) {
    switch (job.status) {
      case JobStatus.assigned:
        return [
          PrimaryButton(
            label: 'Open site checklist',
            icon: LucideIcons.clipboardCheck,
            onPressed: () => _openStep('checklist'),
          ),
        ];
      case JobStatus.siteVerified:
        return [
          PrimaryButton(
            label: 'Begin installation',
            icon: LucideIcons.wrench,
            loading: _busy,
            onPressed: () => _run(
              () => ref.read(installationsRepositoryProvider).begin(job.id),
              'Installation started',
            ),
          ),
          const SizedBox(height: 10),
          _SecondaryButton(
            label: 'Review checklist',
            icon: LucideIcons.clipboardList,
            onPressed: _busy ? null : () => _openStep('checklist'),
          ),
        ];
      case JobStatus.inProgress:
        return [
          PrimaryButton(
            label: 'Fill commissioning report',
            icon: LucideIcons.fileText,
            onPressed: () => _openStep('report'),
          ),
          const SizedBox(height: 10),
          _SecondaryButton(
            label: 'Put on hold',
            icon: LucideIcons.pause,
            onPressed: _busy
                ? null
                : () => _run(
                      () => ref.read(installationsRepositoryProvider).hold(job.id),
                      'Job put on hold',
                    ),
          ),
        ];
      case JobStatus.reportSubmitted:
        return [
          PrimaryButton(
            label: 'Complete installation',
            icon: LucideIcons.check,
            loading: _busy,
            onPressed: () => _run(
              () => ref.read(installationsRepositoryProvider).complete(job.id),
              'Installation completed',
            ),
          ),
          const SizedBox(height: 10),
          _SecondaryButton(
            label: 'Edit report',
            icon: LucideIcons.pencil,
            onPressed: _busy ? null : () => _openStep('report'),
          ),
        ];
      case JobStatus.onHold:
        return [
          PrimaryButton(
            label: 'Resume job',
            icon: LucideIcons.play,
            loading: _busy,
            onPressed: () => _run(
              () => ref.read(installationsRepositoryProvider).start(job.id),
              'Job resumed',
            ),
          ),
        ];
      case JobStatus.completed:
      case JobStatus.cancelled:
        return const [];
    }
  }
}

/// Vertical stepper of the four on-site milestones with done/current/upcoming.
class _ProgressStepper extends StatelessWidget {
  const _ProgressStepper({required this.job});
  final InstallationJob job;

  @override
  Widget build(BuildContext context) {
    final rank = _rank(job.status);
    final held = job.status == JobStatus.onHold;
    final steps = <({String title, String subtitle, IconData icon, int reached})>[
      (
        title: 'Site checklist',
        subtitle: job.checklistTotal > 0
            ? '${job.checklistDone}/${job.checklistTotal} checks done'
            : 'Verify the site before installing',
        icon: LucideIcons.clipboardCheck,
        reached: 1,
      ),
      (
        title: 'Install & commission',
        subtitle: 'Mount, wire and power up the unit',
        icon: LucideIcons.wrench,
        reached: 2,
      ),
      (
        title: 'Commissioning report',
        subtitle: 'Installed products + readings',
        icon: LucideIcons.fileText,
        reached: 3,
      ),
      (
        title: 'Warranty & AMC',
        subtitle: 'Register warranty, sell AMC, complete',
        icon: LucideIcons.shieldCheck,
        reached: 4,
      ),
    ];

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            _StepTile(
              step: steps[i],
              done: rank >= steps[i].reached,
              current: !held && rank == steps[i].reached - 1,
              isLast: i == steps.length - 1,
            ),
        ],
      ),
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
    final p = paletteOf(context);
    final accent = Theme.of(context).colorScheme.primary;
    final muted = mutedColor(context);

    final Color railColor = done ? accent : p.input;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: done ? accent : (current ? p.accent : p.muted),
                  borderRadius: BorderRadius.circular(10),
                  border: current ? Border.all(color: accent, width: 2) : null,
                ),
                child: Icon(
                  done ? LucideIcons.check : step.icon,
                  size: 16,
                  color: done ? Colors.white : (current ? accent : muted),
                ),
              ),
              if (!isLast)
                Expanded(child: Container(width: 2, color: railColor)),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: isLast ? 8 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: current ? FontWeight.w800 : FontWeight.w700,
                      color: (done || current) ? null : muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(step.subtitle, style: TextStyle(fontSize: 12.5, color: muted)),
                ],
              ),
            ),
          ),
          if (current)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: AppBadge(label: 'Now'),
            ),
        ],
      ),
    );
  }
}

/// Warranty section: register base warranties, request extensions, show approval.
class _WarrantySection extends ConsumerStatefulWidget {
  const _WarrantySection({required this.job});
  final InstallationJob job;
  @override
  ConsumerState<_WarrantySection> createState() => _WarrantySectionState();
}

class _WarrantySectionState extends ConsumerState<_WarrantySection> {
  bool _busy = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _register() async {
    setState(() => _busy = true);
    try {
      await ref.read(installationsRepositoryProvider).registerWarranties(widget.job.id);
      ref.invalidate(jobProvider(widget.job.id));
      _toast('Warranties registered');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestExtension() async {
    final selected = <String>{};
    final monthsCtrl = TextEditingController(text: '36');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Request extended warranty',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final w in widget.job.warranties)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: selected.contains(w.id),
                  onChanged: (v) => setSheet(() =>
                      v == true ? selected.add(w.id) : selected.remove(w.id)),
                  title: Text(w.productName ?? 'Product'),
                  subtitle: Text('Currently ${w.totalMonths} months'),
                ),
              const SizedBox(height: 8),
              LabeledField(
                label: 'New total duration (months)',
                child: TextField(
                  controller: monthsCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Send for approval',
                icon: LucideIcons.send,
                onPressed: () {
                  if (selected.isEmpty) {
                    _toast('Select at least one product');
                    return;
                  }
                  Navigator.of(ctx).pop(true);
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(installationsRepositoryProvider).requestExtension(
            widget.job.id,
            warrantyIds: selected.toList(),
            totalMonths: int.tryParse(monthsCtrl.text.trim()) ?? 24,
          );
      ref.invalidate(jobExtensionsProvider(widget.job.id));
      _toast('Extension request sent to finance/HO');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final extensions = ref.watch(jobExtensionsProvider(job.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Warranty',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (job.warranties.isEmpty)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Register the base warranty for each installed product.',
                    style: TextStyle(color: mutedColor(context))),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: 'Register warranty',
                    icon: LucideIcons.shieldCheck,
                    loading: _busy,
                    onPressed: _register,
                  ),
                ),
              ],
            ),
          )
        else ...[
          AppCard(
            child: Column(
              children: [
                for (final w in job.warranties)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(LucideIcons.shieldCheck, size: 16, color: mutedColor(context)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(w.productName ?? 'Product')),
                        Text('${w.totalMonths} mo',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (w.extendedMonths > 0)
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: AppBadge(label: 'Extended', variant: BadgeVariant.accent),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: AppButton.outline(
              label: 'Request extended warranty',
              icon: LucideIcons.shieldPlus,
              onPressed: _busy ? null : _requestExtension,
            ),
          ),
          extensions.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (list) => Column(
              children: [
                for (final r in list) _extensionRow(r),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _extensionRow(WarrantyExtensionRequest r) {
    final tone = r.isApproved
        ? StatusTone.success
        : (r.status == 'rejected' ? StatusTone.danger : StatusTone.warning);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(child: Text('Extension to ${r.totalMonths} months')),
            StatusPill(label: r.status, tone: tone),
            if (r.isApproved && r.invoiceId != null)
              IconButton(
                tooltip: 'Invoice PDF',
                onPressed: () => openInvoicePdf(context, ref,
                    invoiceId: r.invoiceId!, number: 'warranty'),
                icon: const Icon(LucideIcons.fileText, size: 18),
              ),
          ],
        ),
      ),
    );
  }
}

/// AMC section: sell an AMC from a configured plan (technician, no approval).
class _AmcSection extends ConsumerWidget {
  const _AmcSection({required this.job});
  final InstallationJob job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('AMC',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: AppButton.outline(
            label: 'Sell an AMC',
            icon: LucideIcons.calendarCheck,
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => AmcPurchaseScreen(customerId: job.customer.id),
            )),
          ),
        ),
      ],
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.label, required this.icon, this.onPressed});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AppButton.secondary(
        label: label,
        icon: icon,
        onPressed: onPressed,
        expand: true,
      );
}

/// The four on-site milestones, for the hero progress line.
const _stepTitles = [
  'Site checklist',
  'Install & commission',
  'Commissioning report',
  'Warranty & AMC',
];

/// "Step 2 of 4 · Install & commission" progress bar on the teal hero.
class _HeroProgress extends StatelessWidget {
  const _HeroProgress({required this.job});
  final InstallationJob job;

  @override
  Widget build(BuildContext context) {
    final rank = _rank(job.status);
    if (job.status == JobStatus.completed) {
      return const ProgressLine(value: 1, label: 'All steps done', onHero: true);
    }
    final step = rank.clamp(0, 3);
    return ProgressLine(
      value: rank / 4,
      label: job.status == JobStatus.onHold ? 'On hold' : 'Step ${step + 1} of 4',
      trailing: _stepTitles[step],
      onHero: true,
    );
  }
}

/// Sticky bottom action bar: the job's primary CTA with any secondary action
/// stacked beneath, on a raised white sheet.
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: p.isDark ? Border(top: BorderSide(color: p.border)) : null,
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(15, 35, 32, 0.08),
            blurRadius: 28,
            offset: Offset(0, -8),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        14 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            children[i],
          ],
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
