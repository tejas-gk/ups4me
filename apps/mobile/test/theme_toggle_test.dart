import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ups4me_mobile/app/providers.dart';
import 'package:ups4me_mobile/core/theme/app_theme.dart';
import 'package:ups4me_mobile/core/theme/tokens.dart';
import 'package:ups4me_mobile/data/models/role.dart';
import 'package:ups4me_mobile/data/models/user.dart';
import 'package:ups4me_mobile/data/profile_repository.dart';
import 'package:ups4me_mobile/features/profile/profile_screen.dart';

/// Hermetic proof of the theme-toggle chain:
/// tap "Dark" → _patch → ProfileRepository.update → setUser → themeModeProvider
/// → MaterialApp.themeMode. No emulator/network, so it's deterministic.
User _mk({String theme = 'system', String accent = '#7A5AF8'}) => User(
      id: '1',
      email: 'admin@example.com',
      fullName: 'Super Admin',
      role: Role.admin,
      theme: theme,
      accentColor: accent,
    );

class _FakeProfileRepo extends ProfileRepository {
  _FakeProfileRepo(this._current) : super(Dio());
  User _current;

  @override
  Future<User> get() async => _current;

  @override
  Future<User> update(Map<String, dynamic> patch) async {
    _current = _mk(
      theme: (patch['theme'] as String?) ?? _current.theme,
      accent: (patch['accent_color'] as String?) ?? _current.accentColor,
    );
    return _current;
  }
}

class _FakeSession extends SessionNotifier {
  _FakeSession(this._initial);
  final User _initial;

  @override
  Future<User?> build() async => _initial;
}

ThemeMode _mode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode ??
    ThemeMode.system;

void main() {
  testWidgets('Appearance → Dark re-themes the whole app', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final admin = _mk();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepo(admin)),
          sessionProvider.overrideWith(() => _FakeSession(admin)),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: buildAppTheme(lightPalette, ref.watch(accentColorProvider)),
            darkTheme: buildAppTheme(darkPalette, ref.watch(accentColorProvider)),
            themeMode: ref.watch(themeModeProvider),
            home: const Scaffold(body: ProfileScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(_mode(tester), ThemeMode.system);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(_mode(tester), ThemeMode.dark, reason: 'tapping Dark should re-theme');

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(_mode(tester), ThemeMode.light);
  });
}
