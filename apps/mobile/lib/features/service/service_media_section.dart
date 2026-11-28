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

/// Service-visit photos for a commissioning report (mirrors the install
/// MediaSection). Photos evidence the fix; the report needs ≥2 (SOW §22).
class ServiceMediaSection extends ConsumerStatefulWidget {
  const ServiceMediaSection({super.key, required this.serviceId, this.minPhotos = 2});

  final String serviceId;
  final int minPhotos;

  @override
  ConsumerState<ServiceMediaSection> createState() => _ServiceMediaSectionState();
}

class _ServiceMediaSectionState extends ConsumerState<ServiceMediaSection> {
  bool _busy = false;

  Future<void> _addPhoto() async {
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
    final XFile? file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final ct = file.mimeType ?? (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
    setState(() => _busy = true);
    try {
      await ref.read(serviceRepositoryProvider).addMedia(
            widget.serviceId,
            kind: 'photo',
            dataBase64: base64Encode(bytes),
            contentType: ct,
          );
      ref.invalidate(serviceMediaProvider(widget.serviceId));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Photo added')));
    } on ApiError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(serviceMediaProvider(widget.serviceId));
    final media = async.value ?? const <({String id, String kind, String? caption})>[];
    final photos = media.where((m) => m.kind != 'signature').toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('${photos.length}/${widget.minPhotos} photos',
                  style: TextStyle(
                      color: photos.length >= widget.minPhotos ? null : mutedColor(context),
                      fontWeight: FontWeight.w700)),
            ),
            AppButton.ghost(
              label: 'Add',
              icon: LucideIcons.plus,
              size: AppButtonSize.sm,
              onPressed: _busy ? null : _addPhoto,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (photos.isEmpty)
          Text('Capture the serviced unit before and after the fix.', style: AppText.small(context))
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [for (final m in photos) _Thumb(serviceId: widget.serviceId, mediaId: m.id)],
          ),
      ],
    );
  }
}

class _Thumb extends ConsumerWidget {
  const _Thumb({required this.serviceId, required this.mediaId});
  final String serviceId;
  final String mediaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.tile),
      child: Container(
        width: 92,
        height: 92,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: FutureBuilder<List<int>>(
          future: ref.read(serviceRepositoryProvider).mediaBytes(serviceId, mediaId),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(
                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              );
            }
            if (!snap.hasData || snap.data!.isEmpty) {
              return Icon(LucideIcons.imageOff, color: mutedColor(context));
            }
            return Image.memory(Uint8List.fromList(snap.data!), fit: BoxFit.cover);
          },
        ),
      ),
    );
  }
}
