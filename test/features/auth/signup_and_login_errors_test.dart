import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/network/api_exception.dart';
import 'package:ground_guard_app/core/network/token_refresher.dart';
import 'package:ground_guard_app/features/auth/data/datasource/auth_remote_datasource.dart';
import 'package:ground_guard_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:mocktail/mocktail.dart';

import '../../core/network/fakes.dart';

class _MockAuthDataSource extends Mock implements AuthRemoteDataSource {}

DioException _response(int status, [Object? data]) {
  final options = RequestOptions(path: '/users');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: options, statusCode: status, data: data),
  );
}

void main() {
  late _MockAuthDataSource ds;
  late AuthRepositoryImpl repository;

  setUp(() {
    ds = _MockAuthDataSource();
    final store = FakeTokenStore();
    repository = AuthRepositoryImpl(
      ds,
      store: store,
      refresher: TokenRefresher(
        Dio(BaseOptions(baseUrl: 'http://api.test')),
        store: store,
      ),
    );
  });

  Future<void> register() => repository.register(
    username: 'ana',
    fullName: 'Ana',
    email: 'ana@example.com',
    password: 'senha-forte-1',
  );

  test('cadastro com 201 termina sem erro, exista ou não a conta', () async {
    when(() => ds.register(any())).thenAnswer((_) async {});
    await expectLater(register(), completes);
  });

  test('nome de usuário em uso tem mensagem própria', () async {
    when(() => ds.register(any())).thenThrow(
      _response(409, {'error': 'username taken', 'code': 'username_taken'}),
    );

    await expectLater(
      register(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Este nome de usuário já está em uso.',
        ),
      ),
    );
  });

  test('outros 409 não são confundidos com nome em uso', () async {
    when(
      () => ds.register(any()),
    ).thenThrow(_response(409, {'error': 'conflito'}));

    await expectLater(
      register(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          isNot(contains('nome de usuário')),
        ),
      ),
    );
  });
}
