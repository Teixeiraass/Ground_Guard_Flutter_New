import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/network/auth_interceptor.dart';
import 'package:ground_guard_app/core/network/token_refresher.dart';

import 'fakes.dart';

void main() {
  late FakeTokenStore store;
  late FakeAdapter api;
  late FakeAdapter auth;
  late Dio dio;
  late int forcedLogouts;

  /// [refresh] answers POST /tokens/refresh; [handler] answers everything
  /// else. By default the API accepts only the token the refresh hands out.
  void build({
    Future<FakeResponse> Function(RequestOptions o)? handler,
    Future<FakeResponse> Function(RequestOptions o)? refresh,
  }) {
    store = FakeTokenStore();
    forcedLogouts = 0;

    auth = FakeAdapter(
      refresh ??
          (o) async => const FakeResponse(200, {
            'access_token': 'access-2',
            'acces_token_expires_at': '2030-01-01T00:00:00Z',
            'refresh_token': 'refresh-2',
            'refresh_token_expires_at': '2030-01-08T00:00:00Z',
            'session_id': 'session-2',
          }),
    );
    final refreshDio = Dio(BaseOptions(baseUrl: 'http://api.test'))
      ..httpClientAdapter = auth;

    api = FakeAdapter(
      handler ??
          (o) async => o.headers['Authorization'] == 'Bearer access-2'
              ? const FakeResponse(200, {'ok': true})
              : const FakeResponse(401, {'error': 'token has expired'}),
    );
    dio = Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = api;
    dio.interceptors.add(
      AuthInterceptor(
        dio,
        TokenRefresher(refreshDio, store: store),
        store: store,
        onUnauthorized: () async => forcedLogouts++,
      ),
    );
  }

  test('401 renova, guarda o refresh token novo e repete uma vez', () async {
    build();

    final response = await dio.get<dynamic>('/devices');

    expect(response.statusCode, 200);
    expect(auth.count('/tokens/refresh'), 1);
    expect(auth.requests.single.data, {'refresh_token': 'refresh-1'});
    expect(api.count('/devices'), 2);
    // Rotation: the old refresh token is dead, the new set must be stored.
    expect(store.access, 'access-2');
    expect(store.refresh, 'refresh-2');
    expect(store.session, 'session-2');
    expect(store.expiry, DateTime.utc(2030));
    expect(forcedLogouts, 0);
  });

  test('403 nunca dispara renovação nem logout', () async {
    build(
      handler: (o) async =>
          const FakeResponse(403, {'error': 'unique_violation'}),
    );

    await expectLater(
      dio.put<dynamic>('/devices/link/abc'),
      throwsA(
        isA<DioException>().having((e) => e.response?.statusCode, 's', 403),
      ),
    );

    expect(auth.requests, isEmpty);
    expect(api.requests, hasLength(1));
    expect(store.events, isEmpty);
    expect(forcedLogouts, 0);
  });

  test('várias 401 ao mesmo tempo compartilham uma única renovação', () async {
    build(
      refresh: (o) async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return const FakeResponse(200, {
          'access_token': 'access-2',
          'refresh_token': 'refresh-2',
          'session_id': 'session-2',
        });
      },
    );

    final responses = await Future.wait([
      for (var i = 0; i < 5; i++) dio.get<dynamic>('/r$i'),
    ]);

    expect(responses.every((r) => r.statusCode == 200), isTrue);
    expect(auth.count('/tokens/refresh'), 1);
  });

  test(
    'não entra em loop: uma renovação, uma repetição, e o erro sobe',
    () async {
      build(handler: (o) async => const FakeResponse(401, {'error': 'nope'}));

      await expectLater(
        dio.get<dynamic>('/devices'),
        throwsA(
          isA<DioException>().having((e) => e.response?.statusCode, 's', 401),
        ),
      );

      expect(auth.count('/tokens/refresh'), 1);
      expect(api.count('/devices'), 2);
      expect(forcedLogouts, 0);
    },
  );

  test('refresh recusado (401) encerra a sessão', () async {
    build(refresh: (o) async => const FakeResponse(401, {'error': 'blocked'}));

    await expectLater(
      dio.get<dynamic>('/devices'),
      throwsA(isA<DioException>()),
    );

    expect(forcedLogouts, 1);
    expect(store.events, ['clear']);
    expect(api.count('/devices'), 1);
  });

  for (final status in [429, 500, 503]) {
    test('refresh com $status não desloga o usuário', () async {
      build(refresh: (o) async => FakeResponse(status, {'error': 'x'}));

      await expectLater(
        dio.get<dynamic>('/devices'),
        throwsA(isA<DioException>()),
      );

      expect(forcedLogouts, 0);
      expect(store.events, isEmpty);
      expect(store.refresh, 'refresh-1');
    });
  }

  test('falha de rede no refresh não desloga o usuário', () async {
    build(refresh: (o) async => throw Exception('socket closed'));

    await expectLater(
      dio.get<dynamic>('/devices'),
      throwsA(isA<DioException>()),
    );

    expect(forcedLogouts, 0);
    expect(store.events, isEmpty);
  });

  test('sem refresh token, 401 encerra a sessão sem chamar a API', () async {
    build();
    store.refresh = null;

    await expectLater(
      dio.get<dynamic>('/devices'),
      throwsA(isA<DioException>()),
    );

    expect(auth.requests, isEmpty);
    expect(forcedLogouts, 1);
  });

  for (final code in ['USER_BANNED', 'USER_DELETED']) {
    test('403 $code encerra a sessão', () async {
      build(
        handler: (o) async => FakeResponse(403, {'error': 'x', 'code': code}),
      );

      await expectLater(
        dio.get<dynamic>('/devices'),
        throwsA(isA<DioException>()),
      );

      expect(forcedLogouts, 1);
      expect(store.events, ['clear']);
      expect(auth.requests, isEmpty);
    });
  }

  test('requisição marcada como kAuthNoRefresh não renova', () async {
    build();

    await expectLater(
      dio.post<dynamic>(
        '/users/logout',
        options: Options(extra: {kAuthNoRefresh: true}),
      ),
      throwsA(isA<DioException>()),
    );

    expect(auth.requests, isEmpty);
    expect(forcedLogouts, 0);
  });

  test('401 de requisição enviada antes da renovação só repete', () async {
    build(
      handler: (o) async {
        if (o.headers['Authorization'] == 'Bearer access-2') {
          return const FakeResponse(200, {'ok': true});
        }
        // While this request was in flight with the old token, another
        // one already renewed the session.
        store
          ..access = 'access-2'
          ..refresh = 'refresh-2';
        return const FakeResponse(401, {'error': 'token has expired'});
      },
    );

    final response = await dio.get<dynamic>('/devices');

    expect(response.statusCode, 200);
    // Renewing again would burn the fresh refresh token for nothing.
    expect(auth.requests, isEmpty);
    expect(api.count('/devices'), 2);
  });

  test('a repetição leva o corpo e os parâmetros originais', () async {
    build();

    await dio.put<dynamic>(
      '/devices/name/u1',
      data: {'name': 'Horta'},
      queryParameters: {'x': '1'},
    );

    final retry = api.requests.last;
    expect(retry.method, 'PUT');
    expect(retry.data, {'name': 'Horta'});
    expect(retry.queryParameters, {'x': '1'});
    expect(retry.headers['Authorization'], 'Bearer access-2');
    expect(retry.extra[kAuthRetried], isTrue);
  });
}
