import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/installation_job.dart';
import '../../data/models/invoice.dart';
import 'technician_picker_screen.dart';

/// Schedule (or reschedule) the installation for an order — a technician job
/// whose products come from the order's invoice lines (no manual product entry).
/// The assigner picks products, a date/time slot, and the technician (search +
/// workload + auto-assign). When [job] is supplied the screen runs in reschedule
/// mode: it pre-fills from the existing job and posts to the reschedule endpoint.
/// SOW §5/§7.
class OrderScheduleScreen extends ConsumerStatefulWidget {
  const OrderScheduleScreen({super.key, required this.orderId, this.job});
  final String orderId;

  /// Non-null → reschedule an existing (not-yet-started) job.
  final InstallationJob? job;

  bool get isReschedule => job != null;

  @override
  ConsumerState<OrderScheduleScreen> createState() => _OrderScheduleScreenState();
}

class _OrderScheduleScreenState extends ConsumerState<OrderScheduleScreen> {
  final _site = TextEditingController();
  TechnicianChoice? _tech;
  DateTime? _slot;
  final Map<String, int> _selected = {};
  bool _saving = false;

  /// "Same as shipping address" toggle. Null until first initialised from the
  /// loaded order (see [build]); when true the site mirrors the order's
  /// shipping address and the field is read-only.
  bool? _sameAsShipping;
  bool _shipInit = false;

  @override
  void initState() {
    super.initState();
    // Reschedule mode: pre-fill from the existing job.
    final job = widget.job;
    if (job != null) {
      _slot = job.slotStart;
      _site.text = (job.effectiveSiteAddress ?? '').trim();
      if (job.technicianId != null) {
        _tech = TechnicianChoice(
          id: job.technicianId,
          name: job.technicianName ?? 'Current technician',
        );
      }
      for (final it in job.items) {
        final pid = it.productId;
        if (pid != null && pid.isNotEmpty) _selected[pid] = it.quantity;
      }
    }
  }

