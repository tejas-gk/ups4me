import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/amc_plan.dart';
import '../../data/models/customer.dart';

/// Register a new paid AMC contract (SOW §9).
class AmcFormScreen extends ConsumerStatefulWidget {
  const AmcFormScreen({super.key});

  @override
  ConsumerState<AmcFormScreen> createState() => _AmcFormScreenState();
}

class _AmcFormScreenState extends ConsumerState<AmcFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _serial = TextEditingController();
  final _notes = TextEditingController();

  String? _customerId;
  String? _productId;
  AmcPlanConfig? _plan;
  DateTime _startDate = DateTime.now();
  bool _saving = false;

  void _selectPlan(AmcPlanConfig p) {
    setState(() {
      _plan = p;
      _amount.text = p.cost == 0 ? '' : p.cost.toStringAsFixed(0);
    });
  }

  @override
  void dispose() {
    for (final c in [_amount, _serial, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_customerId == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Select a customer')));
      return;
    }
    final plan = _plan;
    if (plan == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Select a plan')));
      return;
    }
    setState(() => _saving = true);
    final amount = _amount.text.trim();
    final body = <String, dynamic>{
      'customer_id': _customerId,
      'amc_plan_id': plan.id,
      'start_date': DateFormat('yyyy-MM-dd').format(_startDate),
      // Optional — the backend defaults to the plan's configured cost.
      if (amount.isNotEmpty) 'amount': amount,
      if (_productId != null) 'product_id': _productId,
      if (_serial.text.trim().isNotEmpty) 'ups4me_serial': _serial.text.trim(),
      if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
    };
    try {
      await ref.read(amcRepositoryProvider).create(body);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('AMC registered')));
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
    final customers = ref.watch(customersProvider).value ?? const <Customer>[];
    return Scaffold(
      appBar: HeroAppBar(title: const Text('New AMC contract')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            LabeledField(
              label: 'Customer',
              child: DropdownButtonFormField<String>(
                initialValue: _customerId,
                isExpanded: true,
                decoration: const InputDecoration(hintText: 'Select the customer'),
                items: [
                  for (final c in customers)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _customerId = v),
                validator: (v) => v == null ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Plan',
              child: ref.watch(amcPlansProvider).when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text('Could not load AMC plans',
                        style: TextStyle(color: mutedColor(context))),
                    data: (plans) {
                      if (plans.isEmpty) {
                        return Text('No AMC plans are configured yet.',
                            style: TextStyle(color: mutedColor(context)));
                      }
                      return DropdownButtonFormField<String>(
                        initialValue: _plan?.id,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(hintText: 'Select a plan'),
                        items: [
                          for (final p in plans)
                            DropdownMenuItem(
                              value: p.id,
                              child: Text(p.name,
                                  overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          _selectPlan(plans.firstWhere((p) => p.id == v));
                        },
                        validator: (v) => v == null ? 'Required' : null,
                      );
                    },
                  ),
            ),
            if (_plan != null) ...[
              const SizedBox(height: 8),
              Text(
                '${_plan!.months} months · ${_plan!.visitsIncluded} preventive-maintenance visits.',
                style: TextStyle(fontSize: 12.5, color: mutedColor(context)),
              ),
            ],
            const SizedBox(height: 14),
            LabeledField(
              label: 'Contract amount (₹)',
              child: TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration:
                    const InputDecoration(hintText: 'Defaults to the plan cost'),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Start date',
              child: InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _startDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setState(() => _startDate = picked);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(),
                  child: Row(
                    children: [
                      Icon(LucideIcons.calendar, size: 16, color: mutedColor(context)),
                      const SizedBox(width: 10),
                      Text(formatDate(_startDate)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Covered product (optional)',
              child: ref.watch(productsProvider).when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text('Could not load products',
                        style: TextStyle(color: mutedColor(context))),
                    data: (list) => DropdownButtonFormField<String>(
                      initialValue: _productId,
                      isExpanded: true,
                      decoration: const InputDecoration(hintText: 'Select a product'),
                      items: [
                        for (final p in list)
                          DropdownMenuItem(value: p.id, child: Text(p.name)),
                      ],
                      onChanged: (v) => setState(() => _productId = v),
                    ),
                  ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'UPS4ME serial (optional)',
              child: TextFormField(
                controller: _serial,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(hintText: 'e.g. U4M-2024-0148'),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Notes (optional)',
              child: TextFormField(
                controller: _notes,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Anything worth noting'),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: 'Register AMC',
          icon: LucideIcons.shieldCheck,
          loading: _saving,
          onPressed: _save,
        ),
      ),
    );
  }
}
