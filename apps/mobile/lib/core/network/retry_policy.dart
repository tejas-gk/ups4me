import 'api_error.dart';

/// Riverpod 3 automatically retries providers that throw. That is right for a
/// flaky network, but wrong for errors the server has already decided (4xx:
/// forbidden, validation, not found) — retrying those leaves the screen stuck
/// on its loading skeleton instead of showing the message and a Retry button.
///
/// 4xx → fail immediately; anything else → up to 5 retries with backoff.
Duration? providerRetry(int retryCount, Object error) {
  final status = error is ApiError ? error.status : null;
  if (status != null && status >= 400 && status < 500) return null;
  if (retryCount >= 5) return null;
  return Duration(milliseconds: 200 * (1 << retryCount));
}
