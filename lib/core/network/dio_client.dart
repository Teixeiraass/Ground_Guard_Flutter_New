import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_interceptor.dart';
import '../demo/demo_interceptor.dart';
import '../util/api_config.dart';
import 'token_refresher.dart';
import '../auth/auth_signals.dart';

/// Renews tokens for every consumer (HTTP interceptor, websocket, logout),
/// on its own Dio so a failed renewal can't re-enter the auth interceptor.
final tokenRefresherProvider = Provider<TokenRefresher>((ref) {
  return TokenRefresher(
    Dio(
      BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        contentType: 'application/json',
      ),
    ),
  );
});

final dioProvider = Provider<Dio>((ref) {
  final baseUrl = ApiConfig.baseUrl;

  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      contentType: 'application/json',
    ),
  );

  // First, so demo requests never reach the network or the token logic.
  dio.interceptors.add(DemoInterceptor());

  dio.interceptors.add(
    AuthInterceptor(
      dio,
      ref.watch(tokenRefresherProvider),
      onUnauthorized: () async {
        ref.read(forceLogoutProvider.notifier).state = true;
      },
    ),
  );

  // Debug builds only, and never headers or bodies: they carry the bearer
  // token, passwords, refresh/ID tokens and chat messages.
  if (kDebugMode) {
    dio.interceptors.add(
      LogInterceptor(
        requestHeader: false,
        requestBody: false,
        responseHeader: false,
        responseBody: false,
        error: true,
        logPrint: (obj) => debugPrint('DEBUG_DIO: $obj'),
      ),
    );
  }

  return dio;
});
