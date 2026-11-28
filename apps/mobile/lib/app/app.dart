import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'providers.dart';
import 'router.dart';

class UpsApp extends ConsumerWidget {
  const UpsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = ref.watch(accentColorProvider);
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      // Restores WIDGET state (scroll offsets, form fields) across Android
      // activity/process recreation — e.g. the OS killing the app while the device
      // camera is in the foreground. Which SCREEN you return to is deliberately not
      // restored here; see the note on restoration in router.dart.
      restorationScopeId: 'ups4me',
      theme: buildAppTheme(lightPalette, accent),
      darkTheme: buildAppTheme(darkPalette, accent),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
