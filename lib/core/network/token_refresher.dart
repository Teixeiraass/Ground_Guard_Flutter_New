import 'package:dio/dio.dart';

import '../storage/token_store.dart';

enum RefreshOutcome {
  /// New tokens were stored.
  refreshed,

  /// The server refused the refresh token: the session is over.
  rejected,

  /// Could not reach a verdict (offline, timeout, 429, 5xx). The session may
  /// still be valid, so the user must not be logged out for this.
  failed,
}

/// Renews the session. Single-flight: the API rotates the refresh token on
/// every use, so two concurrent renewals would have the second one present
/// an already-dead token. Everyone who asks while one is running shares it.
class TokenRefresher {
  final Dio _dio;
  final TokenStore _store;
  Future<RefreshOutcome>? _inFlight;

  /// [dio] must not carry the auth interceptor (a 401 here must not recurse).
  TokenRefresher(this._dio, {TokenStore store = const SecureTokenStore()})
    : _store = store;

  Future<RefreshOutcome> refresh() {
    return _inFlight ??= _run().whenComplete(() => _inFlight = null);
  }

  Future<RefreshOutcome> _run() async {
    final refreshToken = await _store.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return RefreshOutcome.rejected;
    }

    try {
      final response = await _dio.post<dynamic>(
        '/tokens/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = response.data;
      if (data is! Map) return RefreshOutcome.failed;

      final access = data['access_token'];
      if (access is! String || access.isEmpty) return RefreshOutcome.failed;

      // Servers without rotation return only the access token; keep the
      // current refresh token and session in that case.
      final newRefresh = data['refresh_token'];
      final newSession = data['session_id'];
      final expiresRaw =
          data['acces_token_expires_at'] ?? data['access_token_expires_at'];

      await _store.saveSession(
        accessToken: access,
        refreshToken: newRefresh is String && newRefresh.isNotEmpty
            ? newRefresh
            : refreshToken,
        sessionId: newSession is String && newSession.isNotEmpty
            ? newSession
            : (await _store.getSessionId() ?? ''),
        accessTokenExpiresAt: expiresRaw is String
            ? DateTime.tryParse(expiresRaw)
            : null,
      );
      return RefreshOutcome.refreshed;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401 || status == 403) return RefreshOutcome.rejected;
      return RefreshOutcome.failed;
    } catch (_) {
      return RefreshOutcome.failed;
    }
  }
}
