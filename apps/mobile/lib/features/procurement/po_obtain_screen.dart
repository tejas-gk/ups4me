import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/product.dart';
import '../../data/models/product_type.dart';
import '../../data/models/purchase_order.dart';
import '../../data/serial_draft.dart';
import '../jobs/signature_pad.dart';
import 'serial_wizard_screen.dart';

/// One physical unit being received on the selected line.
class _Unit {
  String ups = '';
  String vendor = '';
}

// Evidence minimum — mirrors backend procurement_service.MIN_SHIPMENT_PHOTOS.
// One order-level photo set, no upper limit. The per-unit label/product shots
// moved onto the serialised unit itself (optional there).
const _kShipmentMin = 2;

/// Receive a vendor PO into inventory (SOW §12), one line at a time and in as
/// many goes as the vendor delivers: pick a line → enter the quantity that
/// arrived (≤ what is still due) → optionally register serials for exactly those
/// units → confirm. Serials stay OPTIONAL (skip to land untagged stock).
///
/// Evidence (shipment photos + receiver signature) is PO-level and
/// cumulative: it must exist before the first receipt; later receipts may add
/// more photos (there is no upper limit).
class PoObtainScreen extends ConsumerStatefulWidget {
  const PoObtainScreen({super.key, required this.po});
  final PurchaseOrder po;

  @override
  ConsumerState<PoObtainScreen> createState() => _PoObtainScreenState();
}

class _PoObtainScreenState extends ConsumerState<PoObtainScreen> {
  late PurchaseOrder _po = widget.po;
  final _delivered = TextEditingController();
  final _note = TextEditingController();
  final _qty = TextEditingController();
  String? _lineId;
  List<_Unit> _units = [];
  int _shipmentPhotos = 0;
  bool _hasSignature = false;
  bool _mediaLoaded = false;
  bool _busy = false;

  PurchaseOrderLine? get _line => _po.lines.where((l) => l.id == _lineId).firstOrNull;
  String get _draftKey => '${_po.id}_${_lineId ?? ''}';
  int get _qtyValue => int.tryParse(_qty.text.trim()) ?? 0;
  int get _registered => _units.where((u) => u.ups.trim().isNotEmpty).length;

  @override
  void initState() {
    super.initState();
    _selectFirstOpen();
    _loadMedia();
  }

