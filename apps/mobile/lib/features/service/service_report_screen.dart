import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/product.dart';
import '../../data/models/product_type.dart';
import '../../data/models/service_report.dart';
import '../../data/models/service_request.dart';
import 'service_media_section.dart';

const int _minPhotos = 2;

/// Per-service-item editable state on the commissioning report.
class _ItemState {
  _ItemState({required this.productId, required this.description, String? note})
      : note = TextEditingController(text: note ?? '');
  final String? productId;
  final String description;
  final TextEditingController note;
  final Map<String, TextEditingController> readingText = {};
  final Map<String, String?> readingDropdown = {};

  void dispose() {
    note.dispose();
    for (final c in readingText.values) {
      c.dispose();
    }
  }
}

/// Service commissioning report (SOW §22): issue + fix summary, per-product
/// dynamic readings from the product type, and ≥2 service photos. Submitting
/// finalizes the report (records the commissioning timestamp).
class ServiceReportScreen extends ConsumerStatefulWidget {
  const ServiceReportScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<ServiceReportScreen> createState() => _ServiceReportScreenState();
}

class _ServiceReportScreenState extends ConsumerState<ServiceReportScreen> {
  final _issue = TextEditingController();
  final _fix = TextEditingController();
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
      final req = await ref.read(serviceProvider(widget.requestId).future);
      _products = await ref.read(productsProvider.future);
      _types = await ref.read(productTypesProvider.future);
      final report = await ref.read(serviceRepositoryProvider).getReport(widget.requestId);
      _issue.text = report?.issueSummary ?? '';
      _fix.text = report?.fixSummary ?? '';
      _remarks.text = report?.remarks ?? '';
      final existing = {
        for (final it in report?.items ?? const <ServiceReportItem>[]) it.productId: it
      };
      // One report line per product under service; fall back to a single line.
      final serviceItems = req.items.isNotEmpty
          ? req.items
          : [ServiceItem(productId: null, description: 'Service', quantity: 1)];
      for (final si in serviceItems) {
        final ex = existing[si.productId];
        final state = _ItemState(
          productId: si.productId,
          description: si.description,
          note: ex?.note,
        );
        for (final f in _readingsFor(si.productId)) {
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
    _issue.dispose();
    _fix.dispose();
    _remarks.dispose();
    for (final it in _items) {
      it.dispose();
    }
    super.dispose();
  }

  List<Map<String, dynamic>> _buildItems() => [
        for (final it in _items)
          {
            'product_id': it.productId,
            'note': it.note.text.trim().isEmpty ? null : it.note.text.trim(),
            'readings': {
              for (final f in _readingsFor(it.productId))
                f.name: f.isDropdown
                    ? it.readingDropdown[f.name]
                    : (f.isNumber
                        ? num.tryParse(it.readingText[f.name]?.text.trim() ?? '')
                        : it.readingText[f.name]?.text.trim()),
            }..removeWhere((_, v) => v == null || '$v'.isEmpty),
          },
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
      await ref.read(serviceRepositoryProvider).saveReport(
            widget.requestId,
            issueSummary: _issue.text.trim().isEmpty ? null : _issue.text.trim(),
            fixSummary: _fix.text.trim().isEmpty ? null : _fix.text.trim(),
            remarks: _remarks.text.trim().isEmpty ? null : _remarks.text.trim(),
            items: _buildItems(),
            finalize: finalize,
          );
      ref.invalidate(serviceReportProvider(widget.requestId));
      ref.invalidate(serviceProvider(widget.requestId));
      await ref.read(servicesProvider.notifier).refresh();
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
    final photos = ref.watch(serviceMediaProvider(widget.requestId)).value ?? const [];
    final photoCount = photos.where((m) => m.kind != 'signature').length;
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
                    SectionLabel('Diagnosis'),
                    const SizedBox(height: 8),
                    LabeledField(
                      label: 'Issue summary *',
                      child: TextFormField(
                        controller: _issue,
                        maxLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(hintText: 'What was wrong'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    LabeledField(
                      label: 'Fix summary *',
                      child: TextFormField(
                        controller: _fix,
                        maxLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(hintText: 'What was done to fix it'),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SectionLabel('Product readings'),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _items.length; i++) ...[
                      _itemCard(_items[i]),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 8),
                    LabeledField(
                      label: 'Remarks (optional)',
                      child: TextFormField(
                        controller: _remarks,
                        maxLines: 2,
                        decoration: const InputDecoration(hintText: 'Anything worth noting'),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        SectionLabel('Service photos (min $_minPhotos)'),
                        const Spacer(),
                        Text('$photoCount/$_minPhotos',
                            style: TextStyle(
                                color: photoCount >= _minPhotos ? null : mutedColor(context),
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ServiceMediaSection(serviceId: widget.requestId),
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
          Text(it.description, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(
            controller: it.note,
            decoration: const InputDecoration(labelText: 'Note (optional)', isDense: true),
          ),
          if (readings.isNotEmpty) ...[
            const Divider(height: 20),
            Text('Readings', style: TextStyle(fontSize: 12, color: mutedColor(context))),
            const SizedBox(height: 8),
            for (final f in readings) ...[
              _readingField(it, f),
              const SizedBox(height: 10),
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
