import 'package:dio/dio.dart';

import '../storage/token_store.dart';
import 'token_refresher.dart';

/// `extra` flag set on the one retry after a token renewal, so a request is
/// never retried twice.
const kAuthRetried = 'auth_retried';

/// `extra` flag for requests that must not trigger a renewal (logout: its
/// body names the session, which a renewal would replace).
const kAuthNoRefresh = 'auth_no_refresh';

/// Account states the API reports with 403. The session is useless from then
/// on, so the user is sent back to login instead of seeing errors everywhere.
const _terminalAccountCodes = {'USER_BANNED', 'USER_DELETED'};

class AuthInterceptor extends Interceptor {
  final Dio _dio;
  final TokenRefresher _refresher;
  final TokenStore _store;
  final Future<void> Function()? onUnauthorized;

  AuthInterceptor(
    this._dio,
    this._refresher, {
    TokenStore store = const SecureTokenStore(),
    this.onUnauthorized,
  }) : _store = store;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _store.getAccessToken();
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final status = err.response?.statusCode;
    final request = err.requestOptions;

    if (status == 403 && _isTerminalAccountState(err.response?.data)) {
      await _forceLogout();
      return handler.next(err);
    }

    // Only 401 means "token no longer accepted". 403 is a real answer
    // (not the owner, already linked...) and must reach the caller: renewing
    // on it loops until the refresh rate limit logs the user out.
    final canRenew =
        status == 401 &&
        request.extra[kAuthRetried] != true &&
        request.extra[kAuthNoRefresh] != true;
    if (!canRenew) return handler.next(err);

    final current = await _store.getAccessToken();
    final sentWith = request.headers['Authorization'];
    final alreadyRenewed = current != null && sentWith != 'Bearer $current';

    if (!alreadyRenewed) {
      switch (await _refresher.refresh()) {
        case RefreshOutcome.refreshed:
          break;
        case RefreshOutcome.rejected:
          await _forceLogout();
          return handler.next(err);
        case RefreshOutcome.failed:
          // Offline, rate limited or server error: the session may be fine.
          return handler.next(err);
      }
    }

    final token = await _store.getAccessToken();
    if (token == null) return handler.next(err);

    try {
      final data = request.data;
      final retry = request.copyWith(
        // A FormData body is single-use once sent.
        data: data is FormData ? data.clone() : data,
        headers: {...request.headers, 'Authorization': 'Bearer $token'},
        extra: {...request.extra, kAuthRetried: true},
      );
      handler.resolve(await _dio.fetch<dynamic>(retry));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  bool _isTerminalAccountState(dynamic body) =>
      body is Map && _terminalAccountCodes.contains(body['code']);

  Future<void> _forceLogout() async {
    await _store.clear();
    await onUnauthorized?.call();
  }
}
