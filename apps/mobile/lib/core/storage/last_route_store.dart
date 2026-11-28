import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists the last visited in-app location so a cold start caused by Android
/// destroying the app while the device camera is in the foreground can restore
/// the screen the user was on instead of bouncing to the dashboard.
class LastRouteStore {
  LastRouteStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _kLastRoute = 'ups_last_route';

  Future<void> save(String location) => _storage.write(key: _kLastRoute, value: location);
  Future<String?> read() => _storage.read(key: _kLastRoute);
  Future<void> clear() => _storage.delete(key: _kLastRoute);
}
