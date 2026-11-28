import 'package:flutter/material.dart';

/// Parses `#RRGGBB` / `RRGGBB` / `#AARRGGBB` into a [Color]. Returns null on
/// malformed input so callers can fall back to a default.
Color? hexToColor(String? hex) {
  if (hex == null) return null;
  var h = hex.trim().replaceFirst('#', '');
  if (h.length == 6) h = 'FF$h';
  if (h.length != 8) return null;
  final value = int.tryParse(h, radix: 16);
  return value == null ? null : Color(value);
}

/// Serializes a [Color] to `#RRGGBB` (what the backend stores in accent_color).
String colorToHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
