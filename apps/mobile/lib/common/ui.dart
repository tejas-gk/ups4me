import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/tokens.dart';

/// Status/category values sometimes arrive raw from the API ("active",
/// "on_hold"); show them in sentence case. Already-cased labels are unchanged.
String displayLabel(String s) {
  final t = s.replaceAll('_', ' ');
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

/// Muted secondary text color for the current theme.
Color mutedColor(BuildContext c) => paletteOf(c).mutedForeground;

/// AppBar `leading` for full-screen detail pages: the normal back button when
/// there's something to pop, otherwise a button that returns to the dashboard —
/// so a detail page reached via a deep-link/restore can never trap the user with
/// no way back. Use as `HeroAppBar(leading: detailBackLeading(context), ...)`.
Widget? detailBackLeading(BuildContext context) {
  if (context.canPop()) return null; // AppBar shows its default back button
  return IconButton(
    icon: const Icon(LucideIcons.arrowLeft),
    tooltip: 'Home',
    onPressed: () => context.go('/'),
  );
}

// --- Hero chrome -------------------------------------------------------------

/// The rounded top edge of the warm content sheet, drawn on the teal hero so
/// the page reads as a sheet sliding up under the header.
class HeroLip extends StatelessWidget {
  const HeroLip({super.key});

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return ColoredBox(
      color: p.hero,
      child: Container(
        height: kHeroLip,
        decoration: BoxDecoration(
          color: p.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
    );
  }
}

/// The app's standard app bar: solid teal hero with white text and a rounded
/// sheet lip underneath. Drop-in for `AppBar` (title/leading/actions/bottom).
/// Pass `lip: false` when the body continues the hero itself (see [HeroBand]).
class HeroAppBar extends StatelessWidget implements PreferredSizeWidget {
  const HeroAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions,
    this.bottom,
    this.automaticallyImplyLeading = true,
    this.centerTitle,
    this.titleSpacing,
    this.lip = true,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final bool automaticallyImplyLeading;
  final bool? centerTitle;
  final double? titleSpacing;
  final bool lip;

  double get _bottomHeight =>
      (bottom?.preferredSize.height ?? 0) + (lip ? kHeroLip : 0);

  @override
  Size get preferredSize => Size.fromHeight(kToolbarHeight + _bottomHeight);

  @override
  Widget build(BuildContext context) {
    PreferredSizeWidget? chromeBottom;
    if (bottom != null || lip) {
      chromeBottom = PreferredSize(
        preferredSize: Size.fromHeight(_bottomHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (bottom != null)
              // Tabs sitting on the teal band read white.
              Theme(
                data: Theme.of(context).copyWith(
                  tabBarTheme: Theme.of(context).tabBarTheme.copyWith(
                        labelColor: Colors.white,
                        unselectedLabelColor: Colors.white.withValues(alpha: 0.7),
                        dividerColor: Colors.transparent,
                        indicator: const UnderlineTabIndicator(
                          borderSide: BorderSide(color: Colors.white, width: 3),
                          borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
                        ),
                      ),
                ),
                child: bottom!,
              ),
            if (lip) const HeroLip(),
          ],
        ),
      );
    }
    return AppBar(
      title: title,
      leading: leading,
      actions: actions,
      automaticallyImplyLeading: automaticallyImplyLeading,
      centerTitle: centerTitle,
      titleSpacing: titleSpacing,
      bottom: chromeBottom,
    );
  }
}

/// Lets a child paint [inset] px wider on both sides than its parent — used to
/// run the hero band edge-to-edge from inside a padded ListView.
class FullBleed extends SingleChildRenderObjectWidget {
  const FullBleed({super.key, required Widget super.child, this.inset = 16});

  final double inset;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderFullBleed(inset);

  @override
  void updateRenderObject(BuildContext context, RenderFullBleed renderObject) {
    renderObject.inset = inset;
  }
}

class RenderFullBleed extends RenderShiftedBox {
  RenderFullBleed(this._inset) : super(null);

  double _inset;
  set inset(double v) {
    if (v == _inset) return;
    _inset = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = constraints;
    final kid = child;
    if (kid == null) {
      size = c.smallest;
      return;
    }
    final w = c.maxWidth + _inset * 2;
    kid.layout(
      BoxConstraints(minWidth: w, maxWidth: w, minHeight: c.minHeight, maxHeight: c.maxHeight),
      parentUsesSize: true,
    );
    (kid.parentData! as BoxParentData).offset = Offset(-_inset, 0);
    size = c.constrain(Size(c.maxWidth, kid.size.height));
  }
}

/// In-body continuation of the teal hero (dashboards, detail headers): white
/// text/icons on brand teal, ending in the rounded sheet lip. Pair it with a
/// `HeroAppBar(lip: false)` so the band and the app bar read as one surface.
class HeroBand extends StatelessWidget {
  const HeroBand({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 6, 20, 22),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          color: p.hero,
          padding: padding,
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: IconTheme.merge(
              data: const IconThemeData(color: Colors.white),
              child: child,
            ),
          ),
        ),
        const HeroLip(),
      ],
    );
  }
}

