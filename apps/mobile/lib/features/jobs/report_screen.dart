import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/installation_report.dart';
import '../../data/models/product.dart';
import '../../data/models/product_type.dart';
import 'media_section.dart';

const int _minPhotos = 4;

/// Per-product editable state on the report.
class _ItemState {
  _ItemState({
    required this.productId,
    required this.description,
    required this.installed,
    required this.qty,
    String? reason,
  }) : reason = TextEditingController(text: reason ?? '');

  final String? productId;
  final String description;
  bool installed;
  int qty;
  final TextEditingController reason;
  final Map<String, TextEditingController> readingText = {};
  final Map<String, String?> readingDropdown = {};

  void dispose() {
    reason.dispose();
    for (final c in readingText.values) {
      c.dispose();
    }
  }
}

/// Commissioning report (SOW §7): choose installed products (or not-installed +
/// reason), capture dynamic readings per the product's type, and ≥4 site photos.
/// Serials are auto-assumed from the order — not entered here.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key, required this.jobId});
  final String jobId;

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _remarks = TextEditingController();
  final List<_ItemState> _items = [];
  List<Product> _products = const [];
  List<ProductType> _types = const [];
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final job = await ref.read(jobProvider(widget.jobId).future);
      _products = await ref.read(productsProvider.future);
      _types = await ref.read(productTypesProvider.future);
      final report = await ref.read(installationsRepositoryProvider).getReport(widget.jobId);
      _remarks.text = report?.remarks ?? '';
      final existing = {for (final it in report?.items ?? const <ReportItem>[]) it.productId: it};
      for (final ji in job.items) {
        final ex = existing[ji.productId];
        final state = _ItemState(
          productId: ji.productId,
          description: ji.description ?? 'Product',
          installed: ex?.installed ?? true,
          qty: ex?.installedQty ?? ji.quantity,
          reason: ex?.notInstalledReason,
        );
        for (final f in _readingsFor(ji.productId)) {
          if (f.isDropdown) {
            state.readingDropdown[f.name] = ex?.readings[f.name]?.toString();
          } else {
            state.readingText[f.name] =
                TextEditingController(text: ex?.readings[f.name]?.toString() ?? '');
          }
        }
        _items.add(state);
      }
    } catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ProductTypeField> _readingsFor(String? productId) {
    final product = _products.where((p) => p.id == productId);
    if (product.isEmpty || product.first.productTypeId == null) return const [];
    final type = _types.where((t) => t.id == product.first.productTypeId);
    return type.isEmpty ? const [] : type.first.readingFields;
  }

  @override
  void dispose() {
    _remarks.dispose();
    for (final it in _items) {
      it.dispose();
    }
    super.dispose();
  }

  List<ReportItem> _buildItems() => [
        for (final it in _items)
          ReportItem(
            productId: it.productId,
            installed: it.installed,
            installedQty: it.qty,
            notInstalledReason: it.installed ? null : it.reason.text.trim(),
            readings: {
              for (final f in _readingsFor(it.productId))
                if (it.installed)
                  f.name: f.isDropdown
                      ? it.readingDropdown[f.name]
                      : (f.isNumber
                          ? num.tryParse(it.readingText[f.name]?.text.trim() ?? '')
                          : it.readingText[f.name]?.text.trim()),
            }..removeWhere((_, v) => v == null || '$v'.isEmpty),
          ),
      ];

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _save({required bool finalize}) async {
    setState(() => _saving = true);
    try {
      await ref.read(installationsRepositoryProvider).saveReport(
            widget.jobId,
            remarks: _remarks.text.trim(),
            items: _buildItems(),
            finalize: finalize,
          );
      ref.invalidate(jobProvider(widget.jobId));
      await ref.read(jobsProvider.notifier).refresh();
      if (!mounted) return;
      _toast(finalize ? 'Report submitted' : 'Draft saved');
      if (finalize) Navigator.of(context).pop();
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = ref.watch(jobMediaProvider(widget.jobId)).value ?? const [];
    final photoCount = photos.where((m) => !m.isSignature).length;
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Commissioning report')),
      body: _loading
          ? const LoadingView()
          : _error != null
              ? ErrorRetry(message: _error.toString(), onRetry: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                    _items.clear();
                  });
                  _load();
                })
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  children: [
                    SectionLabel('Installed products'),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _items.length; i++) ...[
                      _itemCard(_items[i]),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 12),
                    LabeledField(
                      label: 'Remarks (optional)',
                      child: TextFormField(
                        controller: _remarks,
                        maxLines: 3,
                        decoration: const InputDecoration(hintText: 'Anything worth noting'),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        SectionLabel('Site photos (min $_minPhotos)'),
                        const Spacer(),
                        Text('$photoCount/$_minPhotos',
                            style: TextStyle(
                                color: photoCount >= _minPhotos
                                    ? null
                                    : mutedColor(context),
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    MediaSection(jobId: widget.jobId),
                  ],
                ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: AppButton.outline(
                      label: 'Save draft',
                      onPressed: _saving ? null : () => _save(finalize: false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PrimaryButton(
                      label: 'Submit report',
                      icon: LucideIcons.fileCheck,
                      loading: _saving,
                      onPressed: () => _save(finalize: true),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _itemCard(_ItemState it) {
    final readings = _readingsFor(it.productId);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(it.description, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              Switch(
                value: it.installed,
                onChanged: (v) => setState(() => it.installed = v),
              ),
            ],
          ),
          Text(it.installed ? 'Installed' : 'Not installed',
              style: TextStyle(fontSize: 12, color: mutedColor(context))),
          if (!it.installed) ...[
            const SizedBox(height: 8),
            TextField(
              controller: it.reason,
              decoration: const InputDecoration(labelText: 'Reason not installed *', isDense: true),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text('Qty', style: TextStyle(color: mutedColor(context))),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: it.qty > 1 ? () => setState(() => it.qty--) : null,
                  icon: const Icon(LucideIcons.minus, size: 16),
                ),
                Text('${it.qty}', style: const TextStyle(fontWeight: FontWeight.w700)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => it.qty++),
                  icon: const Icon(LucideIcons.plus, size: 16),
                ),
              ],
            ),
            if (readings.isNotEmpty) ...[
              const Divider(height: 16),
              Text('Readings', style: TextStyle(fontSize: 12, color: mutedColor(context))),
              const SizedBox(height: 8),
              for (final f in readings) ...[
                _readingField(it, f),
                const SizedBox(height: 10),
              ],
            ],
          ],
        ],
      ),
    );
  }

  Widget _readingField(_ItemState it, ProductTypeField f) {
    final label = '${f.name}${f.required ? ' *' : ''}';
    if (f.isDropdown) {
      return LabeledField(
        label: label,
        child: DropdownButtonFormField<String>(
          initialValue: it.readingDropdown[f.name],
          isExpanded: true,
          decoration: const InputDecoration(isDense: true),
          items: [for (final o in f.options) DropdownMenuItem(value: o, child: Text(o))],
          onChanged: (v) => setState(() => it.readingDropdown[f.name] = v),
        ),
      );
    }
    return LabeledField(
      label: label,
      child: TextField(
        controller: it.readingText[f.name],
        keyboardType: f.isNumber
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        inputFormatters:
            f.isNumber ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))] : null,
        decoration: const InputDecoration(isDense: true),
      ),
    );
  }
}
