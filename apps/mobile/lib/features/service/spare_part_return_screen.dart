import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';

const int _minReturnPhotos = 2;

/// Technician returns a faulty spare part (SOW §22): describe the part + fault,
/// then attach ≥2 photos. The service manager reviews and tags it into the
/// franchise's "Faulty" inventory bucket.
class SparePartReturnScreen extends ConsumerStatefulWidget {
  const SparePartReturnScreen({super.key, this.serviceId});

  final String? serviceId;

  @override
  ConsumerState<SparePartReturnScreen> createState() => _SparePartReturnScreenState();
}

class _SparePartReturnScreenState extends ConsumerState<SparePartReturnScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _serial = TextEditingController();
  final _fault = TextEditingController();

  String? _returnId;
  final List<Uint8List> _photos = [];
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _description, _serial, _fault]) {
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

  Future<void> _createReturn() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final ret = await ref.read(sparePartsRepositoryProvider).createReturn(
            serviceRequestId: widget.serviceId,
            name: _name.text.trim(),
            description: _description.text.trim(),
            serial: _serial.text.trim(),
            fault: _fault.text.trim(),
          );
      if (!mounted) return;
      setState(() => _returnId = ret.id);
      _toast('Return created — attach at least $_minReturnPhotos photos');
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addPhoto() async {
    final id = _returnId;
    if (id == null) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final ct = file.mimeType ?? (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
    setState(() => _busy = true);
    try {
      await ref.read(sparePartsRepositoryProvider).addReturnMedia(
            id,
            base64Encode(bytes),
            contentType: ct,
          );
      if (!mounted) return;
      setState(() => _photos.add(bytes));
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _finish() {
    if (_photos.length < _minReturnPhotos) {
      _toast('Attach at least $_minReturnPhotos photos');
      return;
    }
    ref.invalidate(sparePartReturnInboxProvider);
    _toast('Return submitted for review');
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final created = _returnId != null;
    return Scaffold(
      appBar: HeroAppBar(title: const Text('Return faulty part')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            LabeledField(
              label: 'Part name *',
              child: TextFormField(
                controller: _name,
                enabled: !created,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'e.g. 12V 7Ah battery'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Description (optional)',
              child: TextFormField(
                controller: _description,
                enabled: !created,
                maxLines: 2,
                decoration: const InputDecoration(hintText: 'Make / model / details'),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Serial (optional)',
              child: TextFormField(
                controller: _serial,
                enabled: !created,
                decoration: const InputDecoration(hintText: 'If serial-tracked'),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Fault *',
              child: TextFormField(
                controller: _fault,
                enabled: !created,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'What is wrong with the part'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            if (created) ...[
              const SizedBox(height: 22),
              Row(
                children: [
                  SectionLabel('Photos (min $_minReturnPhotos)'),
                  const Spacer(),
                  Text('${_photos.length}/$_minReturnPhotos',
                      style: TextStyle(
                          color: _photos.length >= _minReturnPhotos ? null : mutedColor(context),
                          fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final b in _photos)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.tile),
                      child: Image.memory(b, width: 92, height: 92, fit: BoxFit.cover),
                    ),
                  InkWell(
                    onTap: _busy ? null : _addPhoto,
                    borderRadius: BorderRadius.circular(AppRadii.tile),
                    child: Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.tile),
                        border: Border.all(color: Theme.of(context).dividerColor),
                      ),
                      child: Icon(LucideIcons.plus, color: mutedColor(context)),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: created
            ? PrimaryButton(
                label: 'Submit for review',
                icon: LucideIcons.check,
                loading: _busy,
                onPressed: _finish,
              )
            : PrimaryButton(
                label: 'Create return',
                icon: LucideIcons.packageX,
                loading: _busy,
                onPressed: _createReturn,
              ),
      ),
    );
  }
}
