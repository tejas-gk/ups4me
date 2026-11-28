import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/config.dart';
import 'core/network/retry_policy.dart';
import 'core/storage/last_route_store.dart';
import 'core/storage/token_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.isRelease && !AppConfig.apiBaseUrl.startsWith('https://')) {
    throw StateError('Release builds require an HTTPS API_BASE_URL');
  }
  // Android 15+ (targetSdk 35) enforces edge-to-edge. Opt in explicitly and make
  // the system bars transparent so screens WITHOUT a bottom NavigationBar (e.g.
  // dashboard-pushed full-screen routes) don't render a black scrim behind the
  // status/navigation bars. Per-theme icon brightness is set via the AppBar theme.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
  ));

  // Restore the last screen ONLY when the app is cold-starting with an existing
  // logged-in session — i.e. the app was killed while in use (camera), not a
  // fresh launch/login. This prevents a new login from jumping to a stale route.
  String? restoreRoute;
  if ((await TokenStore().readAccess()) != null) {
    restoreRoute = await LastRouteStore().read();
  }

  runApp(ProviderScope(
    retry: providerRetry,
    overrides: [restoreRouteProvider.overrideWithValue(restoreRoute)],
    child: const UpsApp(),
  ));
}
