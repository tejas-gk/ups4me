import 'package:flutter/material.dart';

/// "Brand Hero" design tokens, charcoal + logo red: a solid charcoal hero band
/// (the logo's black) with a warm content sheet curving up under it, white cards
/// with a hairline edge, and colour used only where it means something: the
/// accent (logo red by default) for actions and "needs attention", green for
/// "done", warm greys for everything structural.
@immutable
class AppPalette {
  const AppPalette({
    required this.brightness,
    required this.background,
    required this.foreground,
    required this.card,
    required this.cardForeground,
    required this.muted,
    required this.mutedForeground,
    required this.border,
    required this.input,
    required this.primary,
    required this.primaryForeground,
    required this.secondary,
    required this.secondaryForeground,
    required this.accent,
    required this.accentForeground,
    required this.ring,
    required this.destructive,
    required this.sidebar,
    required this.sidebarBorder,
    required this.hero,
    required this.island,
    required this.faint,
    required this.track,
    required this.done,
  });

  final Brightness brightness;

  /// The warm content "sheet" colour (scaffold background).
  final Color background;
  final Color foreground;
  final Color card;
  final Color cardForeground;
  final Color muted;
  final Color mutedForeground;
  final Color border;
  final Color input;
  final Color primary;
  final Color primaryForeground;
  final Color secondary;
  final Color secondaryForeground;

  /// Neutral tint behind icon tiles / empty-state marks (no hue on purpose).
  final Color accent;
  final Color accentForeground;
  final Color ring;
  final Color destructive;
  final Color sidebar;
  final Color sidebarBorder;

  /// The charcoal hero band behind app bars, list/dashboard headers and the rail.
  final Color hero;

  /// The floating bottom-nav island.
  final Color island;

  /// Tertiary text: record numbers, micro-labels, quiet counts.
  final Color faint;

  /// Unfilled segments of a stage meter / progress track.
  final Color track;

  /// "Finished" — completed/won/delivered records.
  final Color done;

  bool get isDark => brightness == Brightness.dark;
}

const AppPalette lightPalette = AppPalette(
  brightness: Brightness.light,
  background: Color(0xFFF4F2EF),
  foreground: Color(0xFF1C1A1A),
  card: Color(0xFFFFFFFF),
  cardForeground: Color(0xFF1C1A1A),
  muted: Color(0xFFF1EEEB),
  mutedForeground: Color(0xFF6F6865),
  border: Color(0xFFEAE5E1),
  input: Color(0xFFE2DDD9),
  primary: Color(0xFFD42A2A),
  primaryForeground: Color(0xFFFFFFFF),
  secondary: Color(0xFFEFECE9),
  secondaryForeground: Color(0xFF1C1A1A),
  accent: Color(0xFFF1EEEB),
  accentForeground: Color(0xFF2A2524),
  ring: Color(0xFFD42A2A),
  destructive: Color(0xFFC42222),
  sidebar: Color(0xFF1E1B1B),
  sidebarBorder: Color(0xFFEAE5E1),
  hero: Color(0xFF1E1B1B),
  island: Color(0xFF1E1B1B),
  faint: Color(0xFFA59E9A),
  track: Color(0xFFE2DDD9),
  done: Color(0xFF1F7A45),
);

const AppPalette darkPalette = AppPalette(
  brightness: Brightness.dark,
  background: Color(0xFF121010),
  foreground: Color(0xFFF2EEEC),
  card: Color(0xFF1C1918),
  cardForeground: Color(0xFFF2EEEC),
  muted: Color(0xFF242020),
  mutedForeground: Color(0xFFA29A97),
  border: Color(0x14FFFFFF), // rgba(255,255,255,.08)
  input: Color(0x1FFFFFFF), // rgba(255,255,255,.12)
  primary: Color(0xFFF0514F),
  primaryForeground: Color(0xFFFFFFFF),
  secondary: Color(0xFF282322),
  secondaryForeground: Color(0xFFF2EEEC),
  accent: Color(0xFF2A2524),
  accentForeground: Color(0xFFE9E4E1),
  ring: Color(0xFFF0514F),
  destructive: Color(0xFFFF6B61),
  sidebar: Color(0xFF1A1716),
  sidebarBorder: Color(0x12FFFFFF),
  hero: Color(0xFF1A1716),
  island: Color(0xFF262221),
  faint: Color(0xFF7D7572),
  track: Color(0xFF3A3432),
  done: Color(0xFF4CC38A),
);

/// Corner radii. `tile`/`field` stay as aliases so existing call sites resolve.
class AppRadii {
  const AppRadii._();
  static const double base = 12; // small tiles / progress / misc surfaces
  static const double control = 14; // buttons / inputs / icon tiles
  static const double card = 16; // cards / dialogs
  static const double sheet = 28; // the content sheet under the hero band
  static const double pill = 999; // chips / badges / avatars
  static const double tile = base;
  static const double field = control;
}

