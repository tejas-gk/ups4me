import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/product.dart';
import '../../data/models/product_type.dart';

/// Create/edit a ledger product, incl. its type's dynamic requirement fields.
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.product});
  final Product? product;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _mrp = TextEditingController(text: '0');
  final _gst = TextEditingController(); // blank → company GST rate
  final _warranty = TextEditingController(text: '24');
  final _vendorWarranty = TextEditingController();
  final _brand = TextEditingController();
  final _values = <String, TextEditingController>{};
  String? _typeId;
  String _coverage = 'onsite'; // warranty rule: onsite | offsite
  bool _ownBrand = true;
  bool _busy = false;

  bool get _editing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p != null) {
      _code.text = p.code;
      _name.text = p.name;
      _typeId = p.productTypeId;
      _ownBrand = p.isOwnBrand;
      _brand.text = p.brand ?? '';
      _mrp.text = p.mrp.toStringAsFixed(0);
      _gst.text = p.gstPercent?.toStringAsFixed(0) ?? '';
      _warranty.text = '${p.warrantyMonths}';
      _vendorWarranty.text = p.vendorWarrantyMonths != null ? '${p.vendorWarrantyMonths}' : '';
      _coverage = p.warrantyCoverage == 'offsite' ? 'offsite' : 'onsite';
      for (final e in p.values.entries) {
        _values[e.key] = TextEditingController(text: '${e.value}');
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_code, _name, _mrp, _gst, _warranty, _vendorWarranty, _brand, ..._values.values]) {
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

  TextEditingController _ctl(String name) => _values.putIfAbsent(name, () => TextEditingController());

  Future<void> _submit(List<ProductTypeField> reqFields) async {
    if (_name.text.trim().isEmpty) {
      _toast('Name is required');
      return;
    }
    final values = <String, dynamic>{};
    for (final f in reqFields) {
      final v = _values[f.name]?.text.trim() ?? '';
      if (v.isNotEmpty) values[f.name] = v;
    }
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'product_type_id': _typeId,
      'is_own_brand': _ownBrand,
      'brand': _ownBrand ? null : (_brand.text.trim().isEmpty ? null : _brand.text.trim()),
      'mrp': double.tryParse(_mrp.text.trim()) ?? 0,
      'gst_percent': _gst.text.trim().isEmpty ? null : double.tryParse(_gst.text.trim()),
      'warranty_months': int.tryParse(_warranty.text.trim()) ?? 24,
      'vendor_warranty_months':
          _vendorWarranty.text.trim().isEmpty ? null : int.tryParse(_vendorWarranty.text.trim()),
      'warranty_coverage': _coverage,
      'values': values,
    };
    // Code is auto-generated from the product type prefix — never sent.
    setState(() => _busy = true);
    try {
      final repo = ref.read(productsRepositoryProvider);
      if (_editing) {
        await repo.update(widget.product!.id, body);
      } else {
        await repo.create(body);
      }
      if (!mounted) return;
      _toast(_editing ? 'Product updated' : 'Product created');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final types = ref.watch(productTypesProvider);
    return Scaffold(
      appBar: HeroAppBar(title: Text(_editing ? 'Edit product' : 'New product')),
      body: types.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(message: 'Could not load product types', onRetry: () => ref.invalidate(productTypesProvider)),
        data: (typeList) {
          final selected = typeList.where((t) => t.id == _typeId).firstOrNull;
          final reqFields = selected?.requirementFields ?? const <ProductTypeField>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              if (_editing) ...[
                LabeledField(
                  label: 'Code',
                  child: TextField(controller: _code, enabled: false, decoration: const InputDecoration(hintText: 'Auto-generated')),
                ),
                const SizedBox(height: 12),
              ],
              LabeledField(label: 'Name', child: TextField(controller: _name)),
              const SizedBox(height: 12),
              LabeledField(
                label: 'Product type',
                child: DropdownButtonFormField<String?>(
                  initialValue: _typeId,
                  isExpanded: true,
                  hint: const Text('Unassigned'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Unassigned')),
                    for (final t in typeList) DropdownMenuItem(value: t.id, child: Text(t.name)),
                  ],
                  onChanged: (v) => setState(() => _typeId = v),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Switch(value: _ownBrand, onChanged: (v) => setState(() => _ownBrand = v)),
                const Text('UPS4ME own brand'),
                const SizedBox(width: 12),
                if (!_ownBrand)
                  Expanded(child: TextField(controller: _brand, decoration: const InputDecoration(labelText: 'Vendor brand', isDense: true))),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: LabeledField(label: 'Price excl. GST (₹)', child: TextField(controller: _mrp, keyboardType: TextInputType.number))),
                const SizedBox(width: 12),
                Expanded(child: LabeledField(label: 'GST % (optional)', child: TextField(controller: _gst, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Company rate')))),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: LabeledField(label: 'UPS4ME warranty (mo)', child: TextField(controller: _warranty, keyboardType: TextInputType.number))),
                const SizedBox(width: 12),
                Expanded(child: LabeledField(label: 'Vendor warranty (mo)', child: TextField(controller: _vendorWarranty, keyboardType: TextInputType.number))),
              ]),
              const SizedBox(height: 12),
              LabeledField(
                label: 'Warranty coverage',
                child: DropdownButtonFormField<String>(
                  initialValue: _coverage,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'onsite', child: Text('Onsite (technician visits)')),
                    DropdownMenuItem(value: 'offsite', child: Text('Offsite (unit brought in)')),
                  ],
                  onChanged: (v) => setState(() => _coverage = v ?? 'onsite'),
                ),
              ),
              if (reqFields.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('${selected?.name} details',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Same fields as lead capture; stored on the product.', style: AppText.small(context)),
                const SizedBox(height: 10),
                for (final f in reqFields) ...[
                  if (f.isDropdown)
                    LabeledField(
                      label: f.name,
                      child: DropdownButtonFormField<String>(
                        initialValue: (_ctl(f.name).text.isEmpty) ? null : _ctl(f.name).text,
                        isExpanded: true,
                        items: [for (final o in f.options) DropdownMenuItem(value: o, child: Text(o))],
                        onChanged: (v) => setState(() => _ctl(f.name).text = v ?? ''),
                      ),
                    )
                  else
                    LabeledField(
                      label: f.name,
                      child: TextField(
                        controller: _ctl(f.name),
                        keyboardType: f.isNumber ? TextInputType.number : TextInputType.text,
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
              ],
              const SizedBox(height: 12),
              PrimaryButton(
                label: _editing ? 'Save changes' : 'Create product',
                icon: LucideIcons.check,
                loading: _busy,
                onPressed: () => _submit(reqFields),
              ),
            ],
          );
        },
      ),
    );
  }
}