/// Standard detail-page header: status pill, big title and reference line on
/// the teal hero, running edge-to-edge from inside the page's padded ListView.
/// Use with `HeroAppBar(lip: false)` once the record has loaded.
class DetailHero extends StatelessWidget {
  const DetailHero({
    super.key,
    required this.title,
    this.subtitle,
    this.status,
    this.tone = StatusTone.neutral,
    this.extra,
    this.inset = 16,
  });

  final String title;
  final String? subtitle;
  final String? status;
  final StatusTone tone;

  /// Optional hero content under the title (e.g. a [ProgressLine]).
  final Widget? extra;

  /// Horizontal padding of the surrounding ListView (the band bleeds past it).
  final double inset;

  @override
  Widget build(BuildContext context) {
    return FullBleed(
      inset: inset,
      child: HeroBand(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (status != null) ...[
              HeroPill(label: status!, dot: heroDotFor(tone)),
              const SizedBox(height: 12),
            ],
            Text(
              title,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
                height: 1.12,
                color: Colors.white,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
            ],
            if (extra != null) ...[const SizedBox(height: 18), extra!],
          ],
        ),
      ),
    );
  }
}

/// A translucent stat tile for use inside a [HeroBand].
class HeroStat extends StatelessWidget {
  const HeroStat({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// A rounded pill for status text sitting on the teal hero.
class HeroPill extends StatelessWidget {
  const HeroPill({super.key, required this.label, this.dot});

  final String label;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot != null) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            displayLabel(label),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Hero-side dot for a status tone, readable on charcoal. Only done/attention/
/// waiting get a hue; everything else is a white or grey dot.
Color heroDotFor(StatusTone tone) => switch (tone) {
      StatusTone.success => const Color(0xFF5FD39A),
      StatusTone.warning => const Color(0xFFF2B35A),
      StatusTone.info => const Color(0xFFF2EEEC),
      StatusTone.neutral => const Color(0xFF9D9592),
      StatusTone.danger => const Color(0xFFFF7A74),
    };

/// Labelled progress bar (`Step 2 of 4 · Install & commission`). [onHero]
/// renders it for the teal band.
class ProgressLine extends StatelessWidget {
  const ProgressLine({
    super.key,
    required this.value,
    required this.label,
    this.trailing,
    this.onHero = false,
  });

  final double value;
  final String label;
  final String? trailing;
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final fg = onHero ? Colors.white : p.foreground;
    final sub = onHero ? Colors.white.withValues(alpha: 0.78) : p.mutedForeground;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: fg),
              ),
            ),
            if (trailing != null)
              Flexible(
                child: Text(
                  trailing!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sub),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0, 1)),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 8,
              backgroundColor:
                  onHero ? Colors.white.withValues(alpha: 0.18) : p.muted,
              // Progress is "current state", so it reads in the ink colour —
              // red stays reserved for things that need action.
              color: onHero ? Colors.white : p.foreground,
            ),
          ),
        ),
      ],
    );
  }
}

