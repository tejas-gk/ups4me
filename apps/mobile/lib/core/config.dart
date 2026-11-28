/// Runtime configuration.
///
/// The API base URL is injected at build/run time with
/// `--dart-define=API_BASE_URL=...`. The default targets the local Docker
/// backend from an Android emulator, where `10.0.2.2` is the host loopback
/// alias and the api is published on `localhost:8100` (via WSL2 forwarding).
class AppConfig {
  const AppConfig._();

  static const bool isRelease = bool.fromEnvironment('dart.vm.product');

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: isRelease
        ? 'https://erpapi.ups4me.com/api/v1'
        : 'http://10.0.2.2:8100/api/v1',
  );

  static const String appName = 'UPS4ME';
}
