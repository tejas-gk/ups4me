import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/order.dart';

/// Capture UPS4ME (required for own-brand) + optional vendor serials for every
/// physical unit on the order, before the invoice is generated (SOW §6).
class SerialNumbersScreen extends ConsumerStatefulWidget {
  const SerialNumbersScreen({super.key, required this.orderId});
  final String orderId;

  @override
  ConsumerState<SerialNumbersScreen> createState() => _SerialNumbersScreenState();
}

class _SerialNumbersScreenState extends ConsumerState<SerialNumbersScreen> {
  late Future<OrderSerialSheet> _future;
  final Map<String, TextEditingController> _ups = {};
  final Map<String, TextEditingController> _vendor = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<OrderSerialSheet> _load() async {
    final sheet = await ref.read(ordersRepositoryProvider).getSerials(widget.orderId);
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

  Future<void> _save(OrderSerialSheet sheet) async {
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
      final result = await ref.read(ordersRepositoryProvider).setSerials(widget.orderId, units);
      ref.invalidate(orderSerialsProvider(widget.orderId));
      ref.invalidate(orderProvider(widget.orderId));
      ref.invalidate(invoicesForOrderProvider(widget.orderId));
      if (!mounted) return;
      if (result.invoiced) {
        _toast('Serials saved — invoice generated');
        Navigator.of(context).pop();
      } else {
        _toast('Saved. Enter every UPS4ME serial to generate the invoice.');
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
      appBar: HeroAppBar(title: const Text('Serial numbers')),
      body: FutureBuilder<OrderSerialSheet>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const LoadingView();
          }
          if (snap.hasError || !snap.hasData) {
            return ErrorRetry(
              message: 'Could not load the serial sheet',
              onRetry: () => setState(() => _future = _load()),
            );
          }
          final sheet = snap.data!;
          if (sheet.invoiced) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('The invoice is generated — serials are locked.',
                    style: TextStyle(color: mutedColor(context))),
              ),
            );
          }
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  children: [
                    for (final line in sheet.lines) _lineCard(context, line),
                  ],
                ),
              ),
              SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: PrimaryButton(
                  label: 'Save serials',
                  icon: LucideIcons.check,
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

  Widget _lineCard(BuildContext context, OrderSerialLine line) {
    final dupUps = _dupKeys(_ups, perProduct: false);
    final dupVendor = _dupKeys(_vendor, perProduct: true);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(line.productName,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              AppBadge(
                label: line.isOwnBrand ? 'UPS4ME' : 'Third-party',
                variant: line.isOwnBrand ? BadgeVariant.accent : BadgeVariant.secondary,
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final u in line.units) ...[
            Row(
              children: [
                Text('Unit ${u.unitIndex + 1}',
                    style: TextStyle(fontSize: 12, color: mutedColor(context))),
                const SizedBox(width: 8),
                if (u.auto && (u.ups4meSerial ?? '').isNotEmpty) ...[
                  Icon(LucideIcons.wandSparkles, size: 12, color: mutedColor(context)),
                  const SizedBox(width: 3),
                  Text('tagged stock — auto-filled',
                      style: TextStyle(fontSize: 11, color: mutedColor(context))),
                ] else if (line.isOwnBrand) ...[
                  Icon(LucideIcons.scanLine, size: 12, color: mutedColor(context)),
                  const SizedBox(width: 3),
                  Text('untagged — enter a serial to tag it',
                      style: TextStyle(fontSize: 11, color: mutedColor(context))),
                ],
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _ups['${line.productId}:${u.unitIndex}'],
              decoration: InputDecoration(
                labelText: line.isOwnBrand ? 'UPS4ME serial *' : 'UPS4ME serial',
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
