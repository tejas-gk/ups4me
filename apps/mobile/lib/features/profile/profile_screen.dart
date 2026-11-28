import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/hex_color.dart';
import '../../data/models/user.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).value;
    if (user == null) return const SizedBox.shrink();

    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          _ProfileHeader(user: user, onSignOut: () => _confirmSignOut(context, ref)),
          Material(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: const [
                Tab(text: 'Profile'),
                Tab(text: 'Security'),
                Tab(text: 'Appearance'),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              children: [
                _ProfileTab(user: user),
                const _SecurityTab(),
                _AppearanceTab(user: user),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Sign out?'),
      content: const Text('You’ll need to sign in again to use the app.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
      ],
    ),
  );
  if (ok == true) {
    await ref.read(sessionProvider.notifier).logout();
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.user, required this.onSignOut});

  final User user;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return HeroBand(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 22),
      child: Row(
        children: [
          InitialsAvatar(
            initials: user.initials,
            imageUrl: user.avatarUrl,
            size: 58,
            onHero: true,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: Colors.white,
                  ),
                ),
                Text(
                  user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 8),
                HeroPill(label: user.role.label),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(LucideIcons.logOut, color: Colors.white),
            onPressed: onSignOut,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Profile tab
// ---------------------------------------------------------------------------
class _ProfileTab extends ConsumerStatefulWidget {
  const _ProfileTab({required this.user});
  final User user;

  @override
  ConsumerState<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends ConsumerState<_ProfileTab> {
  late final _fullName = TextEditingController(text: widget.user.fullName);
  late final _phone = TextEditingController(text: widget.user.phone ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final updated = await ref.read(profileRepositoryProvider).update({
        'full_name': _fullName.text.trim(),
        'phone': _phone.text.trim(),
      });
      ref.read(sessionProvider.notifier).setUser(updated);
      if (mounted) _toast(context, 'Profile saved');
    } on ApiError catch (e) {
      if (mounted) _toast(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  InitialsAvatar(
                    initials: user.initials,
                    imageUrl: user.avatarUrl,
                    size: 56,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user.email,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        StatusPill(label: user.role.label, tone: StatusTone.neutral),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              LabeledField(
                label: 'Full name',
                child: TextField(controller: _fullName),
              ),
              const SizedBox(height: 16),
              LabeledField(
                label: 'Phone',
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(label: 'Save changes', loading: _saving, onPressed: _save),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Security tab
// ---------------------------------------------------------------------------
class _SecurityTab extends ConsumerStatefulWidget {
  const _SecurityTab();

  @override
  ConsumerState<_SecurityTab> createState() => _SecurityTabState();
}

class _SecurityTabState extends ConsumerState<_SecurityTab> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  final _newEmail = TextEditingController();
  final _emailPassword = TextEditingController();
  bool _savingPassword = false;
  bool _savingEmail = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    _newEmail.dispose();
    _emailPassword.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (_new.text.length < 8) {
      _toast(context, 'New password must be at least 8 characters');
      return;
    }
    if (_new.text != _confirm.text) {
      _toast(context, 'Passwords do not match');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _savingPassword = true);
    try {
      await ref.read(profileRepositoryProvider).changePassword(
            currentPassword: _current.text,
            newPassword: _new.text,
          );
      if (mounted) {
        _current.clear();
        _new.clear();
        _confirm.clear();
        _toast(context, 'Password updated');
      }
    } on ApiError catch (e) {
      if (mounted) _toast(context, e.message);
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  Future<void> _changeEmail() async {
    FocusScope.of(context).unfocus();
    setState(() => _savingEmail = true);
    try {
      await ref.read(profileRepositoryProvider).changeEmail(
            newEmail: _newEmail.text.trim(),
            currentPassword: _emailPassword.text,
          );
      if (mounted) {
        _newEmail.clear();
        _emailPassword.clear();
        _toast(context, 'Check your new inbox to confirm the change');
      }
    } on ApiError catch (e) {
      if (mounted) _toast(context, e.message);
    } finally {
      if (mounted) setState(() => _savingEmail = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle('Change password'),
              const SizedBox(height: 16),
              LabeledField(
                label: 'Current password',
                child: TextField(controller: _current, obscureText: true),
              ),
              const SizedBox(height: 14),
              LabeledField(
                label: 'New password',
                child: TextField(controller: _new, obscureText: true),
              ),
              const SizedBox(height: 14),
              LabeledField(
                label: 'Confirm new password',
                child: TextField(controller: _confirm, obscureText: true),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: 'Update password',
                loading: _savingPassword,
                onPressed: _changePassword,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle('Change email'),
              const SizedBox(height: 16),
              LabeledField(
                label: 'New email',
                child: TextField(
                  controller: _newEmail,
                  keyboardType: TextInputType.emailAddress,
                ),
              ),
              const SizedBox(height: 14),
              LabeledField(
                label: 'Current password',
                child: TextField(controller: _emailPassword, obscureText: true),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: 'Update email',
                loading: _savingEmail,
                onPressed: _changeEmail,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context)
          .textTheme
          .titleSmall
          ?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}

// ---------------------------------------------------------------------------
// Appearance tab
// ---------------------------------------------------------------------------
class _AppearanceTab extends ConsumerStatefulWidget {
  const _AppearanceTab({required this.user});
  final User user;

  @override
  ConsumerState<_AppearanceTab> createState() => _AppearanceTabState();
}

class _AppearanceTabState extends ConsumerState<_AppearanceTab> {
  Future<void> _patch(Map<String, dynamic> patch) async {
    try {
      final updated = await ref.read(profileRepositoryProvider).update(patch);
      ref.read(sessionProvider.notifier).setUser(updated);
    } on ApiError catch (e) {
      if (mounted) _toast(context, e.message);
    }
  }

  Future<void> _customAccent() async {
    final controller = TextEditingController(text: widget.user.accentColor);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom accent'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: '#7A5AF8'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (result != null && hexToColor(result) != null) {
      await _patch({'accent_color': colorToHex(hexToColor(result)!)});
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).value ?? widget.user;
    final currentAccent = resolveAccent(hexToColor(user.accentColor));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle('Theme'),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 'light',
                    label: Text('Light'),
                    icon: Icon(LucideIcons.sun, size: 16),
                  ),
                  ButtonSegment(
                    value: 'dark',
                    label: Text('Dark'),
                    icon: Icon(LucideIcons.moon, size: 16),
                  ),
                  ButtonSegment(
                    value: 'system',
                    label: Text('System'),
                    icon: Icon(LucideIcons.monitor, size: 16),
                  ),
                ],
                selected: {user.theme},
                onSelectionChanged: (s) => _patch({'theme': s.first}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle('Accent color'),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final preset in kAccentPresets)
                    _Swatch(
                      color: preset.color,
                      selected: preset.color.toARGB32() == currentAccent.toARGB32(),
                      onTap: () => _patch({'accent_color': colorToHex(preset.color)}),
                    ),
                  _CustomSwatch(onTap: _customAccent),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 28,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: selected
            ? const Icon(Icons.check, color: Colors.white, size: 20)
            : null,
      ),
    );
  }
}

class _CustomSwatch extends StatelessWidget {
  const _CustomSwatch({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 28,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Theme.of(context).dividerColor, width: 1.5),
        ),
        child: Icon(LucideIcons.palette, size: 20, color: mutedColor(context)),
      ),
    );
  }
}