  @override
  void dispose() {
    for (final c in [_delivered, _note, _qty]) {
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

  /// Evidence already on the server (earlier receipts / an interrupted session).
  Future<void> _loadMedia() async {
    try {
      final counts = await ref.read(procurementRepositoryProvider).mediaCounts(_po.id);
      if (!mounted) return;
      setState(() {
        // Legacy POs stored the same evidence under label/product kinds.
        _shipmentPhotos = (counts['shipment_photo'] ?? 0) +
            (counts['label_photo'] ?? 0) +
            (counts['product_photo'] ?? 0);
        _hasSignature = (counts['receiver_signature'] ?? 0) > 0;
        _mediaLoaded = true;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _mediaLoaded = true);
      _toast(e.message);
    }
  }

  void _selectFirstOpen() {
    final open = _po.lines.where((l) => !l.isComplete).firstOrNull;
    if (open != null) _selectLine(open);
  }

  void _selectLine(PurchaseOrderLine ln) {
    _lineId = ln.id;
    _qty.text = '${ln.remaining}';
    _units = [for (var i = 0; i < ln.remaining; i++) _Unit()];
    _loadDraft();
  }

  /// Resize the serial rows to the entered quantity, keeping what was typed.
  void _onQtyChanged() {
    final n = _qtyValue.clamp(0, _line?.remaining ?? 0);
    setState(() {
      if (_units.length > n) {
        _units = _units.sublist(0, n);
      } else {
        _units = [..._units, for (var i = _units.length; i < n; i++) _Unit()];
      }
    });
  }

  Future<void> _loadDraft() async {
    final key = _draftKey;
    final saved = await SerialDraft.load(key);
    if (saved.isEmpty || !mounted || key != _draftKey) return;
    for (var k = 0; k < _units.length; k++) {
      final e = saved['$k'];
      if (e != null) {
        _units[k].ups = e['ups'] ?? '';
        _units[k].vendor = e['vendor'] ?? '';
      }
    }
    setState(() {});
  }

  Future<void> _openWizard() async {
    final ln = _line;
    if (ln == null || _units.isEmpty) return;
    final products = await ref.read(productsProvider.future);
    final types = await ref.read(productTypesProvider.future);
    if (!mounted) return;
    final slots = [for (final u in _units) _slotFor(ln, u, products, types)];
    final result = await Navigator.of(context, rootNavigator: true).push<SerialResult>(
      MaterialPageRoute(
        builder: (_) => SerialWizardScreen(
          title: 'Register serials',
          slots: slots,
          draftKey: _draftKey,
        ),
      ),
    );
    if (result != null) {
      for (var k = 0; k < _units.length && k < result.length; k++) {
        _units[k].ups = result[k].ups;
        _units[k].vendor = result[k].vendor;
      }
      setState(() {});
    }
  }

  SerialSlot _slotFor(PurchaseOrderLine ln, _Unit u, List<Product> products, List<ProductType> types) {
    final p = products.where((x) => x.id == ln.productId).firstOrNull;
    final typeName = p?.productTypeId == null
        ? null
        : types.where((t) => t.id == p!.productTypeId).firstOrNull?.name;
    return SerialSlot(
      productName: p?.name ?? ln.description,
      code: p?.code,
      model: p?.model,
      typeName: typeName,
      description: p?.description,
      specs: p?.values ?? const {},
      ups: u.ups,
      vendor: u.vendor,
    );
  }

  Future<void> _addPhoto(String kind) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(LucideIcons.camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(
              leading: const Icon(LucideIcons.image),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    try {
      await ref.read(procurementRepositoryProvider)
          .addMedia(_po.id, kind: kind, dataBase64: base64Encode(bytes));
      setState(() {
        if (kind == 'shipment_photo') _shipmentPhotos++;
      });
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _addSignature() async {
    final b64 = await captureSignature(context);
    if (b64 == null) return;
    try {
      await ref.read(procurementRepositoryProvider)
          .addMedia(_po.id, kind: 'receiver_signature', dataBase64: b64);
      setState(() => _hasSignature = true);
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _submit() async {
    final ln = _line;
    if (ln == null) {
      _toast('Select a line to receive');
      return;
    }
    final qty = _qtyValue;
    if (qty < 1 || qty > ln.remaining) {
      _toast('Enter a quantity between 1 and ${ln.remaining}');
      return;
    }
    // Serials optional: none registered → land the units untagged.
    final units = _registered == 0
        ? const <Map<String, dynamic>>[]
        : [
            for (final u in _units.take(qty))
              {'ups4me_serial': u.ups.trim(), 'vendor_serial': u.vendor.trim()},
          ];
    final draftKey = _draftKey;
    setState(() => _busy = true);
    try {
      final updated = await ref.read(procurementRepositoryProvider).obtain(_po.id, {
        // accepted_by is auto-stamped server-side with the executive's name.
        'delivered_by': _delivered.text.trim(),
        'note': _note.text.trim(),
        'lines': [
          {'line_id': ln.id, 'quantity': qty, 'units': units},
        ],
      });
      await SerialDraft.clear(draftKey);
      ref.invalidate(purchaseOrderProvider(_po.id));
      await ref.read(purchaseOrdersProvider.notifier).refresh();
      if (!mounted) return;
      if (updated.status == PurchaseOrderStatus.received) {
        _toast('Stock obtained — added to inventory');
        Navigator.of(context).pop();
        return;
      }
      final due = updated.totalUnits - updated.receivedUnits;
      _toast('Received $qty unit${qty == 1 ? '' : 's'} — $due still due');
      setState(() {
        _po = updated;
        _lineId = null;
        _units = [];
        _qty.clear();
        _selectFirstOpen();
      });
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ln = _line;
    final qty = _units.length;
    final allTagged = qty > 0 && _registered == qty;
    final evidenceDone =
        _shipmentPhotos >= _kShipmentMin && _hasSignature;
    final heading = Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    return Scaffold(
      appBar: HeroAppBar(title: Text('Obtain ${_po.poNumber}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text('1 · Select a line', style: heading),
          const SizedBox(height: 4),
          Text('${_po.receivedUnits} of ${_po.totalUnits} units received so far. '
              'Receive each line separately, in as many goes as needed.',
              style: AppText.small(context)),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (var i = 0; i < _po.lines.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _lineTile(_po.lines[i], dark),
              ],
            ]),
          ),
          if (ln != null) ...[
            const SizedBox(height: 16),
            Text('2 · Quantity received', style: heading),
            const SizedBox(height: 10),
            LabeledField(
              label: 'Quantity received',
              child: TextField(
                controller: _qty,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => _onQtyChanged(),
                decoration: InputDecoration(
                  hintText: '1 – ${ln.remaining}',
                  helperText: '${ln.remaining} still due on ${ln.description}',
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('3 · Serial numbers', style: heading),
            const SizedBox(height: 4),
            Text('Optional — register serials for these units now, or skip to store them '
                'as "untagged" and serialise later (at inventory, dispatch, receiving, or the order).',
                style: AppText.small(context)),
            const SizedBox(height: 12),
            AppCard(
              child: Column(children: [
                Row(children: [
                  Icon(allTagged ? LucideIcons.circleCheck : LucideIcons.scanLine,
                      size: 20,
                      color: allTagged
                          ? AppStatus.foreground(StatusTone.success, dark)
                          : Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('$_registered of $qty serials registered',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(allTagged
                          ? 'All units tagged.'
                          : '${qty - _registered} will be stored untagged.',
                          style: AppText.small(context)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 12),
                PrimaryButton(
                  label: _registered == 0 ? 'Register serials' : 'Continue registering',
                  icon: LucideIcons.scanLine,
                  onPressed: qty == 0 ? null : _openWizard,
                ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          Text('Evidence', style: heading),
          const SizedBox(height: 4),
          Text(
              evidenceDone && _po.status == PurchaseOrderStatus.partiallyReceived
                  ? 'Captured on an earlier receipt — add more photos if useful.'
                  : 'Required before the first receipt.',
              style: AppText.small(context)),
          const SizedBox(height: 10),
          AppCard(
            child: Column(children: [
              _evidenceRow('Shipment photos (min $_kShipmentMin)', _shipmentPhotos,
                  () => _addPhoto('shipment_photo')),
              const Divider(height: 18),
              Row(children: [
                Icon(_hasSignature ? LucideIcons.circleCheck : LucideIcons.penTool,
                    size: 18,
                    color: _hasSignature ? AppStatus.foreground(StatusTone.success, dark) : mutedColor(context)),
                const SizedBox(width: 10),
                const Expanded(child: Text('Receiver signature')),
                AppButton.ghost(
                    label: _hasSignature ? 'Redo' : 'Capture',
                    icon: LucideIcons.penTool,
                    size: AppButtonSize.sm,
                    onPressed: _mediaLoaded ? _addSignature : null),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: 'Delivered by (optional)',
            child: TextField(controller: _delivered, decoration: const InputDecoration(hintText: 'Courier / person')),
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Note (optional)',
            child: TextField(controller: _note, maxLines: 2),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: 'Confirm received',
            icon: LucideIcons.packageCheck,
            loading: _busy,
            onPressed: ln == null ? null : _submit,
          ),
        ],
      ),
    );
  }

  Widget _lineTile(PurchaseOrderLine l, bool dark) {
    final selected = l.id == _lineId;
    final done = l.isComplete;
    final muted = mutedColor(context);
    return InkWell(
      onTap: done || _busy ? null : () => setState(() => _selectLine(l)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Icon(
            done
                ? LucideIcons.circleCheck
                : selected
                    ? LucideIcons.circleDot
                    : LucideIcons.circle,
            size: 20,
            color: done
                ? AppStatus.foreground(StatusTone.success, dark)
                : selected
                    ? Theme.of(context).colorScheme.primary
                    : muted,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.description,
                  style: TextStyle(fontWeight: FontWeight.w600, color: done ? muted : null)),
              const SizedBox(height: 2),
              Text('Received ${l.receivedQty} of ${l.quantity}',
                  style: TextStyle(fontSize: 12.5, color: muted)),
            ]),
          ),
          if (done) StatusPill(label: 'Done', tone: StatusTone.success),
        ]),
      ),
    );
  }

  Widget _evidenceRow(String label, int count, VoidCallback onAdd) => Row(children: [
        Icon(count > 0 ? LucideIcons.circleCheck : LucideIcons.camera,
            size: 18,
            color: count > 0
                ? AppStatus.foreground(StatusTone.success, Theme.of(context).brightness == Brightness.dark)
                : mutedColor(context)),
        const SizedBox(width: 10),
        Expanded(child: Text(label)),
        Text('$count', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(width: 8),
        AppButton.ghost(
            label: 'Add',
            icon: LucideIcons.plus,
            size: AppButtonSize.sm,
            onPressed: !_mediaLoaded ? null : onAdd),
      ]);
}