/// Square time tile for schedule cards: "10:30 / AM", tinted by status tone.
class TimeTile extends StatelessWidget {
  const TimeTile({super.key, required this.time, this.tone = StatusTone.info});

  final DateTime? time;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = paletteOf(context);
    final isWarn = tone == StatusTone.warning;
    final bg = isWarn ? AppStatus.background(tone, dark) : p.accent;
    final fg = isWarn ? AppStatus.foreground(tone, dark) : p.accentForeground;
    final t = time?.toLocal();
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      alignment: Alignment.center,
      child: t == null
          ? Icon(LucideIcons.calendarClock, size: 22, color: fg)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: fg,
                  ),
                ),
                Text(
                  t.hour < 12 ? 'AM' : 'PM',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: fg),
                ),
              ],
            ),
    );
  }
}

// --- Surfaces ----------------------------------------------------------------

/// Rounded white card with a hairline edge on the warm sheet. Optionally renders
/// a title/description/trailing header.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.title,
    this.description,
    this.trailing,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? title;
  final String? description;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final dark = p.isDark;
    final hasHeader = title != null || description != null || trailing != null;

    final content = hasHeader
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null) Text(title!, style: AppText.cardTitle(context)),
                        if (description != null) ...[
                          const SizedBox(height: 4),
                          Text(description!, style: AppText.small(context)),
                        ],
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 14),
              child,
            ],
          )
        : child;

    final decoration = BoxDecoration(
      color: p.card,
      borderRadius: BorderRadius.circular(AppRadii.card),
      border: Border.all(color: p.border),
      boxShadow: cardShadow(dark),
    );

    if (onTap == null) {
      // Transparent Material so ListTiles/InkWells inside paint their ripples
      // above the card fill instead of beneath it.
      return Container(
        decoration: decoration,
        padding: padding,
        child: Material(type: MaterialType.transparency, child: content),
      );
    }
    return Container(
      decoration: decoration,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: content),
        ),
      ),
    );
  }
}

// --- Buttons -----------------------------------------------------------------

enum AppButtonVariant { primary, secondary, outline, ghost, destructive, link }

enum AppButtonSize { sm, md, lg, icon }