  @override
  void dispose() {
    _site.dispose();
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _pickTechnician() async {
    final choice = await Navigator.of(context).push<TechnicianChoice>(
      MaterialPageRoute(builder: (_) => TechnicianPickerScreen(orderId: widget.orderId)),
    );
    if (choice != null && mounted) setState(() => _tech = choice);
  }

  Future<void> _pickSlot() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _slot ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_slot ?? now.add(const Duration(hours: 1))),
    );
    if (!mounted) return;
    setState(() => _slot = DateTime(
          date.year,
          date.month,
          date.day,
          time?.hour ?? 10,
          time?.minute ?? 0,
        ));
  }

  Future<void> _save() async {
    if (_selected.isEmpty) {
      _toast('Select at least one product from the invoice');
      return;
    }
    if (_slot == null) {
      _toast('Pick a date and time');
      return;
    }
    setState(() => _saving = true);
    final site = _site.text.trim();
    final items = [
      for (final e in _selected.entries) {'product_id': e.key, 'quantity': e.value},
    ];
    try {
      if (widget.isReschedule) {
        await ref.read(installationsRepositoryProvider).reschedule(
              widget.job!.id,
              // null technician → left unchanged on the job.
              technicianId: _tech?.id,
              slotStart: _slot!.toUtc().toIso8601String(),
              siteAddress: site.isNotEmpty ? site : null,
              items: items,
            );
      } else {
        await ref.read(ordersRepositoryProvider).scheduleInstallation(widget.orderId, {
          // null technician → backend auto-assigns the least-loaded one.
          if (_tech?.id != null) 'technician_id': _tech!.id,
          'slot_start': _slot!.toUtc().toIso8601String(),
          if (site.isNotEmpty) 'site_address': site,
          'items': items,
        });
      }
      if (!mounted) return;
      _toast(widget.isReschedule ? 'Installation rescheduled' : 'Installation scheduled');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoicesAsync = ref.watch(invoicesForOrderProvider(widget.orderId));
    final invoices = invoicesAsync.value ?? const <Invoice>[];
    Invoice? live;
    for (final i in invoices) {
      if (i.status.wire != 'cancelled') {
        live = i;
        break;
      }
    }
    final lines = (live?.lines ?? []).where((l) => (l.productId ?? '').isNotEmpty).toList();

    // The order carries the shipping address that the site can mirror (ITEM 10).
    final order = ref.watch(orderProvider(widget.orderId)).value;
    final shipping = (order?.shippingAddress ?? '').trim();
    final hasShipping = shipping.isNotEmpty;
    // One-time init once the order has loaded: default "same as shipping" checked
    // when a shipping address exists and we aren't overriding a distinct site.
    if (order != null && !_shipInit) {
      _shipInit = true;
      final currentSite = _site.text.trim();
      final defaultChecked = hasShipping &&
          (currentSite.isEmpty || currentSite == shipping);
      _sameAsShipping = defaultChecked;
      if (defaultChecked) _site.text = shipping;
    }
    final sameAsShipping = _sameAsShipping ?? false;

    return Scaffold(
      appBar: HeroAppBar(
          title: Text(widget.isReschedule ? 'Reschedule installation' : 'Schedule installation')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        children: [
          Text('Products to install',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Selected from the order’s invoice — no manual entry.',
              style: TextStyle(color: mutedColor(context), fontSize: 13)),
          const SizedBox(height: 8),
          if (invoicesAsync.isLoading && invoices.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
          else if (live == null)
            _infoCard(context, 'Generate the GST invoice for this order before scheduling installation.')
          else if (lines.isEmpty)
            _infoCard(context, 'The invoice has no catalog products to install.')
          else
            for (final l in lines) _lineTile(context, l),
          const SizedBox(height: 16),
          LabeledField(
            label: 'Technician',
            child: AppCard(
              padding: const EdgeInsets.all(6),
              onTap: _pickTechnician,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                leading: Icon(LucideIcons.hardHat, size: 20, color: mutedColor(context)),
                title: Text(_tech?.name ?? 'Choose or auto-assign'),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
              ),
            ),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: 'Date & time',
            child: AppCard(
              padding: const EdgeInsets.all(6),
              onTap: _pickSlot,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                leading: Icon(LucideIcons.calendarClock, size: 20, color: mutedColor(context)),
                title: Text(_slot == null ? 'Pick a slot' : formatDateTime(_slot!)),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
              ),
            ),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: 'Site address',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasShipping)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    value: sameAsShipping,
                    title: const Text('Same as shipping address'),
                    onChanged: (v) => setState(() {
                      _sameAsShipping = v ?? false;
                      if (_sameAsShipping == true) _site.text = shipping;
                    }),
                  ),
                TextFormField(
                  controller: _site,
                  maxLines: 2,
                  readOnly: sameAsShipping,
                  decoration: InputDecoration(
                    hintText: 'Installation site',
                    filled: sameAsShipping,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: widget.isReschedule ? 'Reschedule installation' : 'Schedule installation',
          icon: LucideIcons.calendarCheck,
          loading: _saving,
          onPressed: _save,
        ),
      ),
    );
  }

  Widget _lineTile(BuildContext context, InvoiceLine l) {
    final pid = l.productId!;
    final selected = _selected.containsKey(pid);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          Checkbox(
            value: selected,
            onChanged: (v) => setState(() {
              if (v == true) {
                _selected[pid] = l.quantity;
              } else {
                _selected.remove(pid);
              }
            }),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.description, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('Invoiced qty ${l.quantity} · ${formatMoney(l.unitPrice)}',
                    style: TextStyle(fontSize: 12, color: mutedColor(context))),
              ],
            ),
          ),
          if (selected)
            SizedBox(
              width: 96,
              child: Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(LucideIcons.minus, size: 16),
                    onPressed: () => setState(() {
                      final q = (_selected[pid] ?? 1) - 1;
                      if (q >= 1) _selected[pid] = q;
                    }),
                  ),
                  Text('${_selected[pid]}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    onPressed: () => setState(() => _selected[pid] = (_selected[pid] ?? 1) + 1),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoCard(BuildContext context, String text) => AppCard(
        child: Row(
          children: [
            Icon(LucideIcons.info, size: 18, color: mutedColor(context)),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: mutedColor(context)))),
          ],
        ),
      );
}
