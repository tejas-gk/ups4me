import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/nav.dart';
import '../../app/providers.dart';
import '../../common/logo.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/notification.dart';
import '../../data/models/role.dart';
import '../../data/models/user.dart';

/// At/above this width the shell swaps the phone's floating bottom island for a
/// persistent charcoal navigation rail. 720 keeps large phones (incl. landscape) on
/// the island and reserves the rail for genuine tablets/foldables.
const double kTabletBreakpoint = 720;

/// The authenticated frame: a charcoal hero app bar over the warm content sheet,
/// with a floating nav island (phone) or a charcoal rail (tablet). Both drive the
/// SAME role-derived branches (`destinationsFor(role)`) via
/// `navigationShell.goBranch`, so tab selection/scroll persists across the swap.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  /// Tabs whose screen draws its own header band (and sheet lip).
  static const _bandedTabs = {
    '/',
    '/profile',
    '/leads',
    '/customers',
    '/orders',
    '/service',
    '/support-cases',
    '/jobs',
    '/dispatch',
    '/procurement',
    '/technicians',
  };

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  /// Foreground poll cadence for the unread badge + new-notification popups.
  static const _pollEvery = Duration(seconds: 25);

  Timer? _poller;
  bool _polling = false;
  int? _lastCount;

  /// Ids already known to the user; null until seeded by the first load so
  /// pre-existing notifications never pop.
  Set<String>? _seen;

  StatefulNavigationShell get navigationShell => widget.navigationShell;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poller?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
    } else {
      _poller?.cancel();
      _poller = null;
    }
  }

  void _startPolling() {
    _poller?.cancel();
    _poller = Timer.periodic(_pollEvery, (_) => _poll());
    // Check right away (first frame / coming back to the foreground).
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
  }

  Future<void> _poll() async {
    if (!mounted || _polling) return;
    if (ref.read(sessionProvider).value == null) return;
    _polling = true;
    try {
      final count = await ref.refresh(unreadCountProvider.future);
      if (!mounted) return;
      // Only pull the list when there's something to seed or the badge moved.
      if (_seen != null && count == _lastCount) return;
      final items = await ref.read(notificationsProvider.notifier).sync();
      if (!mounted || items == null) return;
      _lastCount = count;
      final seen = _seen;
      if (seen == null) {
        _seen = {for (final n in items) n.id};
        return;
      }
      final fresh = [
        for (final n in items)
          if (!n.isRead && !seen.contains(n.id)) n,
      ];
      seen.addAll(items.map((n) => n.id));
      if (fresh.isNotEmpty) _announce(fresh);
    } catch (_) {
      // Offline / transient error: try again on the next tick.
    } finally {
      _polling = false;
    }
  }

  void _openNotifications() {
    final role = ref.read(sessionProvider).value?.role ?? Role.technician;
    final i = destinationsFor(
      role,
    ).indexWhere((d) => d.location == '/notifications');
    if (i >= 0) {
      navigationShell.goBranch(i, initialLocation: true);
    } else {
      context.go('/notifications');
    }
  }

  void _announce(List<AppNotification> fresh) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    // Several at once collapse into one summary so they don't queue for ages.
    final text = fresh.length == 1
        ? (fresh.first.body.isEmpty
              ? fresh.first.title
              : '${fresh.first.title}\n${fresh.first.body}')
        : '${fresh.length} new notifications\n${fresh.first.title}';
    // Queued (not replacing) so a later arrival never hides an earlier one.
    messenger.showSnackBar(
      SnackBar(
        content: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
        behavior: SnackBarBehavior.floating,
        // Short + swipe-away so it never sits over a screen's main button.
        duration: const Duration(seconds: 4),
        dismissDirection: DismissDirection.horizontal,
        action: SnackBarAction(label: 'View', onPressed: _openNotifications),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    final user = ref.watch(sessionProvider).value;
    final role = user?.role ?? Role.technician;
    final destinations = destinationsFor(role);
    final index = navigationShell.currentIndex;
    final current = index < destinations.length ? destinations[index] : null;
    final title = current?.title ?? '';
    // These tabs continue the hero band themselves (dashboard greeting, profile
    // identity, list count + search), so their app bar drops the sheet lip and
    // the two read as one charcoal surface.
    final onDashboard = AppShell._bandedTabs.contains(current?.location);
    final tablet = MediaQuery.sizeOf(context).width >= kTabletBreakpoint;

    void select(int i) =>
        navigationShell.goBranch(i, initialLocation: i == index);

    final appBar = HeroAppBar(
      title: Text(title),
      automaticallyImplyLeading: false,
      lip: !onDashboard,
    );

    if (tablet) {
      final p = paletteOf(context);
      return Scaffold(
        backgroundColor: p.hero,
        body: Row(
          children: [
            _HeroRail(
              destinations: destinations,
              selectedIndex: index,
              unread: unread,
              user: user,
              onSelect: select,
            ),
            Expanded(
              child: Scaffold(appBar: appBar, body: navigationShell),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: navigationShell,
      bottomNavigationBar: _IslandNav(
        destinations: destinations,
        selectedIndex: index,
        unread: unread,
        onSelect: select,
      ),
    );
  }
}

Widget _destIcon(
  BottomDestination d,
  int unread, {
  required Color color,
  double size = 22,
}) {
  final icon = Icon(d.icon, size: size, color: color);
  if (d.location == '/notifications' && unread > 0) {
    return Badge(label: Text(unread > 9 ? '9+' : '$unread'), child: icon);
  }
  return icon;
}

/// Phone navigation: a charcoal floating island. The active destination turns
/// white with a small accent dot under its label; the rest stay muted.
class _IslandNav extends StatelessWidget {
  const _IslandNav({
    required this.destinations,
    required this.selectedIndex,
    required this.unread,
    required this.onSelect,
  });

  final List<BottomDestination> destinations;
  final int selectedIndex;
  final int unread;
  final ValueChanged<int> onSelect;

  static const _activeFg = Colors.white;
  static const _idleFg = Color(0xFF9D9592);

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: p.background,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 6, 16, 12 + bottomInset),
        child: Container(
          height: 68,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: p.island,
            borderRadius: BorderRadius.circular(22),
            border: p.isDark ? Border.all(color: p.border) : null,
            boxShadow: const [
              BoxShadow(
                color: Color.fromRGBO(10, 20, 18, 0.22),
                blurRadius: 30,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var i = 0; i < destinations.length; i++)
                Expanded(
                  child: _IslandItem(
                    dest: destinations[i],
                    selected: i == selectedIndex,
                    unread: unread,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IslandItem extends StatelessWidget {
  const _IslandItem({
    required this.dest,
    required this.selected,
    required this.unread,
    required this.onTap,
  });

  final BottomDestination dest;
  final bool selected;
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? _IslandNav._activeFg : _IslandNav._idleFg;
    return Semantics(
      button: true,
      selected: selected,
      child: Tooltip(
        message: dest.label,
        excludeFromSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _destIcon(dest, unread, color: fg, size: 21),
                    const SizedBox(height: 3),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      // Six-tab roles are tight on narrow phones: shrink the
                      // label to fit rather than truncating it.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          dest.label,
                          maxLines: 1,
                          style: TextStyle(
                            color: fg,
                            fontSize: 10.5,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: selected ? 5 : 0,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tablet navigation: a persistent charcoal rail (logo, one labelled item per
/// destination, the signed-in user at the foot).
class _HeroRail extends StatelessWidget {
  const _HeroRail({
    required this.destinations,
    required this.selectedIndex,
    required this.unread,
    required this.user,
    required this.onSelect,
  });

  final List<BottomDestination> destinations;
  final int selectedIndex;
  final int unread;
  final User? user;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      child: SafeArea(
        right: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Container(
                width: 76,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const UpsLogo(size: 22),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (var i = 0; i < destinations.length; i++) ...[
                        _RailItem(
                          dest: destinations[i],
                          selected: i == selectedIndex,
                          unread: unread,
                          onTap: () => onSelect(i),
                        ),
                        const SizedBox(height: 6),
                      ],
                    ],
                  ),
                ),
              ),
              if (user != null)
                Tooltip(
                  message: user!.fullName,
                  child: InitialsAvatar(
                    initials: user!.initials,
                    imageUrl: user!.avatarUrl,
                    size: 42,
                    onHero: true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.dest,
    required this.selected,
    required this.unread,
    required this.onTap,
  });

  final BottomDestination dest;
  final bool selected;
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : Colors.white.withValues(alpha: 0.72);
    return Semantics(
      button: true,
      selected: selected,
      child: Tooltip(
        message: dest.label,
        excludeFromSemantics: true,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 80,
              height: 66,
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _destIcon(dest, unread, color: fg),
                  const SizedBox(height: 5),
                  Text(
                    dest.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: selected ? 5 : 0,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
