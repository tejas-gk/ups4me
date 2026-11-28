import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/service_request.dart';

/// Support assigns a technician (and an optional visit slot) to a request.
class ServiceAssignScreen extends ConsumerStatefulWidget {
  const ServiceAssignScreen({super.key, required this.request});

  final ServiceRequest request;

  @override
  ConsumerState<ServiceAssignScreen> createState() => _ServiceAssignScreenState();
}

class _ServiceAssignScreenState extends ConsumerState<ServiceAssignScreen> {
  final _formKey = GlobalKey<FormState>();
  String? _technicianId;
  DateTime? _scheduledAt;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _technicianId = widget.request.technicianId;
    _scheduledAt = widget.request.scheduledAt;
  }

  Future<void> _pickSlot() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 120)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt ?? now),
    );
    if (!mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? 9,
        time?.minute ?? 0,
      );
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(serviceRepositoryProvider)
          .assign(widget.request.id, _technicianId!, scheduledAt: _scheduledAt);
      ref.invalidate(serviceProvider(widget.request.id));
      await ref.read(servicesProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Technician assigned')));
      Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final techs = ref.watch(serviceTechniciansProvider);
    final slotLabel = _scheduledAt == null
        ? 'No slot set'
        : '${_scheduledAt!.day}/${_scheduledAt!.month}/${_scheduledAt!.year} '
            '${_scheduledAt!.hour.toString().padLeft(2, '0')}:${_scheduledAt!.minute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Assign technician')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(LucideIcons.userCheck, size: 18, color: mutedColor(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${widget.request.serviceNumber} · ${widget.request.customer.name}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LabeledField(
              label: 'Technician',
              child: techs.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Could not load technicians',
                    style: TextStyle(color: mutedColor(context))),
                data: (list) {
                  if (list.isEmpty) {
                    return Text('No technicians in this franchise yet',
                        style: TextStyle(color: mutedColor(context)));
                  }
                  return DropdownButtonFormField<String>(
                    initialValue: _technicianId,
                    isExpanded: true,
                    decoration: const InputDecoration(hintText: 'Choose a technician'),
                    items: [
                      for (final t in list)
                        DropdownMenuItem(value: t.id, child: Text(t.name)),
                    ],
                    onChanged: (v) => setState(() => _technicianId = v),
                    validator: (v) => v == null ? 'Assign a technician' : null,
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Visit slot (optional)',
              child: OutlinedButton.icon(
                onPressed: _pickSlot,
                icon: const Icon(LucideIcons.calendarClock, size: 18),
                label: Text(slotLabel),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: 'Assign',
          icon: LucideIcons.send,
          loading: _saving,
          onPressed: _save,
        ),
      ),
    );
  }
}