/// The single button primitive (variants + sizes). Renders the matching
/// Material button with per-variant color overrides and an inline loading state.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.md,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.expand = false,
  });

  const AppButton.primary({
    Key? key,
    required String label,
    VoidCallback? onPressed,
    AppButtonSize size = AppButtonSize.md,
    IconData? icon,
    IconData? trailingIcon,
    bool loading = false,
    bool expand = false,
  }) : this(
          key: key,
          label: label,
          onPressed: onPressed,
          variant: AppButtonVariant.primary,
          size: size,
          icon: icon,
          trailingIcon: trailingIcon,
          loading: loading,
          expand: expand,
        );

  const AppButton.secondary({
    Key? key,
    required String label,
    VoidCallback? onPressed,
    AppButtonSize size = AppButtonSize.md,
    IconData? icon,
    bool loading = false,
    bool expand = false,
  }) : this(
          key: key,
          label: label,
          onPressed: onPressed,
          variant: AppButtonVariant.secondary,
          size: size,
          icon: icon,
          loading: loading,
          expand: expand,
        );

  const AppButton.outline({
    Key? key,
    required String label,
    VoidCallback? onPressed,
    AppButtonSize size = AppButtonSize.md,
    IconData? icon,
    bool loading = false,
    bool expand = false,
  }) : this(
          key: key,
          label: label,
          onPressed: onPressed,
          variant: AppButtonVariant.outline,
          size: size,
          icon: icon,
          loading: loading,
          expand: expand,
        );

  const AppButton.ghost({
    Key? key,
    required String label,
    VoidCallback? onPressed,
    AppButtonSize size = AppButtonSize.md,
    IconData? icon,
    bool expand = false,
  }) : this(
          key: key,
          label: label,
          onPressed: onPressed,
          variant: AppButtonVariant.ghost,
          size: size,
          icon: icon,
          expand: expand,
        );

  const AppButton.destructive({
    Key? key,
    required String label,
    VoidCallback? onPressed,
    AppButtonSize size = AppButtonSize.md,
    IconData? icon,
    bool loading = false,
    bool expand = false,
  }) : this(
          key: key,
          label: label,
          onPressed: onPressed,
          variant: AppButtonVariant.destructive,
          size: size,
          icon: icon,
          loading: loading,
          expand: expand,
        );

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool loading;
  final bool expand;

  double get _height => switch (size) {
        AppButtonSize.sm => 38,
        AppButtonSize.md => 46,
        AppButtonSize.lg => 52,
        AppButtonSize.icon => 44,
      };

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final accent = Theme.of(context).colorScheme.primary;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
    );
    final textStyle = TextStyle(
      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
      fontSize: size == AppButtonSize.sm ? 13 : 15,
      fontWeight: FontWeight.w800,
    );
    final minSize = expand ? Size.fromHeight(_height) : Size(0, _height);
    final padding = EdgeInsets.symmetric(
      horizontal: size == AppButtonSize.sm ? 14 : 20,
    );
    final effOnPressed = loading ? null : onPressed;

    Color spinnerColor;
    switch (variant) {
      case AppButtonVariant.primary:
      case AppButtonVariant.destructive:
        spinnerColor = Colors.white;
      case AppButtonVariant.secondary:
        spinnerColor = p.secondaryForeground;
      case AppButtonVariant.link:
        spinnerColor = accent;
      case AppButtonVariant.outline:
      case AppButtonVariant.ghost:
        spinnerColor = p.foreground;
    }

    final child = loading
        ? SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: spinnerColor),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              if (trailingIcon != null) ...[
                const SizedBox(width: 8),
                Icon(trailingIcon, size: 18),
              ],
            ],
          );

    switch (variant) {
      case AppButtonVariant.primary:
        return FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: Colors.white,
            minimumSize: minSize,
            padding: padding,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: effOnPressed,
          child: child,
        );
      case AppButtonVariant.secondary:
        return FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: p.secondary,
            foregroundColor: p.secondaryForeground,
            elevation: 0,
            minimumSize: minSize,
            padding: padding,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: effOnPressed,
          child: child,
        );
      case AppButtonVariant.destructive:
        return FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: p.destructive,
            foregroundColor: Colors.white,
            minimumSize: minSize,
            padding: padding,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: effOnPressed,
          child: child,
        );
      case AppButtonVariant.outline:
        return OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: p.foreground,
            backgroundColor: p.card,
            side: BorderSide(color: p.input),
            minimumSize: minSize,
            padding: padding,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: effOnPressed,
          child: child,
        );
      case AppButtonVariant.ghost:
        return TextButton(
          style: TextButton.styleFrom(
            foregroundColor: p.foreground,
            minimumSize: minSize,
            padding: padding,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: effOnPressed,
          child: child,
        );
      case AppButtonVariant.link:
        return TextButton(
          style: TextButton.styleFrom(
            foregroundColor: accent,
            minimumSize: minSize,
            padding: padding,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: effOnPressed,
          child: child,
        );
    }
  }
}

/// Primary filled button (full-width, large) — the app's main CTA. Thin alias
/// over [AppButton] so existing call sites are unchanged.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => AppButton.primary(
        label: label,
        onPressed: onPressed,
        loading: loading,
        icon: icon,
        size: AppButtonSize.lg,
        expand: true,
      );
}

