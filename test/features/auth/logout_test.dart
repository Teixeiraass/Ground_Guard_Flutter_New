import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/network/token_refresher.dart';
import 'package:ground_guard_app/features/auth/data/datasource/auth_remote_datasource.dart';
import 'package:ground_guard_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:mocktail/mocktail.dart';

import '../../core/network/fakes.dart';

class _MockAuthDataSource extends Mock implements AuthRemoteDataSource {}

DioException _status(int status) {
  final options = RequestOptions(path: '/users/logout');
  return DioException(
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: status),
  );
}

void main() {
  late _MockAuthDataSource ds;
  late FakeTokenStore store;
  late FakeAdapter auth;
  late AuthRepositoryImpl repository;

  setUp(() {
    ds = _MockAuthDataSource();
    store = FakeTokenStore();
    auth = FakeAdapter(
      (o) async => const FakeResponse(200, {
        'access_token': 'access-2',
        'refresh_token': 'refresh-2',
        'session_id': 'session-2',
      }),
    );
    repository = AuthRepositoryImpl(
      ds,
      store: store,
      refresher: TokenRefresher(
        Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = auth,
        store: store,
      ),
    );
  });

  test('avisa o servidor ANTES de apagar os tokens', () async {
    when(() => ds.logout(any())).thenAnswer((_) async {
      // The revoke needs the tokens: they must still be there.
      expect(store.access, 'access-1');
      store.events.add('server-logout');
    });

    await repository.logout();

    verify(() => ds.logout('session-1')).called(1);
    expect(store.events, ['server-logout', 'clear']);
    expect(store.access, isNull);
    expect(store.refresh, isNull);
  });

  test('sem internet, ainda apaga os tokens locais', () async {
    when(() => ds.logout(any())).thenThrow(
      DioException(
        requestOptions: RequestOptions(path: '/users/logout'),
        type: DioExceptionType.connectionError,
      ),
    );

    await repository.logout();

    expect(store.events, ['clear']);
  });

  test('access token expirado: renova e revoga a sessão nova', () async {
    var calls = 0;
    when(() => ds.logout(any())).thenAnswer((_) async {
      calls++;
      if (calls == 1) throw _status(401);
    });

    await repository.logout();

    verifyInOrder([() => ds.logout('session-1'), () => ds.logout('session-2')]);
    expect(auth.count('/tokens/refresh'), 1);
    expect(store.events, ['save', 'clear']);
  });

  test('refresh recusado: desiste do servidor e limpa local', () async {
    auth = FakeAdapter((o) async => const FakeResponse(401));
    repository = AuthRepositoryImpl(
      ds,
      store: store,
      refresher: TokenRefresher(
        Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = auth,
        store: store,
      ),
    );
    when(() => ds.logout(any())).thenThrow(_status(401));

    await repository.logout();

    verify(() => ds.logout('session-1')).called(1);
    expect(store.events, ['clear']);
  });

  test('sem sessão guardada, só limpa', () async {
    store.session = null;

    await repository.logout();

    verifyNever(() => ds.logout(any()));
    expect(store.events, ['clear']);
  });
}
