import 'package:flutter/material.dart';

/// The official UPS4ME wordmark (assets/ups4me-logo.png, 242×100 ≈ 2.42:1).
/// Rendered at a fixed height with the image's own aspect ratio preserved, so
/// it never looks stretched. `showText` is kept for API compatibility (the
/// wordmark already includes the name).
class UpsLogo extends StatelessWidget {
  const UpsLogo({super.key, this.showText = true, this.size = 32});

  final bool showText;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/ups4me-logo.png',
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}
