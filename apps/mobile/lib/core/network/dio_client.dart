import 'package:dio/dio.dart';

import '../../data/models/token_pair.dart';
import '../config.dart';
import '../storage/token_store.dart';

/// Wraps a configured [Dio] with a Bearer-auth interceptor that performs a
/// single-flight, rotating **refresh-on-401 then retry-once**.
class ApiClient {
  ApiClient({required this.tokens, required this.onSessionExpired})
      : dio = Dio(
          BaseOptions(
            baseUrl: AppConfig.apiBaseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
            headers: {'Content-Type': 'application/json'},
            // Let us handle non-2xx ourselves via onError.
          ),
        ) {
    dio.interceptors.add(
      _AuthInterceptor(
        dio: dio,
        tokens: tokens,
        onSessionExpired: onSessionExpired,
      ),
    );
  }

  final Dio dio;
  final TokenStore tokens;
  final void Function() onSessionExpired;
}

class _AuthInterceptor extends Interceptor {
  _AuthInterceptor({
    required this.dio,
    required this.tokens,
    required this.onSessionExpired,
  });

  final Dio dio;
  final TokenStore tokens;
  final void Function() onSessionExpired;

  Future<bool>? _refreshing;

  /// Endpoints that must NOT carry an access token and must NOT trigger refresh.
  static const _authFree = {
    '/auth/login',
    '/auth/refresh',
    '/auth/forgot-password',
    '/auth/reset-password',
    '/auth/set-password',
    '/auth/verify-email',
  };

  bool _isAuthFree(String path) => _authFree.any(path.endsWith);

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isAuthFree(options.path)) {
      final access = await tokens.readAccess();
      if (access != null && access.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $access';
      }
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final status = err.response?.statusCode;
    final req = err.requestOptions;
    final alreadyRetried = req.extra['__retried'] == true;

    if (status != 401 || _isAuthFree(req.path) || alreadyRetried) {
      return handler.next(err);
    }

    final refreshed = await _refresh();
    if (!refreshed) {
      onSessionExpired();
      return handler.next(err);
    }

    try {
      req.extra['__retried'] = true;
      final access = await tokens.readAccess();
      req.headers['Authorization'] = 'Bearer $access';
      final response = await dio.fetch<dynamic>(req);
      return handler.resolve(response);
    } on DioException catch (e) {
      return handler.next(e);
    }
  }

  /// Single-flight refresh: concurrent 401s share one refresh call.
  Future<bool> _refresh() => _refreshing ??= _doRefresh().whenComplete(() {
        _refreshing = null;
      });

  Future<bool> _doRefresh() async {
    final refresh = await tokens.readRefresh();
    if (refresh == null || refresh.isEmpty) return false;
    try {
      // Bare Dio so this call does not re-enter the auth interceptor.
      final bare = Dio(
        BaseOptions(
          baseUrl: dio.options.baseUrl,
          headers: {'Content-Type': 'application/json'},
        ),
      );
      final resp = await bare.post<dynamic>(
        '/auth/refresh',
        data: {'refresh_token': refresh},
      );
      final pair = TokenPair.fromJson(resp.data as Map<String, dynamic>);
      // Refresh is rotating with reuse detection: persist BOTH new tokens.
      await tokens.save(access: pair.accessToken, refresh: pair.refreshToken);
      return true;
    } catch (_) {
      await tokens.clear();
      return false;
    }
  }
}
