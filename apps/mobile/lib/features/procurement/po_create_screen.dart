import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/searchable_picker.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/product.dart';
import '../../data/procurement_repository.dart' show isoDate;

class _LineDraft {
  String? productId;
  String? productName;
  String description = '';
  final qty = TextEditingController(text: '1');
  final cost = TextEditingController();
  // Input GST % (cost is GST-exclusive) — prefilled from the product, else 18.
  final gst = TextEditingController(text: '18');

  double get taxable =>
      (int.tryParse(qty.text.trim()) ?? 0) * (double.tryParse(cost.text.trim()) ?? 0);
  double get gstAmount => taxable * (double.tryParse(gst.text.trim()) ?? 0) / 100;
}

/// Warehouse/franchise raises a purchase order to restock a franchise (SOW §12).
class PoCreateScreen extends ConsumerStatefulWidget {
  const PoCreateScreen({super.key});

  @override
  ConsumerState<PoCreateScreen> createState() => _PoCreateScreenState();
}

class _PoCreateScreenState extends ConsumerState<PoCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  String? _vendorId;
  String? _vendorName;
  final _notes = TextEditingController();
  final _sourceAddr = TextEditingController();
  final _deliveryAddr = TextEditingController();
  final List<_LineDraft> _lines = [_LineDraft()];
  DateTime? _expected;
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    _sourceAddr.dispose();
    _deliveryAddr.dispose();
    for (final l in _lines) {
      l.qty.dispose();
      l.cost.dispose();
      l.gst.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final lines = [
      for (final l in _lines)
        if (l.productId != null || l.description.trim().isNotEmpty)
          {
            if (l.productId != null) 'product_id': l.productId,
            'description': l.description.trim().isNotEmpty ? l.description.trim() : 'Item',
            'quantity': int.tryParse(l.qty.text.trim()) ?? 1,
            'unit_cost': l.cost.text.trim().isEmpty ? '0' : l.cost.text.trim(),
            if (l.gst.text.trim().isNotEmpty) 'gst_percent': l.gst.text.trim(),
          },
    ];
    if (lines.isEmpty) {
      _toast('Add at least one line item');
      return;
    }
    if (_lines.any((l) => (double.tryParse(l.gst.text.trim()) ?? 0) > 100)) {
      _toast('GST % must be between 0 and 100');
      return;
    }
    setState(() => _saving = true);
    // HO warehouse vendor PO → franchise_id omitted (procures into central stock).
    final body = <String, dynamic>{
      if (_vendorId != null) 'vendor_id': _vendorId,
      if (_sourceAddr.text.trim().isNotEmpty) 'source_address': _sourceAddr.text.trim(),
      if (_deliveryAddr.text.trim().isNotEmpty) 'delivery_address': _deliveryAddr.text.trim(),
      if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      if (_expected != null) 'expected_delivery_on': isoDate(_expected!),
      'lines': lines,
    };
    try {
      await ref.read(procurementRepositoryProvider).create(body);
      await ref.read(purchaseOrdersProvider.notifier).refresh();
      if (!mounted) return;
      _toast('Purchase order raised');
      Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.message);
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);
    final vendors = ref.watch(vendorsProvider);
    return Scaffold(
      appBar: HeroAppBar(title: const Text('New purchase order')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            LabeledField(
              label: 'Vendor (optional)',
              child: vendors.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Could not load vendors', style: TextStyle(color: mutedColor(context))),
                data: (list) => PickerField(
                  value: _vendorName,
                  hint: 'Assign later or pick now',
                  onClear: () => setState(() {
                    _vendorId = null;
                    _vendorName = null;
                  }),
                  onTap: () async {
                    final choice = await showSearchablePicker(
                      context,
                      title: 'Choose vendor',
                      hint: 'Search vendors…',
                      options: [for (final v in list) PickerOption(id: v.id, label: v.name)],
                    );
                    if (choice != null) {
                      setState(() {
                        _vendorId = choice.id;
                        _vendorName = choice.label;
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Source address (optional)',
              child: TextFormField(controller: _sourceAddr, decoration: const InputDecoration(hintText: 'Vendor / pickup location')),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Delivery address (optional)',
              child: TextFormField(controller: _deliveryAddr, decoration: const InputDecoration(hintText: 'Where the stock is delivered')),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Expected delivery date (optional)',
              child: PickerField(
                value: _expected == null ? null : formatDate(_expected),
                hint: 'When the vendor should deliver',
                onClear: () => setState(() => _expected = null),
                onTap: () async {
                  final now = DateTime.now();
                  final today = DateTime(now.year, now.month, now.day);
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _expected ?? today,
                    firstDate: today,
                    lastDate: today.add(const Duration(days: 365)),
                  );
                  if (d != null) setState(() => _expected = d);
                },
              ),
            ),
            const SizedBox(height: 18),
            SectionLabel('Line items'),
            const SizedBox(height: 8),
            products.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('Could not load products', style: TextStyle(color: mutedColor(context))),
              data: (list) => Column(
                children: [
                  for (var i = 0; i < _lines.length; i++) _lineEditor(i, list),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _lines.add(_LineDraft())),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('Add item'),
              ),
            ),
            _totals(context),
            const SizedBox(height: 8),
            const SizedBox(height: 8),
            LabeledField(
              label: 'Notes (optional)',
              child: TextFormField(controller: _notes, maxLines: 2, decoration: const InputDecoration(hintText: 'Anything to add')),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(label: 'Raise purchase order', icon: LucideIcons.send, loading: _saving, onPressed: _save),
      ),
    );
  }

  Widget _lineEditor(int i, List<Product> products) {
    final l = _lines[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: PickerField(
                    value: l.productName,
                    hint: 'Choose product',
                    onTap: () async {
                      final choice = await showSearchablePicker(
                        context,
                        title: 'Choose product',
                        hint: 'Search products…',
                        options: [
                          for (final p in products)
                            PickerOption(id: p.id, label: p.name, subtitle: p.code),
                        ],
                      );
                      if (choice == null) return;
                      final p = products.where((x) => x.id == choice.id).firstOrNull;
                      setState(() {
                        l.productId = choice.id;
                        l.productName = choice.label;
                        if (p != null) {
                          l.description = p.name;
                          if (l.cost.text.trim().isEmpty) l.cost.text = p.mrp.toStringAsFixed(0);
                          l.gst.text = _fmtPct(p.gstPercent ?? 18);
                        }
                      });
                    },
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    icon: Icon(LucideIcons.trash2, size: 18, color: mutedColor(context)),
                    onPressed: () => setState(() => _lines.removeAt(i)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: l.qty,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Qty', isDense: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: l.cost,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Unit cost (₹)', isDense: true),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 78,
                  child: TextFormField(
                    controller: l.gst,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'GST %', isDense: true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _fmtPct(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  /// Subtotal (excl. GST) + GST + grand total across the drafted lines.
  Widget _totals(BuildContext context) {
    final subtotal = _lines.fold<double>(0, (s, l) => s + l.taxable);
    final gst = _lines.fold<double>(0, (s, l) => s + l.gstAmount);
    Widget row(String label, double v, {bool strong = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(
                child: Text(label,
                    style: strong
                        ? const TextStyle(fontWeight: FontWeight.w700)
                        : TextStyle(color: mutedColor(context)))),
            Text(formatMoney(v),
                style: TextStyle(fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
          ]),
        );
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(children: [
        row('Subtotal (excl. GST)', subtotal),
        row('GST', gst),
        const Divider(height: 14),
        row('Grand total', subtotal + gst, strong: true),
      ]),
    );
  }
}
