import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/serial_draft.dart';

/// One unit to serialise — carries the product details shown to the operator.
class SerialSlot {
  SerialSlot({
    required this.productName,
    this.code,
    this.model,
    this.typeName,
    this.description,
    this.specs = const {},
    this.itemId,
    String? ups,
    String? vendor,
  })  : ups = ups ?? '',
        vendor = vendor ?? '';

  final String productName;
  final String? code;
  final String? model;
  final String? typeName;
  final String? description;
  final Map<String, dynamic> specs;

  /// Present in tag mode — the inventory unit to serialise on the server.
  final String? itemId;

  String ups;
  String vendor;
  bool committed = false; // tag mode: already serialised on the server
}

/// The result of a draft-mode wizard: one entry per slot (blank = leave untagged).
typedef SerialResult = List<({String ups, String vendor})>;

/// A one-unit-per-page serial-entry wizard used across the serialisation flow:
///  • draft mode (procurement obtain) — persists locally per keystroke and returns
///    the collected serials; empty entries stay untagged.
///  • tag mode — serialises each unit on the server as you advance.
class SerialWizardScreen extends ConsumerStatefulWidget {
  const SerialWizardScreen({
    super.key,
    required this.title,
    required this.slots,
    this.draftKey,
    this.onTag,
    this.requireUps = false,
  });

  final String title;
  final List<SerialSlot> slots;

  /// Draft mode: local-draft key (survives app close). Result returned on finish.
  final String? draftKey;

  /// Tag mode: commit one unit to the server (UPS4ME mandatory, vendor optional).
  final Future<void> Function(String itemId, String ups, String? vendor)? onTag;

  /// When true a UPS4ME serial is required to advance (tag mode default).
  final bool requireUps;

  @override
  ConsumerState<SerialWizardScreen> createState() => _SerialWizardScreenState();
}

class _SerialWizardScreenState extends ConsumerState<SerialWizardScreen> {
  int _i = 0;
  bool _busy = false;
  late final TextEditingController _ups;
  late final TextEditingController _vendor;

  bool get _tagMode => widget.onTag != null;

  @override
  void initState() {
    super.initState();
    _ups = TextEditingController();
    _vendor = TextEditingController();
    _loadDraftThenBind();
  }

  Future<void> _loadDraftThenBind() async {
    if (widget.draftKey != null) {
      final saved = await SerialDraft.load(widget.draftKey!);
      for (var k = 0; k < widget.slots.length; k++) {
        final e = saved['$k'];
        if (e != null) {
          widget.slots[k].ups = e['ups'] ?? '';
          widget.slots[k].vendor = e['vendor'] ?? '';
        }
      }
    }
    if (mounted) setState(_bindControllers);
  }

  void _bindControllers() {
    final s = widget.slots[_i];
    _ups.text = s.ups;
    _vendor.text = s.vendor;
  }

