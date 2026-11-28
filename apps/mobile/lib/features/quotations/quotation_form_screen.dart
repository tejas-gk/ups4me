import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/lead.dart';
import '../../data/models/product.dart';
import '../../data/models/quotation.dart';
import 'product_picker_screen.dart';

/// Mutable draft of a line while editing.
class _DraftLine {
  _DraftLine({
    required this.description,
    required this.unitPrice,
    required this.gstPercent,
    this.productId,
  });

  final String? productId;
  final String description;
  final double unitPrice;
  final double gstPercent;
  int quantity = 1;
  double discountPercent = 0;

  factory _DraftLine.fromLine(QuotationLine l) {
    final d = _DraftLine(
      productId: l.productId,
      description: l.description,
      unitPrice: l.unitPrice,
      gstPercent: l.gstPercent,
    );
    d.quantity = l.quantity;
    d.discountPercent = l.discountPercent;
    return d;
  }

  double get total {
    final net = unitPrice * quantity * (1 - discountPercent / 100);
    return net * (1 + gstPercent / 100);
  }

  QuotationLine toLine() => QuotationLine(
        productId: productId,
        description: description,
        unitPrice: unitPrice,
        quantity: quantity,
        discountPercent: discountPercent,
        gstPercent: gstPercent,
      );
}

/// Create OR amend a quotation (SOW §6/§7). Create is pushed from the Lead detail
/// with [lead]; amend is pushed from the Quotation detail with [quote] — amending
/// records the prior iteration and creates a NEW revision (approval recomputed from
/// the new discount). Returns the resulting [Quotation] via `Navigator.pop`.
class QuotationFormScreen extends ConsumerStatefulWidget {
  const QuotationFormScreen({super.key, this.lead, this.quote})
      : assert(lead != null || quote != null, 'lead (create) or quote (amend) required');

  final Lead? lead;
  final Quotation? quote;

  @override
  ConsumerState<QuotationFormScreen> createState() => _QuotationFormScreenState();
}

class _QuotationFormScreenState extends ConsumerState<QuotationFormScreen> {
  final List<_DraftLine> _lines = [];
  final _deliveryDays = TextEditingController();
  bool _saving = false;

  bool get _isEdit => widget.quote != null;
  String get _franchiseId =>
      widget.lead?.franchiseId ?? widget.quote?.franchiseId ?? '';
  String get _customerName =>
      widget.lead?.customerName ?? widget.quote?.customerName ?? '';

  @override
  void initState() {
    super.initState();
    if (widget.quote != null) {
      _lines.addAll(widget.quote!.lines.map(_DraftLine.fromLine));
      if (widget.quote!.deliveryWithinDays != null) {
        _deliveryDays.text = '${widget.quote!.deliveryWithinDays}';
      }
    }
  }

  @override
  void dispose() {
    _deliveryDays.dispose();
    super.dispose();
  }

  double get _grandTotal => _lines.fold(0, (s, l) => s + l.total);

  Future<void> _addProduct() async {
    // Snapshot how much of each product the current draft already claims, so the
    // picker can show "Y added" and warn when the draft would exceed stock.
    final added = <String, int>{};
    for (final l in _lines) {
      final pid = l.productId;
      if (pid != null) added[pid] = (added[pid] ?? 0) + l.quantity;
    }
    final chosen = await Navigator.of(context).push<Product>(
      MaterialPageRoute(
        builder: (_) => ProductPickerScreen(franchiseId: _franchiseId, addedQuantities: added),
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _lines.add(_DraftLine(
            productId: chosen.id,
            description: chosen.name,
            unitPrice: chosen.mrp,
            gstPercent: chosen.gstPercent ?? 18,
          )));
    }
  }

