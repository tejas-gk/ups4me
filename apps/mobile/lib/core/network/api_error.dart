import 'package:dio/dio.dart';

/// Normalized API error. Handles BOTH backend shapes:
///  - app envelope `{"error": {"code", "message"}}`
///  - FastAPI request-validation `{"detail": [...]}` / `{"detail": "..."}`
class ApiError implements Exception {
  ApiError({this.status, required this.code, required this.message});

  final int? status;
  final String code;
  final String message;

  bool get isUnauthorized => status == 401 || code == 'unauthorized';

  factory ApiError.fromResponse(int? status, dynamic data) {
    if (data is Map) {
      final err = data['error'];
      if (err is Map && err['message'] != null) {
        return ApiError(
          status: status,
          code: (err['code'] ?? 'error').toString(),
          message: err['message'].toString(),
        );
      }
      final detail = data['detail'];
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        final msg = first is Map
            ? (first['msg']?.toString() ?? 'Invalid input')
            : first.toString();
        return ApiError(status: status, code: 'validation_error', message: msg);
      }
      if (detail is String && detail.isNotEmpty) {
        return ApiError(status: status, code: 'error', message: detail);
      }
    }
    return ApiError(
      status: status,
      code: 'error',
      message: status == null
          ? 'Network error — check your connection.'
          : 'Something went wrong (HTTP $status).',
    );
  }

  @override
  String toString() => message;
}

/// Runs an API call and converts any [DioException] into an [ApiError].
Future<T> guardApi<T>(Future<T> Function() run) async {
  try {
    return await run();
  } on DioException catch (e) {
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      throw ApiError(
        status: null,
        code: 'network_error',
        message: 'Cannot reach the server. Check your connection and API URL.',
      );
    }
    throw ApiError.fromResponse(e.response?.statusCode, e.response?.data);
  }
}