/// A label above its input.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.label(context).copyWith(fontSize: 13)),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

/// Small uppercase section label (nav headers, group captions).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.padding});

  final String text;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding ?? EdgeInsets.zero,
        child: Text(text.toUpperCase(), style: AppText.micro(context)),
      );
}

/// Status as a dot and a word (Active / Pending / …). No filled pastel tag:
/// the text stays in the ink colour and only done (green), needs-attention
/// (red) and waiting (amber) carry a hue.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final hue = AppStatus.foreground(tone, p.isDark);
    final text = switch (tone) {
      StatusTone.success || StatusTone.danger || StatusTone.warning => hue,
      StatusTone.neutral => p.mutedForeground,
      StatusTone.info => p.foreground,
    };
    final dot = tone == StatusTone.neutral ? p.track : hue;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          displayLabel(label),
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: text),
        ),
      ],
    );
  }
}

/// Non-status badge (accent / secondary / outline / destructive).
enum BadgeVariant { accent, secondary, outline, destructive }

class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.variant = BadgeVariant.secondary,
    this.icon,
  });

  final String label;
  final BadgeVariant variant;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final accent = Theme.of(context).colorScheme.primary;
    late final Color bg;
    late final Color fg;
    Color? border;
    switch (variant) {
      case BadgeVariant.accent:
        bg = accent;
        fg = Colors.white;
      case BadgeVariant.secondary:
        bg = p.accent;
        fg = p.accentForeground;
      case BadgeVariant.outline:
        bg = Colors.transparent;
        fg = p.foreground;
        border = p.input;
      case BadgeVariant.destructive:
        bg = p.destructive;
        fg = Colors.white;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: border != null ? Border.all(color: border) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 4)],
          Text(
            displayLabel(label),
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}

/// A stat card: tinted icon tile + big number + muted label.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(height: 14),
          Text(value, style: AppText.number(context)),
          const SizedBox(height: 4),
          Text(label, style: AppText.small(context)),
        ],
      ),
    );
  }
}

/// A labelled icon + value row for detail screens (teal icon tile).
class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: p.accent,
              borderRadius: BorderRadius.circular(AppRadii.base),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: p.accentForeground),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.small(context).copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(value, style: AppText.body(context).copyWith(fontWeight: FontWeight.w700, fontSize: 15)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Centered error state with an optional retry.
class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  /// Scrollable wrapper so the error stays pull-to-refreshable inside a
  /// RefreshIndicator.
  static Widget list({required String message, VoidCallback? onRetry}) => ListView(
        children: [
          const SizedBox(height: 80),
          ErrorRetry(message: message, onRetry: onRetry),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppStatus.background(StatusTone.danger, dark),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(LucideIcons.circleAlert,
                  color: AppStatus.foreground(StatusTone.danger, dark), size: 28),
            ),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center, style: AppText.muted(context)),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              AppButton.outline(
                label: 'Retry',
                onPressed: onRetry,
                icon: LucideIcons.rotateCcw,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Circle avatar showing initials, or an image when [imageUrl] is set.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.initials,
    this.imageUrl,
    this.size = 40,
    this.onHero = false,
  });

  final String initials;
  final String? imageUrl;
  final double size;

  /// Translucent white variant for use on the teal hero.
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    final bg = onHero ? Colors.white.withValues(alpha: 0.14) : p.accent;
    final fg = onHero ? Colors.white : p.accentForeground;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        image: hasImage
            ? DecorationImage(image: NetworkImage(imageUrl!), fit: BoxFit.cover)
            : null,
      ),
      child: hasImage
          ? null
          : Text(
              initials,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w800,
                fontSize: size * 0.36,
              ),
            ),
    );
  }
}

