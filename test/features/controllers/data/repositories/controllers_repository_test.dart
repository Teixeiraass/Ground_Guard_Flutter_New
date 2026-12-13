import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ground_guard_app/features/controllers/data/datasources/controllers_remote_datasource.dart';
import 'package:ground_guard_app/features/controllers/data/repositories/controllers_repository_impl.dart';

class MockControllersRemoteDataSource extends Mock
    implements ControllersRemoteDataSource {}

const tMqtt = 'mqtt-secret-0123456789abcdefgh';
const tClaim = 'claim-token-0123456789abcdefg';

void main() {
  late MockControllersRemoteDataSource mockDataSource;
  late ControllersRepositoryImpl repository;

  setUp(() {
    mockDataSource = MockControllersRemoteDataSource();
    repository = ControllersRepositoryImpl(
      mockDataSource,
      claimRetryDelay: Duration.zero,
    );
  });

  group('ControllersRepositoryImpl - Register & Claim BLE', () {
    test(
      'registerBleController deve chamar o datasource e retornar o modelo',
      () async {
        final mockResponse = {
          'id': 'c4d3d55f-7a7a-400f-9b51-007933470487',
          'device_uid': 'AABBCCDDEEFF',
          'name': 'ground_guard_AABBCCDDEEFF',
          'firmware_version': '1.0.0',
          'status': 'ativo',
        };

        when(
          () => mockDataSource.registerBleController(
            deviceUid: 'AABBCCDDEEFF',
            name: 'ground_guard_AABBCCDDEEFF',
            firmwareVersion: '1.0.0',
            firmwareBuild: '1',
          ),
        ).thenAnswer((_) async => mockResponse);

        final result = await repository.registerBleController(
          deviceUid: 'AABBCCDDEEFF',
          name: 'ground_guard_AABBCCDDEEFF',
          firmwareVersion: '1.0.0',
          firmwareBuild: '1',
        );

        expect(result.uuid, 'c4d3d55f-7a7a-400f-9b51-007933470487');
        expect(result.hardwareUid, 'AABBCCDDEEFF');
        expect(result.name, 'ground_guard_AABBCCDDEEFF');
        verify(
          () => mockDataSource.registerBleController(
            deviceUid: 'AABBCCDDEEFF',
            name: 'ground_guard_AABBCCDDEEFF',
            firmwareVersion: '1.0.0',
            firmwareBuild: '1',
          ),
        ).called(1);
      },
    );

    test(
      'claimController deve chamar o endpoint claim e retornar a controladora vinculada',
      () async {
        final mockResponse = {
          'id': 'c4d3d55f-7a7a-400f-9b51-007933470487',
          'device_uid': 'AABBCCDDEEFF',
          'name': 'ground_guard_AABBCCDDEEFF',
          'status': 'ativo',
        };

        when(
          () => mockDataSource.claimController(
            'AABBCCDDEEFF',
            mqttPassword: tMqtt,
            claimToken: tClaim,
          ),
        ).thenAnswer((_) async => mockResponse);

        final result = await repository.claimController(
          'AABBCCDDEEFF',
          mqttPassword: tMqtt,
          claimToken: tClaim,
        );

        expect(result.uuid, 'c4d3d55f-7a7a-400f-9b51-007933470487');
        verify(
          () => mockDataSource.claimController(
            'AABBCCDDEEFF',
            mqttPassword: tMqtt,
            claimToken: tClaim,
          ),
        ).called(1);
      },
    );

    test(
      'claimController deve tratar erro 409 quando a controladora já estiver vinculada a outro usuário',
      () async {
        final dioException = DioException(
          requestOptions: RequestOptions(
            path: '/controller-devices/claim/AABBCCDDEEFF',
          ),
          response: Response(
            requestOptions: RequestOptions(
              path: '/controller-devices/claim/AABBCCDDEEFF',
            ),
            statusCode: 409,
          ),
        );

        when(
          () => mockDataSource.claimController(
            'AABBCCDDEEFF',
            mqttPassword: tMqtt,
            claimToken: tClaim,
          ),
        ).thenThrow(dioException);

        expect(
          () => repository.claimController(
            'AABBCCDDEEFF',
            mqttPassword: tMqtt,
            claimToken: tClaim,
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('Controladora já vinculada a outro usuário'),
            ),
          ),
        );
      },
    );
  });

  group('claimController - prova de posse', () {
    DioException claimError(int status, [String? code]) {
      final options = RequestOptions(path: '/controller-devices/claim/X');
      return DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: status,
          data: code == null ? null : {'error': 'x', 'code': code},
        ),
      );
    }

    final ok = {
      'id': 'c4d3d55f-7a7a-400f-9b51-007933470487',
      'device_uid': 'AABBCCDDEEFF',
      'name': 'n',
      'status': 'ativo',
    };

    Future<Map<String, dynamic>> call() => mockDataSource.claimController(
      'AABBCCDDEEFF',
      mqttPassword: tMqtt,
      claimToken: tClaim,
    );

    test(
      'claim_not_ready é repetido até a controladora se registrar',
      () async {
        var calls = 0;
        when(call).thenAnswer((_) async {
          calls++;
          if (calls < 3) throw claimError(409, 'claim_not_ready');
          return ok;
        });

        final result = await repository.claimController(
          'AABBCCDDEEFF',
          mqttPassword: tMqtt,
          claimToken: tClaim,
        );

        expect(result.uuid, ok['id']);
        expect(calls, 3);
      },
    );

    test('desiste depois de 6 novas tentativas', () async {
      var calls = 0;
      when(call).thenAnswer((_) async {
        calls++;
        throw claimError(409, 'claim_not_ready');
      });

      await expectLater(
        repository.claimController(
          'AABBCCDDEEFF',
          mqttPassword: tMqtt,
          claimToken: tClaim,
        ),
        throwsA(
          predicate((e) => e.toString().contains('ainda não se conectou')),
        ),
      );
      expect(calls, 1 + ControllersRepositoryImpl.claimNotReadyRetries);
    });

    test('claim_token_invalid não é repetido e pede novo pareamento', () async {
      var calls = 0;
      when(call).thenAnswer((_) async {
        calls++;
        throw claimError(403, 'claim_token_invalid');
      });

      await expectLater(
        repository.claimController(
          'AABBCCDDEEFF',
          mqttPassword: tMqtt,
          claimToken: tClaim,
        ),
        throwsA(
          predicate(
            (e) => e.toString().contains('comprovar a posse da controladora'),
          ),
        ),
      );
      expect(calls, 1);
    });

    test('409 de outro dono não é repetido', () async {
      var calls = 0;
      when(call).thenAnswer((_) async {
        calls++;
        throw claimError(409);
      });

      await expectLater(
        repository.claimController(
          'AABBCCDDEEFF',
          mqttPassword: tMqtt,
          claimToken: tClaim,
        ),
        throwsA(predicate((e) => e.toString().contains('outro usuário'))),
      );
      expect(calls, 1);
    });
  });
}
