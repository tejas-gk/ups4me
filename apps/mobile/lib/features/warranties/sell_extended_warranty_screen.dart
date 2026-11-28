import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/warranty.dart';

/// Sell extended warranty against a customer's registered warranties
/// (customer support / sales — `warranty_ext:sell`). Multiselect warranties, set
/// extra months + cost per line, submit for finance approval (batch12).
class SellExtendedWarrantyScreen extends ConsumerStatefulWidget {
  const SellExtendedWarrantyScreen({
    super.key,
    required this.customerId,
    this.customerName,
  });
  final String customerId;
  final String? customerName;

  @override
  ConsumerState<SellExtendedWarrantyScreen> createState() =>
      _SellExtendedWarrantyScreenState();
}

class _SellExtendedWarrantyScreenState extends ConsumerState<SellExtendedWarrantyScreen> {
  final _selected = <String>{};
  final _months = <String, TextEditingController>{};
  final _cost = <String, TextEditingController>{};
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _months.values) {
      c.dispose();
    }
    for (final c in _cost.values) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  TextEditingController _monthsCtrl(String id) => _months.putIfAbsent(id, TextEditingController.new);
  TextEditingController _costCtrl(String id) => _cost.putIfAbsent(id, TextEditingController.new);

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _submit() async {
    if (_selected.isEmpty) {
      _toast('Select at least one warranty');
      return;
    }
    final lines = <Map<String, dynamic>>[];
    for (final id in _selected) {
      final months = int.tryParse(_monthsCtrl(id).text.trim()) ?? 0;
      final cost = double.tryParse(_costCtrl(id).text.trim()) ?? -1;
      if (months <= 0) {
        _toast('Enter extra months for every selected warranty');
        return;
      }
      if (cost < 0) {
        _toast('Enter a cost for every selected warranty');
        return;
      }
      lines.add({'warranty_id': id, 'extra_months': months, 'cost': cost});
    }
    setState(() => _saving = true);
    try {
      await ref.read(warrantiesRepositoryProvider).sellCustomerExtension(
            customerId: widget.customerId,
            lines: lines,
            note: _note.text,
          );
      if (!mounted) return;
      _toast('Sent to finance for approval.');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(customerWarrantiesProvider(widget.customerId));
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Sell extended warranty')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorRetry(
          message: 'Could not load warranties',
          onRetry: () => ref.invalidate(customerWarrantiesProvider(widget.customerId)),
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: LucideIcons.shieldCheck,
              title: 'No warranties',
              subtitle: 'This customer has no registered warranties to extend.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            children: [
              Text('Select the warranties to extend and set the extra months + cost per unit.',
                  style: TextStyle(color: mutedColor(context), fontSize: 13)),
              const SizedBox(height: 12),
              for (final w in list) _warrantyCard(w),
              const SizedBox(height: 8),
              LabeledField(
                label: 'Note (optional)',
                child: TextField(
                  controller: _note,
                  maxLines: 2,
                  decoration: const InputDecoration(hintText: 'Anything worth noting'),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: 'Send for approval',
          icon: LucideIcons.shieldCheck,
          loading: _saving,
          onPressed: _submit,
        ),
      ),
    );
  }

  Widget _warrantyCard(Warranty w) {
    final selected = _selected.contains(w.id);
    final muted = mutedColor(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _selected.add(w.id);
                    } else {
                      _selected.remove(w.id);
                    }
                  }),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(w.productName ?? 'Product',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        '${w.effectiveTotalMonths} mo'
                        '${(w.ups4meSerial ?? '').isNotEmpty ? ' · ${w.ups4meSerial}' : ''}',
                        style: TextStyle(fontSize: 12.5, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (selected) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: LabeledField(
                      label: 'Extra months',
                      child: TextField(
                        controller: _monthsCtrl(w.id),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(hintText: 'e.g. 12'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: LabeledField(
                      label: 'Cost (₹)',
                      child: TextField(
                        controller: _costCtrl(w.id),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                        decoration: const InputDecoration(hintText: '0'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
