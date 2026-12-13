import 'package:flutter/foundation.dart';

class ApiConfig {
  // Define o ambiente via --dart-define=APP_ENV=dev
  // Valores possíveis: local, dev, prod
  static const String _explicitEnv = String.fromEnvironment('APP_ENV');

  // A release build without APP_ENV must never talk plain HTTP to a LAN IP.
  static String get _env => _explicitEnv.isNotEmpty
      ? _explicitEnv
      : (kReleaseMode ? 'prod' : 'local');

  // Address of the machine running the API in local mode. It changes with the
  // Wi-Fi network, so scripts/run_local.sh detects it and passes
  // --dart-define=API_HOST=<ip>; the default is only a last resort.
  static const String _machineIp = String.fromEnvironment(
    'API_HOST',
    defaultValue: '192.168.15.7',
  );
  static const String _localPort = String.fromEnvironment(
    'API_PORT',
    defaultValue: '8080',
  );

  static String get _host {
    switch (_env) {
      case 'dev':
        return 'api-dev.ground-guard.com.br';
      case 'prod':
        return 'api.ground-guard.com.br';
      case 'local':
        return '$_machineIp:$_localPort';
      default:
        return '$_machineIp:$_localPort';
    }
  }

  static String get _protocol {
    // Local usa http, dev/prod usam https
    return _env == 'local' ? 'http' : 'https';
  }

  // Full override, e.g. a tunnel: --dart-define=API_BASE_URL=https://x.trycloudflare.com
  static const String _baseOverride = String.fromEnvironment('API_BASE_URL');

  static String get _origin => checkedOrigin(
    _baseOverride.isNotEmpty
        ? (_baseOverride.endsWith('/')
              ? _baseOverride.substring(0, _baseOverride.length - 1)
              : _baseOverride)
        : '$_protocol://$_host',
    release: kReleaseMode,
  );

  /// A release build only ever talks HTTPS. A build flag (APP_ENV=local,
  /// or an http:// API_BASE_URL) can't make a published app send logins and
  /// tokens in clear text: it fails loudly instead.
  @visibleForTesting
  static String checkedOrigin(String origin, {required bool release}) {
    if (release && !origin.startsWith('https://')) {
      throw StateError(
        'Release builds require an https API (got "$origin"). '
        'Check APP_ENV / API_BASE_URL.',
      );
    }
    return origin;
  }

  static String get baseUrl => '$_origin/api/v1';

  static String getFullImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;

    final cleanPath = path.startsWith('/') ? path.substring(1) : path;

    return '$_origin/$cleanPath';
  }

  // Helper para saber se estamos em ambiente de desenvolvimento
  static bool get isLocal => _env == 'local';
  static bool get isDev => _env == 'dev';
  static bool get isProd => _env == 'prod';
}
