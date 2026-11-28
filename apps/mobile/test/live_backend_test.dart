@Tags(['live'])
library;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ups4me_mobile/data/models/token_pair.dart';
import 'package:ups4me_mobile/data/models/user.dart';

/// Integration check against a RUNNING backend (docker compose up).
/// Run explicitly: `flutter test test/live_backend_test.dart`.
/// Skips itself when the backend isn't reachable, so it won't break CI.
///
/// Base URL is localhost from the host test VM (the emulator would use
/// 10.0.2.2 instead). Uses the app's own DTOs to prove the real contract.
void main() {
  final dio = Dio(BaseOptions(
    baseUrl: 'http://localhost:8100/api/v1',
    validateStatus: (_) => true,
  ));

  const email = 'admin@example.com';
  const password = 'AdminPass123!';

  test('login → me → notifications → profile against the live API', () async {
    // Skip gracefully if the stack isn't up.
    try {
      final health = await dio.get<dynamic>('/health');
      if (health.statusCode != 200) {
        markTestSkipped('backend not healthy');
        return;
      }
    } catch (_) {
      markTestSkipped('backend not reachable at localhost:8100');
      return;
    }

    // 1) Login returns a TokenPair.
    final login = await dio.post<dynamic>(
      '/auth/login',
      data: {'email': email, 'password': password},
    );
    expect(login.statusCode, 200, reason: '${login.data}');
    final tokens = TokenPair.fromJson(login.data as Map<String, dynamic>);
    expect(tokens.accessToken, isNotEmpty);
    expect(tokens.refreshToken, isNotEmpty);

    final auth = Options(headers: {'Authorization': 'Bearer ${tokens.accessToken}'});

    // 2) /auth/me identifies the superadmin.
    final me = await dio.get<dynamic>('/auth/me', options: auth);
    expect(me.statusCode, 200);
    final user = User.fromJson(me.data as Map<String, dynamic>);
    expect(user.email, email);
    expect(user.role.wire, 'admin');

    // 3) Notifications unread count is shaped as expected.
    final unread = await dio.get<dynamic>('/notifications/unread-count', options: auth);
    expect(unread.statusCode, 200);
    expect((unread.data as Map)['count'], isA<int>());

    // 4) Profile round-trips through the app's User model.
    final profile = await dio.get<dynamic>('/profile', options: auth);
    expect(profile.statusCode, 200);
    expect(User.fromJson(profile.data as Map<String, dynamic>).email, email);

    // 4b) Users list with the app's page_size (backend caps it at 100).
    final users = await dio.get<dynamic>(
      '/users',
      queryParameters: {'page': 1, 'page_size': 100},
      options: auth,
    );
    expect(users.statusCode, 200, reason: '${users.data}');
    expect((users.data as Map)['items'], isA<List>());

    // 5) Refresh rotates and returns a fresh, different token pair.
    final refreshed = await dio.post<dynamic>(
      '/auth/refresh',
      data: {'refresh_token': tokens.refreshToken},
    );
    expect(refreshed.statusCode, 200);
    final rotated = TokenPair.fromJson(refreshed.data as Map<String, dynamic>);
    expect(rotated.refreshToken, isNot(tokens.refreshToken));
  });
}
