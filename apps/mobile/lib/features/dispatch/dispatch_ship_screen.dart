import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/dispatch_order.dart';
import '../jobs/signature_pad.dart';

/// Mark a dispatch shipped (courier + ≥2 shipment photos) or, with [receive], the
/// franchisee confirms receipt (ack + ≥2 POD photos + signature).
class DispatchShipScreen extends ConsumerStatefulWidget {
  const DispatchShipScreen({super.key, required this.order, this.receive = false});
  final DispatchOrder order;
  final bool receive;

  @override
  ConsumerState<DispatchShipScreen> createState() => _DispatchShipScreenState();
}

class _DispatchShipScreenState extends ConsumerState<DispatchShipScreen> {
  final _courier = TextEditingController();
  final _transporter = TextEditingController();
  final _transportNo = TextEditingController();
  final _receivedBy = TextEditingController();
  final _damage = TextEditingController();
  final _notes = TextEditingController();
  int _photos = 0;
  bool _hasSignature = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_courier, _transporter, _transportNo, _receivedBy, _damage, _notes]) {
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

  Future<void> _addPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(LucideIcons.camera), title: const Text('Take a photo'), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(leading: const Icon(LucideIcons.image), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    try {
      await ref.read(dispatchRepositoryProvider).addMedia(widget.order.id,
          kind: widget.receive ? 'pod_photo' : 'shipment_photo', dataBase64: base64Encode(bytes));
      setState(() => _photos++);
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _addSignature() async {
    final b64 = await captureSignature(context);
    if (b64 == null) return;
    try {
      await ref.read(dispatchRepositoryProvider)
          .addMedia(widget.order.id, kind: 'receiver_signature', dataBase64: b64);
      setState(() => _hasSignature = true);
    } on ApiError catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      if (widget.receive) {
        if (_receivedBy.text.trim().isEmpty) {
          _toast('Record who received the shipment');
          setState(() => _busy = false);
          return;
        }
        await ref.read(dispatchRepositoryProvider).markReceived(widget.order.id, {
          'received_by': _receivedBy.text.trim(),
          'damage_report': _damage.text.trim(),
          'receipt_notes': _notes.text.trim(),
        });
      } else {
        await ref.read(dispatchRepositoryProvider).markDispatched(widget.order.id, {
          'courier_name': _courier.text.trim(),
          'transporter_name': _transporter.text.trim(),
          'transport_number': _transportNo.text.trim(),
        });
      }
      if (!mounted) return;
      _toast(widget.receive ? 'Received — stock added to your inventory' : 'Marked dispatched');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rec = widget.receive;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: HeroAppBar(title: Text(rec ? 'Receive shipment' : 'Dispatch shipment')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (!rec) ...[
            LabeledField(label: 'Courier', child: TextField(controller: _courier)),
            const SizedBox(height: 12),
            LabeledField(label: 'Transporter (optional)', child: TextField(controller: _transporter)),
            const SizedBox(height: 12),
            LabeledField(label: 'Transport number', child: TextField(controller: _transportNo)),
          ] else ...[
            LabeledField(label: 'Received by', child: TextField(controller: _receivedBy)),
            const SizedBox(height: 12),
            LabeledField(label: 'Damage / shortage (optional)', child: TextField(controller: _damage, maxLines: 2)),
            const SizedBox(height: 12),
            LabeledField(label: 'Notes (optional)', child: TextField(controller: _notes, maxLines: 2)),
          ],
          const SizedBox(height: 16),
          AppCard(
            child: Column(children: [
              Row(children: [
                Icon(_photos > 0 ? LucideIcons.circleCheck : LucideIcons.camera,
                    size: 18,
                    color: _photos >= 2 ? AppStatus.foreground(StatusTone.success, dark) : mutedColor(context)),
                const SizedBox(width: 10),
                Expanded(child: Text(rec ? 'Proof-of-delivery photos (min 2)' : 'Shipment photos (min 2)')),
                Text('$_photos', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                AppButton.ghost(label: 'Add', icon: LucideIcons.plus, size: AppButtonSize.sm, onPressed: _addPhoto),
              ]),
              if (rec) ...[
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
                      onPressed: _addSignature),
                ]),
              ],
            ]),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: rec ? 'Confirm received' : 'Confirm dispatched',
            icon: LucideIcons.check,
            loading: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
