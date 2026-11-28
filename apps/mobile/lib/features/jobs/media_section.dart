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
import '../../data/models/installation_media.dart';
import 'signature_pad.dart';

/// Site photos + customer signature capture for an installation job (SOW §7/§19).
class MediaSection extends ConsumerStatefulWidget {
  const MediaSection({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<MediaSection> createState() => _MediaSectionState();
}

class _MediaSectionState extends ConsumerState<MediaSection> {
  bool _busy = false;

  Future<void> _upload(String kind, String b64, String contentType) async {
    setState(() => _busy = true);
    try {
      await ref.read(installationsRepositoryProvider).addMedia(
            widget.jobId,
            kind: kind,
            dataBase64: b64,
            contentType: contentType,
          );
      ref.invalidate(jobMediaProvider(widget.jobId));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(kind == 'signature' ? 'Signature saved' : 'Photo added')));
    } on ApiError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
    final XFile? file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 70,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final ct = file.mimeType ??
        (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
    await _upload('photo', base64Encode(bytes), ct);
  }

  Future<void> _addSignature() async {
    final b64 = await captureSignature(context);
    if (b64 == null) return;
    await _upload('signature', b64, 'image/png');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(jobMediaProvider(widget.jobId));
    final media = async.value ?? const <InstallationMedia>[];
    final photos = media.where((m) => !m.isSignature).toList();
    final signature = media.where((m) => m.isSignature).isNotEmpty
        ? media.lastWhere((m) => m.isSignature)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Site photos',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: mutedColor(context))),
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
          Text('No photos yet — capture the installed unit and site.',
              style: AppText.small(context))
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final m in photos)
                _Thumb(jobId: widget.jobId, media: m, size: 92),
            ],
          ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text('Customer signature',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: mutedColor(context))),
            ),
            AppButton.ghost(
              label: signature == null ? 'Capture' : 'Redo',
              icon: LucideIcons.penTool,
              size: AppButtonSize.sm,
              onPressed: _busy ? null : _addSignature,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (signature == null)
          Text('Ask the customer to sign off the installation.',
              style: AppText.small(context))
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadii.tile),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            clipBehavior: Clip.antiAlias,
            height: 110,
            width: double.infinity,
            child: _Thumb(jobId: widget.jobId, media: signature, fit: BoxFit.contain),
          ),
      ],
    );
  }
}

/// Fetches a media item's bytes (authenticated) and renders it.
class _Thumb extends ConsumerWidget {
  const _Thumb({required this.jobId, required this.media, this.size, this.fit = BoxFit.cover});

  final String jobId;
  final InstallationMedia media;
  final double? size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final img = FutureBuilder<List<int>>(
      future: ref.read(installationsRepositoryProvider).mediaBytes(jobId, media.id),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (!snap.hasData || snap.data!.isEmpty) {
          return Icon(LucideIcons.imageOff, color: mutedColor(context));
        }
        return Image.memory(Uint8List.fromList(snap.data!), fit: fit);
      },
    );
    if (size == null) return img;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.tile),
      child: Container(
        width: size,
        height: size,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: img,
      ),
    );
  }
}
