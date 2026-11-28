import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Builds a [ThemeData] from a token [AppPalette] with `primary` set to the
/// user's resolved [accent]. Custom widgets read tokens directly; this theme
/// covers stock Material widgets (inputs, chips, tabs, dialogs, sheets, FABs).
ThemeData buildAppTheme(AppPalette p, Color accent) {
  final base = ThemeData(brightness: p.brightness, useMaterial3: true);

  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: accent,
    onPrimary: Colors.white,
    primaryContainer: accent.withValues(alpha: p.isDark ? 0.22 : 0.12),
    onPrimaryContainer: p.isDark ? p.accentForeground : accent,
    secondary: p.secondary,
    onSecondary: p.secondaryForeground,
    secondaryContainer: p.secondary,
    onSecondaryContainer: p.secondaryForeground,
    tertiary: accent,
    tertiaryContainer: p.accent,
    onTertiaryContainer: p.accentForeground,
    surface: p.card,
    onSurface: p.cardForeground,
    surfaceContainerLowest: p.card,
    surfaceContainerLow: p.background,
    surfaceContainer: p.card,
    surfaceContainerHigh: p.muted,
    surfaceContainerHighest: p.muted,
    onSurfaceVariant: p.mutedForeground,
    outline: p.border,
    outlineVariant: p.border,
    error: p.destructive,
    onError: Colors.white,
    shadow: Colors.transparent,
  );

  final jakarta = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
    bodyColor: p.foreground,
    displayColor: p.foreground,
  );
  final textTheme = jakarta.copyWith(
    headlineSmall: jakarta.headlineSmall
        ?.copyWith(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.7),
    titleLarge: jakarta.titleLarge
        ?.copyWith(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
    // Dropdown fields render their value/hint in titleMedium, so keep it at the
    // text-field weight; the section titles that use it bump to w800 themselves.
    titleMedium: jakarta.titleMedium
        ?.copyWith(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: 0),
    titleSmall: jakarta.titleSmall
        ?.copyWith(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.1),
    bodyLarge: jakarta.bodyLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
    bodyMedium: jakarta.bodyMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
    bodySmall: jakarta.bodySmall
        ?.copyWith(fontSize: 13, fontWeight: FontWeight.w500, color: p.mutedForeground),
    labelLarge: jakarta.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
    labelSmall: jakarta.labelSmall
        ?.copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5),
  );

  final ff = GoogleFonts.plusJakartaSans().fontFamily;

  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadii.control),
  );
  final buttonText = TextStyle(fontFamily: ff, fontSize: 15, fontWeight: FontWeight.w800);

  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    canvasColor: p.background,
    textTheme: textTheme,
    primaryColor: accent,
    dividerColor: p.border,
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: p.mutedForeground, size: 20),
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    // The charcoal hero band: every app bar is solid charcoal with white text;
    // `HeroAppBar` adds the rounded sheet lip underneath.
    appBarTheme: AppBarTheme(
      backgroundColor: p.hero,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: const IconThemeData(color: Colors.white, size: 22),
      actionsIconTheme: const IconThemeData(color: Colors.white, size: 22),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: p.isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      titleTextStyle: textTheme.titleLarge?.copyWith(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontSize: 19,
      ),
    ),
    cardTheme: CardThemeData(
      color: p.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.mutedForeground,
      titleTextStyle: TextStyle(fontFamily: ff, 
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: p.foreground,
      ),
      subtitleTextStyle: TextStyle(fontFamily: ff, 
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: p.mutedForeground,
      ),
      shape: controlShape,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent,
      linearTrackColor: p.muted,
      circularTrackColor: Colors.transparent,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : null,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accent : p.input,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accent : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accent : p.mutedForeground,
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent,
      selectionColor: accent.withValues(alpha: 0.25),
      selectionHandleColor: accent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      hintStyle: TextStyle(fontFamily: ff, color: p.mutedForeground, fontWeight: FontWeight.w500),
      labelStyle: TextStyle(fontFamily: ff, color: p.mutedForeground, fontWeight: FontWeight.w600),
      floatingLabelStyle: TextStyle(fontFamily: ff, color: accent, fontWeight: FontWeight.w700),
      prefixIconColor: p.mutedForeground,
      suffixIconColor: p.mutedForeground,
      constraints: const BoxConstraints(minHeight: 50),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: _fieldBorder(p.input),
      enabledBorder: _fieldBorder(p.input),
      focusedBorder: _fieldBorder(accent, width: 2),
      errorBorder: _fieldBorder(p.destructive),
      focusedErrorBorder: _fieldBorder(p.destructive, width: 2),
      disabledBorder: _fieldBorder(p.border),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(50),
        textStyle: buttonText,
        shape: controlShape,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size.fromHeight(50),
        textStyle: buttonText,
        shape: controlShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.foreground,
        backgroundColor: p.card,
        side: BorderSide(color: p.input),
        minimumSize: const Size.fromHeight(50),
        textStyle: buttonText,
        shape: controlShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        textStyle: TextStyle(fontFamily: ff, fontSize: 14, fontWeight: FontWeight.w700),
        shape: controlShape,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: Colors.white,
      elevation: 3,
      focusElevation: 3,
      hoverElevation: 4,
      highlightElevation: 4,
      extendedTextStyle: TextStyle(fontFamily: ff, fontSize: 15, fontWeight: FontWeight.w800),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.card,
      // Selection is a state, not an action: ink, not the accent.
      selectedColor: p.foreground,
      disabledColor: p.muted,
      side: WidgetStateBorderSide.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? const BorderSide(color: Colors.transparent)
            : BorderSide(color: p.input),
      ),
      showCheckmark: false,
      labelStyle: TextStyle(fontFamily: ff, 
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: p.foreground,
      ),
      secondaryLabelStyle: TextStyle(fontFamily: ff, 
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: p.card,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      shape: const StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        side: WidgetStatePropertyAll(BorderSide(color: p.input)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.foreground : p.card,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.card : p.foreground,
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(fontFamily: ff, fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: p.foreground, width: 2.5),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
      ),
      indicatorSize: TabBarIndicatorSize.label,
      labelColor: p.foreground,
      unselectedLabelColor: p.mutedForeground,
      labelStyle: TextStyle(fontFamily: ff, fontSize: 14, fontWeight: FontWeight.w800),
      unselectedLabelStyle: TextStyle(fontFamily: ff, fontSize: 14, fontWeight: FontWeight.w600),
      dividerColor: p.border,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: textTheme.titleLarge?.copyWith(color: p.foreground),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.input,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.island,
      contentTextStyle: TextStyle(fontFamily: ff, color: Colors.white, fontWeight: FontWeight.w600),
      actionTextColor: const Color(0xFFFF8A86),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
    ),
    badgeTheme: BadgeThemeData(
      // Unread alerts need attention: the accent red, like every "act now" cue.
      backgroundColor: accent,
      textColor: Colors.white,
      textStyle: TextStyle(fontFamily: ff, fontSize: 10, fontWeight: FontWeight.w800),
    ),
  );
}

OutlineInputBorder _fieldBorder(Color color, {double width = 1}) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: color, width: width),
    );
