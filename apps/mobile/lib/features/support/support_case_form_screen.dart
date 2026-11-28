import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/order.dart';
import 'support_assignee_sheet.dart';

/// Log a new customer-support case (batch12).
class SupportCaseFormScreen extends ConsumerStatefulWidget {
  const SupportCaseFormScreen({super.key});

  @override
  ConsumerState<SupportCaseFormScreen> createState() => _SupportCaseFormScreenState();
}

class _SupportCaseFormScreenState extends ConsumerState<SupportCaseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _details = TextEditingController();
  final _customerName = TextEditingController();
  final _customerPhone = TextEditingController();

  String? _franchiseId; // all-franchises support picks the target franchise
  String? _orderId; // optional order reference
  String? _assigneeId; // null = auto-assign
  String? _assigneeLabel; // display for the chosen assignee (null = auto)
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_subject, _details, _customerName, _customerPhone]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _pickAssignee(String? targetFranchise) async {
    if (targetFranchise == null) {
      _toast('Select a franchise first');
      return;
    }
    final choice = await showSupportAssigneeSheet(context, targetFranchise);
    if (choice == null) return;
    setState(() {
      _assigneeId = choice.id;
      _assigneeLabel = choice.id == null ? 'Auto-assign (least loaded)' : null;
      // A specific pick resolves its name lazily; keep it simple by showing a
      // generic label until the case is created (the detail view shows the name).
      if (choice.id != null) _assigneeLabel = 'Selected';
    });
  }

  Future<void> _save({required bool showFranchise}) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (showFranchise && _franchiseId == null) {
      _toast('Select a franchise');
      return;
    }
    setState(() => _saving = true);
    final body = <String, dynamic>{
      if (showFranchise && _franchiseId != null) 'franchise_id': _franchiseId,
      'subject': _subject.text.trim(),
      'details': _details.text.trim(),
      if (_customerName.text.trim().isNotEmpty) 'customer_name': _customerName.text.trim(),
      if (_customerPhone.text.trim().isNotEmpty) 'customer_phone': _customerPhone.text.trim(),
      if (_orderId != null) 'ref_order_id': _orderId,
      if (_assigneeId != null) 'assigned_to_id': _assigneeId,
    };
    try {
      await ref.read(supportCasesRepositoryProvider).create(body);
      if (!mounted) return;
      _toast('Case created');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).value;
    final showFranchise = user?.franchiseId == null;
    final boundFranchise = user?.franchiseId;
    final targetFranchise = showFranchise ? _franchiseId : boundFranchise;
    return Scaffold(
      appBar: HeroAppBar(title: const Text('New support case')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            if (showFranchise) ...[
              LabeledField(
                label: 'Franchise',
                child: ref.watch(franchisesProvider).when(
                      loading: () => const LinearProgressIndicator(),
                      error: (e, _) => Text('Could not load franchises',
                          style: TextStyle(color: mutedColor(context))),
                      data: (list) => DropdownButtonFormField<String>(
                        initialValue: _franchiseId,
                        isExpanded: true,
                        decoration: const InputDecoration(hintText: 'Select a franchise'),
                        items: [
                          for (final f in list)
                            DropdownMenuItem(value: f.id, child: Text(f.name)),
                        ],
                        onChanged: (v) => setState(() {
                          _franchiseId = v;
                          // Changing the franchise clears a stale assignee choice.
                          _assigneeId = null;
                          _assigneeLabel = null;
                        }),
                        validator: (v) => v == null ? 'Select a franchise' : null,
                      ),
                    ),
              ),
              const SizedBox(height: 14),
            ],
            LabeledField(
              label: 'Subject',
              child: TextFormField(
                controller: _subject,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Short summary of the issue'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Details',
              child: TextFormField(
                controller: _details,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'What is the customer reporting?'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: LabeledField(
                    label: 'Customer name',
                    child: TextFormField(
                      controller: _customerName,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(hintText: 'Optional'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LabeledField(
                    label: 'Phone',
                    child: TextFormField(
                      controller: _customerPhone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(hintText: 'Optional'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Related order (optional)',
              child: ref.watch(ordersProvider).when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text('Could not load orders',
                        style: TextStyle(color: mutedColor(context))),
                    data: (orders) => DropdownButtonFormField<String>(
                      initialValue: _orderId,
                      isExpanded: true,
                      decoration: const InputDecoration(hintText: 'None'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('None')),
                        for (final Order o in orders)
                          DropdownMenuItem(
                            value: o.id,
                            child: Text('${o.orderNumber} · ${o.customerName}',
                                overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) => setState(() => _orderId = v),
                    ),
                  ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Assign to',
              child: InkWell(
                onTap: () => _pickAssignee(targetFranchise),
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: const InputDecoration(),
                  child: Row(
                    children: [
                      Icon(LucideIcons.userCog, size: 18, color: mutedColor(context)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_assigneeLabel ?? 'Auto-assign (least loaded)'),
                      ),
                      Icon(LucideIcons.chevronRight, size: 16, color: mutedColor(context)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: 'Create case',
          icon: LucideIcons.check,
          loading: _saving,
          onPressed: () => _save(showFranchise: showFranchise),
        ),
      ),
    );
  }
}