/// Height of the rounded "sheet lip" drawn at the bottom of hero app bars.
const double kHeroLip = 20;

/// Logo red — the default accent (user-overridable in Appearance). The bolt in
/// the UPS4ME logo is #EA2E2E; this is the same red a step deeper so white text
/// on filled buttons stays legible (WCAG AA).
const Color kDefaultAccent = Color(0xFFD42A2A);

/// The pre-rebrand violet default. Every existing account has it stored, so it
/// means "never picked an accent" and resolves to the logo red.
const Color kLegacyDefaultAccent = Color(0xFF7A5AF8);

/// The accent actually used: logo red unless the user picked something else.
Color resolveAccent(Color? picked) =>
    (picked == null || picked == kLegacyDefaultAccent) ? kDefaultAccent : picked;

/// Accent presets shown in Appearance (logo red first).
const List<({String name, Color color})> kAccentPresets = [
  (name: 'UPS4ME red', color: Color(0xFFD42A2A)),
  (name: 'Teal', color: Color(0xFF0B7A6F)),
  (name: 'Emerald', color: Color(0xFF10B981)),
  (name: 'Blue', color: Color(0xFF3B82F6)),
  (name: 'Indigo', color: Color(0xFF4F46E5)),
  (name: 'Violet', color: Color(0xFF7A5AF8)),
  (name: 'Amber', color: Color(0xFFF59E0B)),
  (name: 'Slate', color: Color(0xFF475569)),
];

/// Resolve the active palette from context (theme-mode aware).
AppPalette paletteOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? darkPalette : lightPalette;

/// Central text scale (Plus Jakarta Sans; heavy, tight headings) so screens stop
/// hand-rolling `TextStyle`s. Font family comes from the ambient theme.
class AppText {
  const AppText._();

  static TextStyle h2(BuildContext c) => TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.7,
        height: 1.15,
        color: paletteOf(c).foreground,
      );

  static TextStyle heading(BuildContext c) => TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: paletteOf(c).foreground,
      );

  static TextStyle number(BuildContext c) => TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
        height: 1.0,
        color: paletteOf(c).foreground,
      );

  static TextStyle cardTitle(BuildContext c) => TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        color: paletteOf(c).foreground,
      );

  static TextStyle body(BuildContext c) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.4,
        color: paletteOf(c).foreground,
      );

  static TextStyle muted(BuildContext c) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.4,
        color: paletteOf(c).mutedForeground,
      );

  static TextStyle small(BuildContext c) => TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: paletteOf(c).mutedForeground,
      );

  static TextStyle label(BuildContext c) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: paletteOf(c).foreground,
      );

  /// Uppercase micro-label (section captions). Call `.toUpperCase()`.
  static TextStyle micro(BuildContext c) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        color: paletteOf(c).mutedForeground,
      );
}

/// Status colour language. Deliberately narrow: green = done, red = needs
/// attention, amber = waiting on something; "info" and "neutral" stay in the
/// charcoal/grey ink so the lists aren't a patchwork of pastel hues.
enum StatusTone { success, warning, neutral, info, danger }

class AppStatus {
  const AppStatus._();

  static Color foreground(StatusTone tone, bool dark) {
    switch (tone) {
      case StatusTone.success:
        return dark ? const Color(0xFF4CC38A) : const Color(0xFF1F7A45);
      case StatusTone.warning:
        return dark ? const Color(0xFFF2B35A) : const Color(0xFF9A5B00);
      case StatusTone.info:
        return dark ? const Color(0xFFE9E4E1) : const Color(0xFF2A2524);
      case StatusTone.neutral:
        return dark ? const Color(0xFFA29A97) : const Color(0xFF6F6865);
      case StatusTone.danger:
        return dark ? const Color(0xFFFF7A74) : const Color(0xFFC42222);
    }
  }

  /// Quiet surface for banners/callouts that need a tinted box.
  static Color background(StatusTone tone, bool dark) {
    if (dark) return foreground(tone, true).withValues(alpha: 0.12);
    switch (tone) {
      case StatusTone.success:
        return const Color(0xFFE8F3EC);
      case StatusTone.warning:
        return const Color(0xFFF8EFE1);
      case StatusTone.info:
        return const Color(0xFFF1EEEB);
      case StatusTone.neutral:
        return const Color(0xFFF1EEEB);
      case StatusTone.danger:
        return const Color(0xFFFBEAE9);
    }
  }
}

/// Card elevation: barely-there — cards are defined by a hairline border on
/// the warm sheet, with only a 1px contact shadow for depth.
List<BoxShadow> cardShadow(bool dark) => dark
    ? const []
    : const [
        BoxShadow(
          color: Color.fromRGBO(40, 25, 20, 0.04),
          blurRadius: 2,
          offset: Offset(0, 1),
        ),
      ];
