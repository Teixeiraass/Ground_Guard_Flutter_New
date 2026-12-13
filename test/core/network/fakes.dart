import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ground_guard_app/core/storage/token_store.dart';

class FakeTokenStore implements TokenStore {
  FakeTokenStore({
    this.access = 'access-1',
    this.refresh = 'refresh-1',
    this.session = 'session-1',
  });

  String? access;
  String? refresh;
  String? session;
  DateTime? expiry;
  final events = <String>[];

  @override
  Future<String?> getAccessToken() async => access;
  @override
  Future<String?> getRefreshToken() async => refresh;
  @override
  Future<String?> getSessionId() async => session;
  @override
  Future<DateTime?> getAccessTokenExpiry() async => expiry;

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String sessionId,
    DateTime? accessTokenExpiresAt,
  }) async {
    access = accessToken;
    refresh = refreshToken;
    session = sessionId;
    expiry = accessTokenExpiresAt;
    events.add('save');
  }

  @override
  Future<void> clear() async {
    access = refresh = session = null;
    expiry = null;
    events.add('clear');
  }
}

class FakeResponse {
  final int status;
  final Object? body;
  const FakeResponse(this.status, [this.body]);
}

/// Answers requests from a function and records them.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final Future<FakeResponse> Function(RequestOptions options) handler;
  final requests = <RequestOptions>[];

  int count(String path) => requests.where((r) => r.path == path).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final response = await handler(options);
    return ResponseBody.fromString(
      jsonEncode(response.body ?? {}),
      response.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