  @override
  void dispose() {
    _ups.dispose();
    _vendor.dispose();
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  void _stashCurrent() {
    final s = widget.slots[_i];
    s.ups = _ups.text.trim();
    s.vendor = _vendor.text.trim();
    if (widget.draftKey != null) {
      SerialDraft.save(widget.draftKey!, {
        for (var k = 0; k < widget.slots.length; k++)
          if (widget.slots[k].ups.isNotEmpty || widget.slots[k].vendor.isNotEmpty)
            '$k': {'ups': widget.slots[k].ups, 'vendor': widget.slots[k].vendor},
      });
    }
  }

  static String _norm(String v) => v.trim().toLowerCase();

  /// Client-side duplicate guard (UAT): a UPS4ME serial may appear only once in the
  /// wizard; a vendor serial only once per product. The server re-checks against
  /// existing stock. Returns the first clashing slot index, or null.
  int? _dupUpsAt(int i, String ups) {
    final n = _norm(ups);
    if (n.isEmpty) return null;
    for (var k = 0; k < widget.slots.length; k++) {
      if (k != i && _norm(widget.slots[k].ups) == n) return k;
    }
    return null;
  }

  int? _dupVendorAt(int i, String vendor) {
    final n = _norm(vendor);
    if (n.isEmpty) return null;
    final product = widget.slots[i].productName;
    for (var k = 0; k < widget.slots.length; k++) {
      if (k != i &&
          widget.slots[k].productName == product &&
          _norm(widget.slots[k].vendor) == n) {
        return k;
      }
    }
    return null;
  }

  /// First duplicate anywhere in the wizard, as a user-facing message.
  String? _anyDuplicate() {
    for (var k = 0; k < widget.slots.length; k++) {
      final s = widget.slots[k];
      if (_dupUpsAt(k, s.ups) != null) return 'Duplicate serial ${s.ups}';
      if (_dupVendorAt(k, s.vendor) != null) return 'Duplicate vendor serial ${s.vendor}';
    }
    return null;
  }

  Future<void> _finish() async {
    _stashCurrent();
    final dup = _anyDuplicate();
    if (dup != null) {
      _toast(dup);
      return;
    }
    if (widget.draftKey != null) {
      Navigator.of(context).pop<SerialResult>(
        [for (final s in widget.slots) (ups: s.ups, vendor: s.vendor)],
      );
    } else {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _next() async {
    final s = widget.slots[_i];
    final ups = _ups.text.trim();
    if (!s.committed) {
      if (_dupUpsAt(_i, ups) != null) {
        _toast('Duplicate serial $ups');
        return;
      }
      if (_dupVendorAt(_i, _vendor.text) != null) {
        _toast('Duplicate vendor serial ${_vendor.text.trim()}');
        return;
      }
    }
    // Tag mode: commit this unit to the server before advancing (unless skipped).
    if (_tagMode && !s.committed) {
      if (ups.isEmpty) {
        if (widget.requireUps) {
          _toast('Enter a UPS4ME serial, or tap Skip');
          return;
        }
      } else {
        setState(() => _busy = true);
        try {
          await widget.onTag!(s.itemId!, ups, _vendor.text.trim());
          s.committed = true;
        } on ApiError catch (e) {
          _toast(e.message);
          return;
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      }
    }
    _stashCurrent();
    if (_i >= widget.slots.length - 1) {
      await _finish();
      return;
    }
    setState(() {
      _i++;
      _bindControllers();
    });
  }

  void _back() {
    _stashCurrent();
    if (_i == 0) return;
    setState(() {
      _i--;
      _bindControllers();
    });
  }

  Future<void> _skipRemaining() async {
    // Draft mode: leave the rest blank (untagged) and finish now.
    await _finish();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.slots[_i];
    final total = widget.slots.length;
    final last = _i == total - 1;
    final dupUps = !s.committed && _dupUpsAt(_i, _ups.text) != null;
    final dupVendor = !s.committed && _dupVendorAt(_i, _vendor.text) != null;
    return Scaffold(
      appBar: HeroAppBar(
        title: Text(widget.title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: (_i + 1) / total, minHeight: 4),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        children: [
          Row(
            children: [
              Text('Unit ${_i + 1} of $total',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const Spacer(),
              if (s.committed) StatusPill(label: 'Tagged', tone: StatusTone.success),
            ],
          ),
          const SizedBox(height: 12),
          _productCard(s),
          const SizedBox(height: 16),
          LabeledField(
            label: widget.requireUps ? 'UPS4ME serial *' : 'UPS4ME serial',
            child: TextField(
              controller: _ups,
              enabled: !s.committed,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                hintText: 'Scan or type the UPS4ME serial',
                errorText: dupUps ? 'Duplicate serial' : null,
              ),
              onChanged: (_) => setState(_stashCurrent),
            ),
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Vendor serial (optional)',
            child: TextField(
              controller: _vendor,
              enabled: !s.committed,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                hintText: "Vendor's own serial, if any",
                errorText: dupVendor ? 'Duplicate vendor serial' : null,
              ),
              onChanged: (_) => setState(_stashCurrent),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (_i > 0)
                  Expanded(
                    child: AppButton.outline(label: 'Back', onPressed: _busy ? null : _back),
                  ),
                if (_i > 0) const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: PrimaryButton(
                    label: last
                        ? (_tagMode ? 'Finish' : 'Done')
                        : (_tagMode ? 'Tag & next' : 'Next'),
                    icon: last ? LucideIcons.check : LucideIcons.arrowRight,
                    loading: _busy,
                    onPressed: _next,
                  ),
                ),
              ],
            ),
            if (widget.draftKey != null && !last) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _skipRemaining,
                child: const Text('Skip the rest — leave untagged'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _productCard(SerialSlot s) {
    final rows = <(String, String)>[
      if ((s.code ?? '').isNotEmpty) ('Code', s.code!),
      if ((s.model ?? '').isNotEmpty) ('Model', s.model!),
      if ((s.typeName ?? '').isNotEmpty) ('Type', s.typeName!),
      for (final e in s.specs.entries)
        if ('${e.value}'.trim().isNotEmpty) (e.key, '${e.value}'),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.productName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if ((s.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(s.description!, style: AppText.small(context)),
          ],
          if (rows.isNotEmpty) ...[
            const Divider(height: 20),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(r.$1, style: TextStyle(fontSize: 12.5, color: mutedColor(context))),
                    ),
                    Expanded(
                      child: Text(r.$2,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
