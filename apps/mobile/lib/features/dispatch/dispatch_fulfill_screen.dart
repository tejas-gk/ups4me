import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/dispatch_order.dart';
import '../../data/models/inventory_item.dart';

/// Warehouse picks the exact serial-tracked units to send for a request.
class DispatchFulfillScreen extends ConsumerStatefulWidget {
  const DispatchFulfillScreen({super.key, required this.order});
  final DispatchOrder order;

  @override
  ConsumerState<DispatchFulfillScreen> createState() => _DispatchFulfillScreenState();
}

class _DispatchFulfillScreenState extends ConsumerState<DispatchFulfillScreen> {
  final _selected = <String>{};
  late Future<List<InventoryItem>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<InventoryItem>> _load() async {
    final want = {for (final l in widget.order.lines) l.productId};
    final page = await ref.read(inventoryRepositoryProvider).items(status: 'in_stock', pageSize: 200);
    return page.items.where((i) => want.contains(i.productId)).toList();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  int _requestedFor(String? productId) =>
      widget.order.lines.where((l) => l.productId == productId).fold(0, (s, l) => s + l.requestedQty);

  Future<void> _submit() async {
    if (_selected.isEmpty) {
      _toast('Select at least one unit');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(dispatchRepositoryProvider).fulfill(widget.order.id, itemIds: _selected.toList());
      if (!mounted) return;
      _toast('Fulfilled — stock reserved');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(title: Text('Pick units · ${widget.order.dispatchNumber}')),
      body: FutureBuilder<List<InventoryItem>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const LoadingView();
          }
          if (snap.hasError) {
            return ErrorRetry(message: 'Could not load stock', onRetry: () => setState(() => _future = _load()));
          }
          final items = snap.data ?? const [];
          // Group by product.
          final byProduct = <String?, List<InventoryItem>>{};
          for (final it in items) {
            byProduct.putIfAbsent(it.productId, () => []).add(it);
          }
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    for (final line in widget.order.lines) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 6),
                        child: Row(children: [
                          Expanded(child: Text(line.productName, style: const TextStyle(fontWeight: FontWeight.w700))),
                          Text('need ${line.requestedQty}', style: AppText.small(context)),
                        ]),
                      ),
                      if ((byProduct[line.productId] ?? const []).isEmpty)
                        Text('No units in HO stock.', style: AppText.small(context))
                      else
                        for (final it in byProduct[line.productId]!)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: _selected.contains(it.id),
                            onChanged: (v) {
                              setState(() {
                                if (v == true) {
                                  final picked = _selected
                                      .where((id) => byProduct[line.productId]!.any((x) => x.id == id))
                                      .length;
                                  if (picked >= _requestedFor(line.productId)) {
                                    _toast('You can send at most ${_requestedFor(line.productId)} of ${line.productName}');
                                    return;
                                  }
                                  _selected.add(it.id);
                                } else {
                                  _selected.remove(it.id);
                                }
                              });
                            },
                            title: Text((it.ups4meSerial ?? '').isNotEmpty
                                ? 'UPS4ME: ${it.ups4meSerial}'
                                : '(no serial)'),
                            subtitle:
                                it.vendorSerial != null ? Text('Vendor: ${it.vendorSerial}') : null,
                          ),
                    ],
                  ],
                ),
              ),
              SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: PrimaryButton(
                  label: 'Fulfill with ${_selected.length} unit(s)',
                  icon: LucideIcons.check,
                  loading: _busy,
                  onPressed: _submit,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
