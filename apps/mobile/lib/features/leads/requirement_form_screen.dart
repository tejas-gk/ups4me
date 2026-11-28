import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../common/ui.dart';
import '../../data/models/product_type.dart';

/// A drafted requirement line the lead form collects before saving.
class RequirementDraft {
  RequirementDraft({
    required this.productType,
    required this.quantity,
    required this.values,
  });

  final ProductType productType;
  int quantity;
  Map<String, dynamic> values;

  String get summary {
    final vals = values.entries
        .where((e) => e.value != null && '${e.value}'.isNotEmpty)
        .map((e) => '${e.key}: ${e.value}')
        .join(' · ');
    return '$quantity× ${productType.name}${vals.isNotEmpty ? ' ($vals)' : ''}';
  }
}

/// Renders the dynamic fields configured on a [ProductType] and returns a
/// [RequirementDraft] via `Navigator.pop`.
class RequirementFormScreen extends StatefulWidget {
  const RequirementFormScreen({super.key, required this.productType, this.initial});

  final ProductType productType;
  final RequirementDraft? initial;

  @override
  State<RequirementFormScreen> createState() => _RequirementFormScreenState();
}

class _RequirementFormScreenState extends State<RequirementFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qty;
  final Map<String, TextEditingController> _text = {};
  final Map<String, String?> _dropdown = {};

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _qty = TextEditingController(text: '${init?.quantity ?? 1}');
    for (final f in widget.productType.requirementFields) {
      final existing = init?.values[f.name];
      if (f.isDropdown) {
        _dropdown[f.name] = existing?.toString();
      } else {
        _text[f.name] = TextEditingController(text: existing?.toString() ?? '');
      }
    }
  }

  @override
  void dispose() {
    _qty.dispose();
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final values = <String, dynamic>{};
    for (final f in widget.productType.requirementFields) {
      if (f.isDropdown) {
        final v = _dropdown[f.name];
        if (v != null && v.isNotEmpty) values[f.name] = v;
      } else {
        final raw = _text[f.name]?.text.trim() ?? '';
        if (raw.isEmpty) continue;
        values[f.name] = f.isNumber ? (num.tryParse(raw) ?? raw) : raw;
      }
    }
    Navigator.of(context).pop(
      RequirementDraft(
        productType: widget.productType,
        quantity: int.tryParse(_qty.text.trim()) ?? 1,
        values: values,
      ),
    );
  }

  Widget _fieldInput(ProductTypeField f) {
    if (f.isDropdown) {
      return LabeledField(
        label: f.name,
        child: DropdownButtonFormField<String>(
          initialValue: _dropdown[f.name],
          isExpanded: true,
          decoration: InputDecoration(hintText: 'Select ${f.name.toLowerCase()}'),
          items: [
            for (final o in f.options) DropdownMenuItem(value: o, child: Text(o)),
          ],
          onChanged: (v) => setState(() => _dropdown[f.name] = v),
          validator: (v) => (f.required && (v == null || v.isEmpty)) ? 'Required' : null,
        ),
      );
    }
    return LabeledField(
      label: f.name,
      child: TextFormField(
        controller: _text[f.name],
        keyboardType:
            f.isNumber ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        inputFormatters:
            f.isNumber ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))] : null,
        decoration: InputDecoration(hintText: f.name),
        validator: (v) =>
            (f.required && (v == null || v.trim().isEmpty)) ? 'Required' : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pt = widget.productType;
    return Scaffold(
      appBar: HeroAppBar(title: Text(pt.name)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            if (pt.qtyEnabled) ...[
              LabeledField(
                label: 'Quantity',
                child: TextFormField(
                  controller: _qty,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(hintText: '1'),
                ),
              ),
              const SizedBox(height: 14),
            ],
            for (final f in pt.requirementFields) ...[
              _fieldInput(f),
              const SizedBox(height: 14),
            ],
            if (pt.requirementFields.isEmpty && !pt.qtyEnabled)
              Text('This product type has no fields to fill in.',
                  style: TextStyle(color: mutedColor(context))),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: widget.initial == null ? 'Add requirement' : 'Save requirement',
          icon: LucideIcons.check,
          onPressed: _submit,
        ),
      ),
    );
  }
}
