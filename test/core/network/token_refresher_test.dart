import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/network/token_refresher.dart';

import 'fakes.dart';

void main() {
  TokenRefresher build(FakeTokenStore store, FakeAdapter adapter) =>
      TokenRefresher(
        Dio(BaseOptions(baseUrl: 'http://api.test'))
          ..httpClientAdapter = adapter,
        store: store,
      );

  test('chamadas simultâneas usam uma única requisição', () async {
    final store = FakeTokenStore();
    final adapter = FakeAdapter((o) async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return const FakeResponse(200, {
        'access_token': 'a2',
        'refresh_token': 'r2',
        'session_id': 's2',
      });
    });
    final refresher = build(store, adapter);

    final results = await Future.wait([
      refresher.refresh(),
      refresher.refresh(),
      refresher.refresh(),
    ]);

    expect(results, everyElement(RefreshOutcome.refreshed));
    expect(adapter.requests, hasLength(1));
    expect(store.refresh, 'r2');
    expect(store.session, 's2');
  });

  test('uma renovação posterior usa o refresh token novo', () async {
    final store = FakeTokenStore();
    var n = 1;
    final adapter = FakeAdapter((o) async {
      n++;
      return FakeResponse(200, {
        'access_token': 'a$n',
        'refresh_token': 'r$n',
        'session_id': 's$n',
      });
    });
    final refresher = build(store, adapter);

    await refresher.refresh();
    await refresher.refresh();

    expect(adapter.requests[0].data, {'refresh_token': 'refresh-1'});
    expect(adapter.requests[1].data, {'refresh_token': 'r2'});
    expect(store.refresh, 'r3');
  });

  test('servidor sem rotação: mantém refresh token e sessão', () async {
    final store = FakeTokenStore();
    final refresher = build(
      store,
      FakeAdapter((o) async => const FakeResponse(200, {'access_token': 'a2'})),
    );

    expect(await refresher.refresh(), RefreshOutcome.refreshed);
    expect(store.access, 'a2');
    expect(store.refresh, 'refresh-1');
    expect(store.session, 'session-1');
  });

  test('401/403 = rejeitado; 429/5xx = falha', () async {
    for (final entry in {
      401: RefreshOutcome.rejected,
      403: RefreshOutcome.rejected,
      429: RefreshOutcome.failed,
      500: RefreshOutcome.failed,
    }.entries) {
      final refresher = build(
        FakeTokenStore(),
        FakeAdapter((o) async => FakeResponse(entry.key)),
      );
      expect(await refresher.refresh(), entry.value, reason: '${entry.key}');
    }
  });

  test('resposta sem access_token não apaga a sessão atual', () async {
    final store = FakeTokenStore();
    final refresher = build(
      store,
      FakeAdapter((o) async => const FakeResponse(200, {'nope': true})),
    );

    expect(await refresher.refresh(), RefreshOutcome.failed);
    expect(store.access, 'access-1');
    expect(store.events, isEmpty);
  });
}