/// Standard ListView padding for a screen — non-FAB and FAB-clearance variants.
const EdgeInsets kListPadding = EdgeInsets.fromLTRB(16, 4, 16, 24);
const EdgeInsets kListPaddingFab = EdgeInsets.fromLTRB(16, 4, 16, 96);

/// Full-screen / list loading state: shimmering card skeletons when there's
/// room, a compact spinner when it's embedded in unbounded (scrolling) content.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight || constraints.maxHeight < 240) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          );
        }
        return const _SkeletonList();
      },
    );
  }
}

class _SkeletonList extends StatefulWidget {
  const _SkeletonList();

  @override
  State<_SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<_SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: p.muted,
            borderRadius: BorderRadius.circular(6),
          ),
        );
    Widget card() => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(AppRadii.card),
            boxShadow: cardShadow(p.isDark),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: p.muted,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(140, 14),
                    const SizedBox(height: 10),
                    bar(200, 11),
                    const SizedBox(height: 8),
                    bar(80, 11),
                  ],
                ),
              ),
            ],
          ),
        );
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(
        CurvedAnimation(parent: _c, curve: Curves.easeInOut),
      ),
      child: ClipRect(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(children: [for (var i = 0; i < 6; i++) card()]),
        ),
      ),
    );
  }
}

/// Canonical empty state: tinted icon badge + title + optional subtitle. Use
/// [EmptyState.list] when it must sit inside a RefreshIndicator (scrollable).
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  /// Scrollable variant so the empty state stays pull-to-refreshable.
  static Widget list({required IconData icon, required String title, String? subtitle}) =>
      ListView(children: [
        const SizedBox(height: 90),
        EmptyState(icon: icon, title: title, subtitle: subtitle),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Icon(icon, size: 32, color: p.accentForeground),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppText.heading(context).copyWith(fontSize: 17),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Center(
              child: Text(subtitle!, textAlign: TextAlign.center, style: AppText.muted(context)),
            ),
          ],
        ],
      ),
    );
  }
}

/// The tinted square icon badge used at the head of cards and list rows.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.color, this.size = 44});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final tint = color;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint != null ? tint.withValues(alpha: 0.12) : p.accent,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.45, color: tint ?? p.accentForeground),
    );
  }
}

/// A dashboard / quick-link navigation card: tinted icon tile, title, optional
/// subtitle, optional trailing (badge/pill) and a chevron.
class NavCard extends StatelessWidget {
  const NavCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Color? iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final tint = iconColor;
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tint != null ? tint.withValues(alpha: 0.12) : p.accent,
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 20, color: tint ?? p.accentForeground),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 15, color: p.foreground)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: AppText.small(context)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          const SizedBox(width: 4),
          Icon(LucideIcons.chevronRight, size: 20, color: mutedColor(context)),
        ],
      ),
    );
  }
}

/// The muted icon + ellipsized label sub-line used on list cards.
class MetaRow extends StatelessWidget {
  const MetaRow({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Icon(icon, size: 15, color: mutedColor(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w500, color: mutedColor(context))),
          ),
        ]),
      );
}

/// An in-content section heading with an optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Text(text, style: AppText.heading(context).copyWith(fontSize: 17)),
        ),
        ?trailing,
      ]);
}

/// A horizontal row of text filter tabs: the selected one is ink with an
/// underline, the others muted, each with a quiet count. Scrolls sideways when
/// the labels don't fit.
class FilterChipBar<T> extends StatelessWidget {
  const FilterChipBar({
    super.key,
    required this.values,
    required this.selected,
    required this.labelFor,
    required this.onSelected,
    this.countFor,
  });

