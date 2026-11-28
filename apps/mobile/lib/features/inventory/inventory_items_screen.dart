import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/inventory_item.dart';
import '../../data/models/role.dart';

/// Serial-tracked units the actor owns (warehouse = HO stock; franchisee = theirs).
class InventoryItemsScreen extends ConsumerStatefulWidget {
  const InventoryItemsScreen({super.key});

  @override
  ConsumerState<InventoryItemsScreen> createState() => _InventoryItemsScreenState();
}

class _InventoryItemsScreenState extends ConsumerState<InventoryItemsScreen> {
  String _search = '';
  String _status = 'in_stock';
  late Future<List<InventoryItem>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<InventoryItem>> _load() async => (await ref
          .read(inventoryRepositoryProvider)
          .items(status: _status.isEmpty ? null : _status, search: _search, pageSize: 200))
      .items;

  void _reload() => setState(() => _future = _load());

  String? _busyId;

  /// Roles that may flag a unit in their own inventory as Faulty/Damaged (mirrors
  /// backend FAULTY_MARK_ROLES; ownership is enforced server-side).
  bool _canMarkFaulty(Role? r) =>
      r == Role.admin || (r?.isWarehouse ?? false) || (r?.isFranchisee ?? false);

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// Attach this unit's label or product photo. Both are OPTIONAL — tagging is
  /// never blocked on one — and re-uploading a kind replaces it.
  Future<void> _addUnitPhoto(InventoryItem it) async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(LucideIcons.tag),
              title: const Text('Label photo'),
              onTap: () => Navigator.pop(ctx, 'label_photo')),
          ListTile(
              leading: const Icon(LucideIcons.package),
              title: const Text('Product photo'),
              onTap: () => Navigator.pop(ctx, 'product_photo')),
        ]),
      ),
    );
    if (kind == null || !mounted) return;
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
    if (source == null || !mounted) return;
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 70);
    if (file == null || !mounted) return;
    setState(() => _busyId = it.id);
    try {
      await ref.read(inventoryRepositoryProvider).addItemMedia(
            it.id,
            kind: kind,
            dataBase64: base64Encode(await file.readAsBytes()),
          );
      if (mounted) _toast('Photo saved');
    } on ApiError catch (e) {
      if (mounted) _toast(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _markFaulty(InventoryItem it) async {
    final reasonCtrl = TextEditingController();
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Mark as faulty / damaged',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                '${it.productName} · ${(it.ups4meSerial ?? '').isNotEmpty ? it.ups4meSerial : 'untagged unit'}',
                style: AppText.small(ctx),
              ),
              const SizedBox(height: 12),
              LabeledField(
                label: 'Reason',
                child: TextField(
                  controller: reasonCtrl,
                  autofocus: true,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(hintText: 'e.g. Damaged in transit, does not power on'),
                  onChanged: (_) => setSheet(() {}),
                ),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: 'Mark faulty',
                icon: LucideIcons.triangleAlert,
                onPressed: reasonCtrl.text.trim().isEmpty
                    ? null
                    : () => Navigator.of(ctx).pop(reasonCtrl.text.trim()),
              ),
            ],
          ),
        ),
      ),
    );
    if (reason == null || reason.isEmpty) return;
    setState(() => _busyId = it.id);
    try {
      await ref.read(inventoryRepositoryProvider).markFaulty(it.id, reason);
      ref.invalidate(faultyItemsProvider);
      ref.invalidate(stockProvider);
      _toast('Unit marked faulty');
      _reload();
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    const chips = [('in_stock', 'In stock'), ('allocated', 'Allocated'), ('in_transit', 'In transit'), ('sold', 'Sold'), ('', 'All')];
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Stock units')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(LucideIcons.search, size: 18),
                hintText: 'Search by serial or product…',
                isDense: true,
              ),
              onChanged: (v) {
                _search = v;
                _reload();
              },
            ),
          ),
          const SizedBox(height: 6),
          FilterChipBar<(String, String)>(
            values: chips,
            selected: chips.firstWhere((c) => c.$1 == _status),
            labelFor: (c) => c.$2,
            onSelected: (c) {
              _status = c.$1;
              _reload();
            },
          ),
          Expanded(
            child: FutureBuilder<List<InventoryItem>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const LoadingView();
                }
                if (snap.hasError) {
                  return ErrorRetry(message: 'Could not load units', onRetry: _reload);
                }
                final list = snap.data ?? const [];
                if (list.isEmpty) {
                  return Center(child: Text('No units here.', style: TextStyle(color: mutedColor(context))));
                }
                return ListView.builder(
                  padding: kListPadding,
                  itemCount: list.length,
                  itemBuilder: (context, i) => _tile(list[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(InventoryItem it) {
    final canFlag = it.status == 'in_stock' &&
        _canMarkFaulty(ref.watch(sessionProvider).value?.role);
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: AppCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(LucideIcons.box, size: 18, color: mutedColor(context)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        (it.ups4meSerial ?? '').isNotEmpty
                            ? 'UPS4ME: ${it.ups4meSerial}'
                            : '(no serial)',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(it.productName + (it.vendorSerial != null ? ' · Vendor: ${it.vendorSerial}' : ''),
                        style: AppText.small(context)),
                  ],
                ),
              ),
              AppBadge(label: it.status.replaceAll('_', ' '), variant: BadgeVariant.outline),
              if ((it.ups4meSerial ?? '').isNotEmpty)
                IconButton(
                  tooltip: 'Unit photos',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.camera, size: 18),
                  onPressed: _busyId != null ? null : () => _addUnitPhoto(it),
                ),
              if (canFlag && (it.ups4meSerial ?? '').isNotEmpty)
                IconButton(
                  tooltip: 'Mark faulty',
                  visualDensity: VisualDensity.compact,
                  icon: _busyId == it.id
                      ? const SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(LucideIcons.triangleAlert,
                          size: 18,
                          color: AppStatus.foreground(
                              StatusTone.danger, Theme.of(context).brightness == Brightness.dark)),
                  onPressed: _busyId != null ? null : () => _markFaulty(it),
                ),
            ],
          ),
        ),
      );
  }
}
