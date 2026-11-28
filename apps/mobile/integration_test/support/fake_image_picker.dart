import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Test-only stand-in for the native camera/gallery picker: every pick returns
/// a real (small, valid) PNG, so photo uploads still go through the real
/// backend — which sniffs the image bytes — exactly like a user's photo would.
class FakeImagePicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  FakeImagePicker(this._png);

  final Uint8List _png;
  int picks = 0;

  static Future<FakeImagePicker> install() async {
    final fake = FakeImagePicker(await _renderPng());
    ImagePickerPlatform.instance = fake;
    return fake;
  }

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    picks++;
    return XFile.fromData(_png, name: 'qa-photo-$picks.png', mimeType: 'image/png');
  }

  static Future<Uint8List> _renderPng() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 64, 48), Paint()..color = const Color(0xFF0B7A6F));
    canvas.drawRect(const Rect.fromLTWH(12, 12, 40, 24), Paint()..color = const Color(0xFFF5F4F0));
    final image = await recorder.endRecording().toImage(64, 48);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }
}