  Future<void> _save() async {
    if (_lines.isEmpty) {
      _toast('Add at least one product');
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(quotationsRepositoryProvider);
      final lines = _lines.map((l) => l.toLine()).toList();
      final days = int.tryParse(_deliveryDays.text.trim());
      Quotation result;
      if (_isEdit) {
        result = await repo.update(
          widget.quote!.id,
          lines: lines,
          deliveryWithinDays: days,
        );
        ref.invalidate(quotationProvider(widget.quote!.id));
        ref.invalidate(quotationRevisionsProvider(widget.quote!.id));
        if (widget.quote!.leadId != null) {
          ref.invalidate(leadQuotationsProvider(widget.quote!.leadId!));
        }
        if (!mounted) return;
        _toast('Amendment saved (Rev ${result.revisionNumber})');
      } else {
        result = await repo.create(
          customerName: widget.lead!.customerName,
          leadId: widget.lead!.id,
          franchiseId: widget.lead!.franchiseId,
          deliveryWithinDays: days,
          lines: lines,
        );
        ref.invalidate(leadQuotationsProvider(widget.lead!.id));
        if (!mounted) return;
        _toast('Quotation created');
      }
      Navigator.of(context).pop(result);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.message);
    }
  }

  void _toast(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final stock = ref.watch(quoteStockProvider(_franchiseId)).asData?.value ?? const <String, int>{};
    return Scaffold(
      appBar: HeroAppBar(title: Text(_isEdit ? 'Amend quotation' : 'New quotation')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        children: [
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(LucideIcons.user, size: 18, color: mutedColor(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_customerName,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Delivery commitment as N days from the order date (max 3 digits).
          LabeledField(
            label: 'Deliver within (days)',
            child: TextFormField(
              controller: _deliveryDays,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              decoration: const InputDecoration(hintText: 'e.g. 7'),
            ),
          ),
          const SizedBox(height: 18),
          Text('Line items',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (_lines.isEmpty)
            AppCard(
              child: Row(
                children: [
                  Icon(LucideIcons.packagePlus, size: 18, color: mutedColor(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('No products yet — add one below.',
                        style: TextStyle(color: mutedColor(context))),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < _lines.length; i++) ...[
              _LineCard(
                line: _lines[i],
                available: _lines[i].productId == null ? null : stock[_lines[i].productId],
                onChanged: () => setState(() {}),
                onRemove: () => setState(() => _lines.removeAt(i)),
              ),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: _addProduct,
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Add product'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total (incl. GST)', style: TextStyle(color: mutedColor(context))),
                  Text(formatMoney(_grandTotal),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            PrimaryButton(
              label: _isEdit ? 'Save amendment' : 'Create quotation',
              icon: LucideIcons.fileText,
              loading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({
    required this.line,
    required this.onChanged,
    required this.onRemove,
    this.available,
  });
  final _DraftLine line;
  final int? available;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final over = available != null && line.quantity > available!;
    final warn = AppStatus.foreground(StatusTone.warning, dark);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(line.description,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: Icon(LucideIcons.x, size: 18, color: mutedColor(context)),
              ),
            ],
          ),
          Row(
            children: [
              Text('${formatMoney(line.unitPrice)} · GST ${line.gstPercent.toStringAsFixed(0)}%',
                  style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
              if (available != null) ...[
                const SizedBox(width: 8),
                Icon(over ? LucideIcons.triangleAlert : LucideIcons.package,
                    size: 13, color: over ? warn : mutedColor(context)),
                const SizedBox(width: 3),
                Text('$available in stock',
                    style: TextStyle(
                        fontSize: 12,
                        color: over ? warn : mutedColor(context),
                        fontWeight: over ? FontWeight.w600 : FontWeight.w400)),
              ],
            ],
          ),
          if (over)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Quantity exceeds available stock',
                  style: TextStyle(fontSize: 11.5, color: warn)),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              _QtyStepper(
                qty: line.quantity,
                onChanged: (q) {
                  line.quantity = q;
                  onChanged();
                },
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 92,
                child: TextFormField(
                  initialValue: line.discountPercent == 0
                      ? ''
                      : line.discountPercent.toStringAsFixed(0),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  decoration: const InputDecoration(labelText: 'Disc %', isDense: true),
                  onChanged: (v) {
                    line.discountPercent = double.tryParse(v) ?? 0;
                    onChanged();
                  },
                ),
              ),
              const Spacer(),
              Text(formatMoney(line.total),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }
}

class _QtyStepper extends StatelessWidget {
  const _QtyStepper({required this.qty, required this.onChanged});
  final int qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: qty > 1 ? () => onChanged(qty - 1) : null,
            icon: const Icon(LucideIcons.minus, size: 16),
          ),
          Text('$qty', style: const TextStyle(fontWeight: FontWeight.w700)),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => onChanged(qty + 1),
            icon: const Icon(LucideIcons.plus, size: 16),
          ),
        ],
      ),
    );
  }
}

