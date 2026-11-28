import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/customer.dart';
import '../../data/models/lead.dart';
import '../../data/models/product_type.dart';
import 'product_type_picker_screen.dart';
import 'requirement_form_screen.dart';

/// Create a new lead (SOW §2). Pushed full-screen from the Leads tab.
class LeadFormScreen extends ConsumerStatefulWidget {
  const LeadFormScreen({super.key});

  @override
  ConsumerState<LeadFormScreen> createState() => _LeadFormScreenState();
}

class _LeadFormScreenState extends ConsumerState<LeadFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _taluk = TextEditingController();
  final _address = TextEditingController();
  final _pincode = TextEditingController();
  final _email = TextEditingController();
  final _notes = TextEditingController();
  final List<RequirementDraft> _reqs = [];
  LeadSource? _source;
  ApplicationType? _appType;
  String? _franchiseId; // head-office roles pick a franchise
  DateTime? _followUp;
  DateTime _inquiry = DateTime.now(); // "Inquiry Date" — defaults to now, editable
  bool _saving = false;

  // Phone dedupe — a debounced lookup against existing customers (never blocks).
  Timer? _phoneDebounce;
  Customer? _dupCustomer;
  bool _dupDismissed = false;

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickFollowUp() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followUp ?? now.add(const Duration(days: 3)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _followUp = picked);
  }

  Future<void> _pickInquiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _inquiry,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _inquiry = picked);
  }

  @override
  void dispose() {
    _phoneDebounce?.cancel();
    for (final c in [_name, _phone, _city, _taluk, _address, _pincode, _email, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Debounced dedupe: look up existing customers by the typed phone number and
  /// surface a non-blocking warning if one already uses it.
  void _onPhoneChanged(String value) {
    _phoneDebounce?.cancel();
    final phone = value.trim();
    setState(() => _dupDismissed = false);
    if (phone.length < 4) {
      setState(() => _dupCustomer = null);
      return;
    }
    _phoneDebounce = Timer(const Duration(milliseconds: 450), () => _lookupPhone(phone));
  }

  Future<void> _lookupPhone(String phone) async {
    try {
      final page = await ref.read(customersRepositoryProvider).list(search: phone, pageSize: 5);
      String digits(String? s) => (s ?? '').replaceAll(RegExp(r'\D'), '');
      final needle = digits(phone);
      Customer? match;
      for (final c in page.items) {
        final cd = digits(c.phone);
        if (cd.isNotEmpty && (cd == needle || cd.endsWith(needle) || needle.endsWith(cd))) {
          match = c;
          break;
        }
      }
      match ??= page.items.isNotEmpty ? page.items.first : null;
      if (!mounted) return;
      // Ignore stale results if the field changed while the request was in flight.
      if (_phone.text.trim() != phone) return;
      setState(() => _dupCustomer = match);
    } catch (_) {
      // Dedupe is best-effort — never surface an error or block the form.
    }
  }

  Future<void> _addRequirement() async {
    final pt = await Navigator.of(context).push<ProductType>(
      MaterialPageRoute(builder: (_) => const ProductTypePickerScreen()),
    );
    if (pt == null || !mounted) return;
    final draft = await Navigator.of(context).push<RequirementDraft>(
      MaterialPageRoute(builder: (_) => RequirementFormScreen(productType: pt)),
    );
    if (draft != null && mounted) setState(() => _reqs.add(draft));
  }

  Future<void> _editRequirement(int i) async {
    final draft = await Navigator.of(context).push<RequirementDraft>(
      MaterialPageRoute(
        builder: (_) =>
            RequirementFormScreen(productType: _reqs[i].productType, initial: _reqs[i]),
      ),
    );
    if (draft != null && mounted) setState(() => _reqs[i] = draft);
  }

  List<Map<String, dynamic>> _buildRequirements() => [
        for (final r in _reqs)
          {
            'product_type_id': r.productType.id,
            'quantity': r.quantity,
            'values': r.values,
          },
      ];

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final body = <String, dynamic>{
      if (_franchiseId != null) 'franchise_id': _franchiseId,
      'customer_name': _name.text.trim(),
      if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
      if (_city.text.trim().isNotEmpty) 'city': _city.text.trim(),
      if (_taluk.text.trim().isNotEmpty) 'taluk': _taluk.text.trim(),
      'address': _address.text.trim(),
      'pincode': _pincode.text.trim(),
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      if (_source != null) 'source': _source!.wire,
      if (_appType != null) 'application_type': _appType!.wire,
      'requirements': _buildRequirements(),
      if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      if (_followUp != null) 'next_follow_up': _ymd(_followUp!),
      'inquiry_date': _inquiry.toIso8601String(),
    };
    try {
      await ref.read(leadsRepositoryProvider).create(body);
      await ref.read(leadsProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Lead created')));
      Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _dupWarning(BuildContext context, Customer c) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final warn = AppStatus.foreground(StatusTone.warning, dark);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warn.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: warn.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.triangleAlert, size: 18, color: warn),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('A customer with this number already exists',
                        style: TextStyle(color: warn, fontWeight: FontWeight.w700, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(
                      [c.name, if ((c.phone ?? '').isNotEmpty) c.phone].join(' · '),
                      style: TextStyle(color: warn, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              AppButton.outline(
                label: 'View customer',
                icon: LucideIcons.externalLink,
                size: AppButtonSize.sm,
                onPressed: () => context.push('/customers/${c.id}'),
              ),
              const SizedBox(width: 8),
              AppButton.ghost(
                label: 'Proceed anyway',
                size: AppButtonSize.sm,
                onPressed: () => setState(() => _dupDismissed = true),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _requirementsSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Requirements',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const Spacer(),
            TextButton.icon(
              onPressed: _addRequirement,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add requirement'),
            ),
          ],
        ),
        if (_reqs.isEmpty)
          Text('Add the products the customer needs.',
              style: TextStyle(color: mutedColor(context), fontSize: 13)),
        for (var i = 0; i < _reqs.length; i++) ...[
          const SizedBox(height: 8),
          _reqCard(context, i),
        ],
      ],
    );
  }

  Widget _reqCard(BuildContext context, int i) {
    final r = _reqs[i];
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => _editRequirement(i),
      child: Row(
        children: [
          const Icon(LucideIcons.package, size: 18),
          const SizedBox(width: 12),
          Expanded(child: Text(r.summary)),
          IconButton(
            icon: const Icon(LucideIcons.trash2, size: 18),
            onPressed: () => setState(() => _reqs.removeAt(i)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isHeadOffice = ref.watch(sessionProvider).value?.role.isHeadOffice ?? false;
    return Scaffold(
      appBar: HeroAppBar(title: const Text('New lead')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            // Head-office roles have no franchise of their own — they choose one.
            if (isHeadOffice) ...[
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
                        onChanged: (v) => setState(() => _franchiseId = v),
                        validator: (v) => v == null ? 'Select a franchise' : null,
                      ),
                    ),
              ),
              const SizedBox(height: 14),
            ],
            LabeledField(
              label: 'Customer name',
              child: TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'e.g. Nimbus Textiles'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Phone',
              child: TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(hintText: 'Contact number'),
                onChanged: _onPhoneChanged,
              ),
            ),
            if (_dupCustomer != null && !_dupDismissed) ...[
              const SizedBox(height: 10),
              _dupWarning(context, _dupCustomer!),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: LabeledField(
                    label: 'City',
                    child: TextFormField(
                      controller: _city,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(hintText: 'City'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LabeledField(
                    label: 'Taluk',
                    child: TextFormField(
                      controller: _taluk,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(hintText: 'Taluk'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Address + pincode are reused as the billing address when the quote
            // is converted, so they're captured (and required) here.
            LabeledField(
              label: 'Address',
              child: TextFormField(
                controller: _address,
                maxLines: 3,
                minLines: 2,
                maxLength: 500,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                    hintText: 'Door no., street, area', counterText: ''),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Pincode',
              child: TextFormField(
                controller: _pincode,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(hintText: '6-digit pincode', counterText: ''),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return 'Required';
                  return RegExp(r'^[1-9][0-9]{5}$').hasMatch(t)
                      ? null
                      : 'Enter a valid 6-digit pincode';
                },
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Email (optional)',
              child: TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(hintText: 'name@example.com'),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return null;
                  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(t)
                      ? null
                      : 'Enter a valid email address';
                },
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Source',
              child: DropdownButtonFormField<LeadSource>(
                initialValue: _source,
                isExpanded: true,
                decoration: const InputDecoration(hintText: 'How did they reach us?'),
                items: [
                  for (final s in LeadSource.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (v) => setState(() => _source = v),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Application',
              child: DropdownButtonFormField<ApplicationType>(
                initialValue: _appType,
                isExpanded: true,
                decoration: const InputDecoration(hintText: 'Type'),
                items: [
                  for (final a in ApplicationType.values)
                    DropdownMenuItem(value: a, child: Text(a.label)),
                ],
                onChanged: (v) => setState(() => _appType = v),
              ),
            ),
            const SizedBox(height: 18),
            _requirementsSection(context),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Notes (optional)',
              child: TextFormField(
                controller: _notes,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Requirement summary'),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Inquiry date',
              child: InkWell(
                onTap: _pickInquiry,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: const InputDecoration(),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.calendarDays, size: 18),
                      const SizedBox(width: 10),
                      Text(_ymd(_inquiry)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Next follow-up (optional)',
              child: InkWell(
                onTap: _pickFollowUp,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: const InputDecoration(),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.calendarClock, size: 18),
                      const SizedBox(width: 10),
                      Text(_followUp == null ? 'Schedule a follow-up' : _ymd(_followUp!)),
                      const Spacer(),
                      if (_followUp != null)
                        GestureDetector(
                          onTap: () => setState(() => _followUp = null),
                          child: const Icon(LucideIcons.x, size: 18),
                        ),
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
          label: 'Create lead',
          icon: LucideIcons.check,
          loading: _saving,
          onPressed: _save,
        ),
      ),
    );
  }
}
