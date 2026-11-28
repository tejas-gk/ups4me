import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/dispatch_serial.dart';

/// Assign a specific HO serial-tracked unit to each requested unit (a tagged serial,
/// or a serial typed onto untagged stock), then lock the dispatch — reserving those
/// exact units and approving it. Mirrors the order serial-numbers screen.
class DispatchSerialsScreen extends ConsumerStatefulWidget {
  const DispatchSerialsScreen({super.key, required this.dispatchId, this.reedit = false});
  final String dispatchId;

  /// When true, the assigned executive is re-editing the picked units on an
  /// already-approved dispatch (before shipping) — the sheet reports `locked`
  /// but the backend still permits the write for the assignee.
  final bool reedit;

  @override
  ConsumerState<DispatchSerialsScreen> createState() => _DispatchSerialsScreenState();
}

class _DispatchSerialsScreenState extends ConsumerState<DispatchSerialsScreen> {
  late Future<DispatchSerialSheet> _future;
  final Map<String, TextEditingController> _ups = {};
  final Map<String, TextEditingController> _vendor = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<DispatchSerialSheet> _load() async {
    final sheet = await ref.read(dispatchRepositoryProvider).getSerials(widget.dispatchId);
    for (final line in sheet.lines) {
      for (final u in line.units) {
        final k = '${line.productId}:${u.unitIndex}';
        _ups.putIfAbsent(k, () => TextEditingController(text: u.ups4meSerial ?? ''));
        _vendor.putIfAbsent(k, () => TextEditingController(text: u.vendorSerial ?? ''));
      }
    }
    return sheet;
  }

  @override
  void dispose() {
    for (final c in [..._ups.values, ..._vendor.values]) {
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

  /// Client-side duplicate guard (UAT): a UPS4ME serial may appear only once on
  /// the sheet; a vendor serial only once per product. Returns the controller keys
  /// (`productId:unitIndex`) that clash. The server re-checks against stock.
  Set<String> _dupKeys(Map<String, TextEditingController> m, {required bool perProduct}) {
    final seen = <String, List<String>>{};
    m.forEach((k, c) {
      final v = c.text.trim().toLowerCase();
      if (v.isEmpty) return;
      final group = perProduct ? '${k.split(':').first}|$v' : v;
      (seen[group] ??= []).add(k);
    });
    return {
      for (final ks in seen.values)
        if (ks.length > 1) ...ks,
    };
  }

  String? _firstDuplicate() {
    final ups = _dupKeys(_ups, perProduct: false);
    if (ups.isNotEmpty) return 'Duplicate serial ${_ups[ups.first]!.text.trim()}';
    final ven = _dupKeys(_vendor, perProduct: true);
    if (ven.isNotEmpty) return 'Duplicate vendor serial ${_vendor[ven.first]!.text.trim()}';
    return null;
  }

  Future<void> _save(DispatchSerialSheet sheet) async {
    final dup = _firstDuplicate();
    if (dup != null) {
      _toast(dup);
      return;
    }
    final units = <Map<String, dynamic>>[];
    for (final line in sheet.lines) {
      for (final u in line.units) {
        final k = '${line.productId}:${u.unitIndex}';
        units.add({
          'product_id': line.productId,
          'unit_index': u.unitIndex,
          'ups4me_serial': _ups[k]?.text.trim(),
          'vendor_serial': _vendor[k]?.text.trim(),
        });
      }
    }
    setState(() => _saving = true);
    try {
      final result = await ref.read(dispatchRepositoryProvider).setSerials(widget.dispatchId, units);
      ref.invalidate(dispatchProvider(widget.dispatchId));
      if (!mounted) return;
      if (result.locked) {
        _toast(widget.reedit ? 'Picked units updated' : 'Dispatch locked — units reserved');
        Navigator.of(context).pop();
      } else {
        _toast('Saved. Assign a serial to every unit to lock.');
        setState(() {});
      }
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(
          leading: detailBackLeading(context),
          title: Text(widget.reedit ? 'Edit picked units' : 'Assign serials')),
      body: FutureBuilder<DispatchSerialSheet>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError || !snap.hasData) {
            return ErrorRetry(
              message: 'Could not load the serial sheet',
              onRetry: () => setState(() => _future = _load()),
            );
          }
          final sheet = snap.data!;
          // A locked sheet is read-only — unless the assigned executive is
          // re-editing an approved dispatch before shipping.
          if (sheet.locked && !widget.reedit) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('This dispatch is locked — serials are set.',
                    style: TextStyle(color: mutedColor(context))),
              ),
            );
          }
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  children: [for (final line in sheet.lines) _lineCard(context, line)],
                ),
              ),
              SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: PrimaryButton(
                  label: widget.reedit ? 'Save picked units' : 'Lock & approve dispatch',
                  icon: widget.reedit ? LucideIcons.save : LucideIcons.lock,
                  loading: _saving,
                  onPressed: () => _save(sheet),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _lineCard(BuildContext context, DispatchSerialLine line) {
    final muted = mutedColor(context);
    final dupUps = _dupKeys(_ups, perProduct: false);
    final dupVendor = _dupKeys(_vendor, perProduct: true);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(line.productName, style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('×${line.requestedQty}', style: TextStyle(color: muted)),
          ]),
          if (line.untaggedAvailable > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${line.untaggedAvailable} untagged in HO stock — type a serial to stamp one.',
                  style: TextStyle(fontSize: 11.5, color: muted)),
            ),
          const SizedBox(height: 8),
          for (final u in line.units) ...[
            Text('Unit ${u.unitIndex + 1}', style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 6),
            TextField(
              controller: _ups['${line.productId}:${u.unitIndex}'],
              decoration: InputDecoration(
                labelText: 'UPS4ME serial',
                isDense: true,
                errorText: dupUps.contains('${line.productId}:${u.unitIndex}') ? 'Duplicate serial' : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _vendor['${line.productId}:${u.unitIndex}'],
              decoration: InputDecoration(
                labelText: 'Vendor serial (optional)',
                isDense: true,
                errorText: dupVendor.contains('${line.productId}:${u.unitIndex}')
                    ? 'Duplicate vendor serial'
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