  final List<T> values;
  final T selected;
  final String Function(T) labelFor;
  final int Function(T)? countFor;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    // A handful of tabs at most, so build them all (no lazy list): keeps the
    // row's scroll position and every tab stable while scrolling.
    return Container(
      height: 42,
      // Full width + left-aligned, so a short row of tabs doesn't shrink and
      // centre itself (and the hairline runs edge to edge).
      width: double.infinity,
      alignment: Alignment.centerLeft,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final v in values)
              FilterTab(
                label: labelFor(v),
                count: countFor?.call(v),
                selected: v == selected,
                onTap: () => onSelected(v),
              ),
          ],
        ),
      ),
    );
  }
}

/// One tab of a [FilterChipBar].
class FilterTab extends StatelessWidget {
  const FilterTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          margin: const EdgeInsets.only(right: 18),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? p.foreground : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                text: label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? p.foreground : p.mutedForeground,
                ),
              ),
              if (count != null)
                TextSpan(
                  text: '  $count',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? p.mutedForeground : p.faint,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

// --- List records ------------------------------------------------------------

/// Where a record sits in its own process: the stage name over a row of short
/// bars (e.g. a lead's 6 funnel stages). Charcoal while in flight, green when
/// finished, grey when dropped (lost / cancelled), red label when it needs
/// attention (on hold, rejected).
class StageMeter extends StatelessWidget {
  const StageMeter({
    super.key,
    required this.label,
    required this.step,
    required this.total,
    this.done = false,
    this.off = false,
    this.hot = false,
  });

  final String label;

  /// Filled segments (1-based stage reached).
  final int step;
  final int total;
  final bool done;
  final bool off;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final red = Theme.of(context).colorScheme.primary;
    final labelColor = done
        ? p.done
        : off
            ? p.faint
            : hot
                ? red
                : p.foreground;
    final fill = done ? p.done : p.foreground;
    return Semantics(
      label: '$label, stage ${step.clamp(0, total)} of $total',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            displayLabel(label),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: labelColor),
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < total; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Container(
                  width: 10,
                  height: 3,
                  decoration: BoxDecoration(
                    color: !off && (done || i < step) ? fill : p.track,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// One labelled value in a [FactStrip].
class Fact {
  const Fact(this.label, this.value, {this.hot = false, this.strong = false, this.flex = 10});
  final String label;
  final String value;

  /// Needs attention (e.g. "None" for an unassigned technician) -> red.
  final bool hot;

  /// Emphasised value (money totals).
  final bool strong;

  /// Relative column width.
  final int flex;
}

/// A spec-sheet row of up to 3-4 labelled facts separated by hairlines, under a
/// thin rule. Values ellipsize; labels are small caps.
class FactStrip extends StatelessWidget {
  const FactStrip({super.key, required this.facts});
  final List<Fact> facts;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final red = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(top: 11),
      padding: const EdgeInsets.only(top: 9),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < facts.length; i++) ...[
              if (i > 0)
                Container(
                  width: 1,
                  color: p.border,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                ),
              Expanded(
                flex: facts[i].flex,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      facts[i].label.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: p.faint,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      facts[i].value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: facts[i].strong ? FontWeight.w800 : FontWeight.w600,
                        color: facts[i].hot ? red : p.foreground,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The standard list-page record card: title + reference on the left, status
/// (usually a [StageMeter]) on the right, a [FactStrip] of key details, and an
/// optional footer (owner/assignee on the left, a date or amount on the right,
/// red when it needs action).
class RecordCard extends StatelessWidget {
  const RecordCard({
    super.key,
    required this.title,
    this.subtitle,
    this.status,
    this.facts = const [],
    this.footLeft,
    this.footRight,
    this.footHot = false,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? status;
  final List<Fact> facts;
  final String? footLeft;
  final String? footRight;
  final bool footHot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final red = Theme.of(context).colorScheme.primary;
    final hasFoot = (footLeft ?? '').isNotEmpty || (footRight ?? '').isNotEmpty;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: p.foreground,
                      ),
                    ),
                    if ((subtitle ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.faint,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (status != null) ...[const SizedBox(width: 12), status!],
            ],
          ),
          if (facts.isNotEmpty) FactStrip(facts: facts),
          if (hasFoot)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      footLeft ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: p.mutedForeground,
                      ),
                    ),
                  ),
                  if ((footRight ?? '').isNotEmpty) ...[
                    const SizedBox(width: 10),
                    if (footHot) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: red, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      footRight!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: footHot ? FontWeight.w800 : FontWeight.w600,
                        color: footHot ? red : p.mutedForeground,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The header band of a list tab, continuing the charcoal app bar: a count line
/// ("12 leads · 2 due today", the attention part in red) and an optional
/// search field. Ends in the sheet lip, so pair with a lip-less app bar.
class ListHeader extends StatefulWidget {
  const ListHeader({
    super.key,
    required this.count,
    this.attention,
    this.searchHint,
    this.onSearch,
  });

  /// e.g. "12 leads".
  final String count;

  /// e.g. "2 due today", shown in red; omitted when null/empty.
  final String? attention;
  final String? searchHint;
  final ValueChanged<String>? onSearch;

  @override
  State<ListHeader> createState() => _ListHeaderState();
}

class _ListHeaderState extends State<ListHeader> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  OutlineInputBorder _border([Color? c]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.control),
        borderSide: c == null ? BorderSide.none : BorderSide(color: c),
      );

  @override
  Widget build(BuildContext context) {
    final attention = widget.attention ?? '';
    return HeroBand(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(
                text: widget.count,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.72)),
              ),
              if (attention.isNotEmpty) ...[
                TextSpan(
                  text: '  ·  ',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.4)),
                ),
                TextSpan(
                  text: attention,
                  style: const TextStyle(color: Color(0xFFFF8A86), fontWeight: FontWeight.w700),
                ),
              ],
            ]),
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (widget.onSearch != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              onChanged: (v) {
                setState(() {});
                widget.onSearch!(v.trim());
              },
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
              cursorColor: Colors.white,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.09),
                hintText: widget.searchHint ?? 'Search',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
                prefixIcon: Icon(LucideIcons.search, size: 18, color: Colors.white.withValues(alpha: 0.6)),
                suffixIcon: _ctrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: Icon(LucideIcons.x, size: 18, color: Colors.white.withValues(alpha: 0.7)),
                        onPressed: () {
                          _ctrl.clear();
                          setState(() {});
                          widget.onSearch!('');
                        },
                      ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: _border(),
                enabledBorder: _border(),
                focusedBorder: _border(Colors.white.withValues(alpha: 0.35)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "1 lead" / "12 leads".
String countLabel(int n, String singular, [String? plural]) =>
    '$n ${n == 1 ? singular : (plural ?? '${singular}s')}';

/// True when [query] (already trimmed) matches any of [fields], case-insensitive.
bool matchesQuery(String query, Iterable<String?> fields) {
  if (query.isEmpty) return true;
  final q = query.toLowerCase();
  return fields.any((f) => f != null && f.toLowerCase().contains(q));
}

/// A centered "nothing here" note (no matches / empty filter) that stays
/// pull-to-refreshable.
class ListNote extends StatelessWidget {
  const ListNote({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => ListView(
        children: [
          const SizedBox(height: 60),
          Center(child: Text(text, style: TextStyle(color: mutedColor(context)))),
        ],
      );
}

/// A quiet end-of-list line so a short list doesn't look unfinished.
class ListEnd extends StatelessWidget {
  const ListEnd({super.key, this.text = "That's everything"});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Center(
          child: Text(
            text,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: paletteOf(context).faint),
          ),
        ),
      );
}

/// Wraps a bottom-nav *branch* screen (Inventory, AMC, Warranty) with a titled
/// hero app bar when it is reached as a pushed full-screen route rather than
/// inside the shell — so it gains a back button and a title.
class BranchScaffold extends StatelessWidget {
  const BranchScaffold({super.key, required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: HeroAppBar(title: Text(title)), body: child);
}
