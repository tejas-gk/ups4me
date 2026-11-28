import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import '../core/storage/last_route_store.dart';
import '../core/storage/token_store.dart';
import 'models/token_pair.dart';
import 'models/user.dart';

/// Auth flows against the FastAPI backend (`/auth/*`). Tokens are JSON Bearer.
class AuthRepository {
  AuthRepository({required this.dio, required this.tokens});

  final Dio dio;
  final TokenStore tokens;

  Future<bool> hasSession() async {
    final refresh = await tokens.readRefresh();
    return refresh != null && refresh.isNotEmpty;
  }

  Future<User> me() => guardApi(() async {
        final resp = await dio.get<dynamic>('/auth/me');
        return User.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<User> login(String email, String password) => guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/auth/login',
          data: {'email': email, 'password': password},
        );
        await _store(resp.data as Map<String, dynamic>);
        return me();
      });

  /// New-account activation → auto-login (`/auth/set-password` returns a TokenPair).
  Future<User> setPassword(String token, String newPassword) =>
      guardApi(() async {
        final resp = await dio.post<dynamic>(
          '/auth/set-password',
          data: {'token': token, 'new_password': newPassword},
        );
        await _store(resp.data as Map<String, dynamic>);
        return me();
      });

  Future<void> forgotPassword(String email) => guardApi(() async {
        await dio.post<dynamic>('/auth/forgot-password', data: {'email': email});
      });

  Future<void> resetPassword(String token, String newPassword) =>
      guardApi(() async {
        await dio.post<dynamic>(
          '/auth/reset-password',
          data: {'token': token, 'new_password': newPassword},
        );
      });

  Future<void> verifyEmail(String token) => guardApi(() async {
        await dio.post<dynamic>('/auth/verify-email', data: {'token': token});
      });

  Future<void> logout() async {
    final refresh = await tokens.readRefresh();
    if (refresh != null && refresh.isNotEmpty) {
      try {
        await dio.post<dynamic>('/auth/logout', data: {'refresh_token': refresh});
      } catch (_) {
        // best-effort server revoke; always clear locally below
      }
    }
    await tokens.clear();
    await LastRouteStore().clear();  // don't restore a previous user's screen
  }

  Future<void> _store(Map<String, dynamic> json) async {
    final pair = TokenPair.fromJson(json);
    await tokens.save(access: pair.accessToken, refresh: pair.refreshToken);
  }
}
