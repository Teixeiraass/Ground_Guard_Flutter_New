import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/util/path_segments.dart';
import 'package:ground_guard_app/core/websocket/websocket_provider.dart';
import 'package:ground_guard_app/features/controllers/data/datasources/controllers_remote_datasource.dart';
import 'package:ground_guard_app/features/controllers/domain/repositories/controllers_repository.dart';
import 'package:ground_guard_app/features/controllers/presentation/providers/controllers_provider.dart';
import 'package:ground_guard_app/features/devices/data/models/device_model.dart';
import 'package:ground_guard_app/features/devices/domain/repositories/devices_repository.dart';
import 'package:ground_guard_app/features/devices/presentation/providers/devices_provider.dart';
import 'package:ground_guard_app/features/irrigation/data/models/irrigation_command_model.dart';
import 'package:ground_guard_app/features/irrigation/domain/repositories/irrigation_repository.dart';
import 'package:ground_guard_app/features/irrigation/presentation/providers/irrigation_provider.dart';

class _Controllers implements ControllersRepository {
  final unlinked = <String>[];
  // Throwing keeps fetchControllers away from auth state, which needs
  // platform storage that isn't available in unit tests.
  @override
  Future<Never> getControllers() async => throw Exception('offline');
  @override
  Future<void> unlinkController(String uuid) async => unlinked.add(uuid);
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Devices implements DevicesRepository {
  _Devices(this.list);
  final List<DeviceModel> list;
  String? askedFor;
  @override
  Future<List<DeviceModel>> getDevicesList({String? controllerUuid}) async {
    askedFor = controllerUuid;
    return list;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Irrigation implements IrrigationRepository {
  _Irrigation({this.failFor = const {}});
  final Set<String> failFor;
  final sent = <String>[];
  @override
  Future<IrrigationCommandModel> sendCommand(
    String deviceUuid,
    String action,
  ) async {
    if (failFor.contains(deviceUuid)) throw Exception('rejected');
    sent.add('$deviceUuid:$action');
    return IrrigationCommandModel.fromJson({
      'command_id': 'c-$deviceUuid',
      'status': 'PENDING',
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

DeviceModel _device(String uuid, {required bool online}) => DeviceModel(
  uuid: uuid,
  deviceUid: uuid.toUpperCase(),
  name: 'Sensor $uuid',
  firmwareVersion: '1.0.0',
  status: 'ATIVO',
  isOnline: online,
);

void main() {
  late _Controllers controllers;
  late _Irrigation irrigation;

  ProviderContainer container(
    List<DeviceModel> devices, {
    Set<String> failFor = const {},
  }) {
    controllers = _Controllers();
    irrigation = _Irrigation(failFor: failFor);
    final c = ProviderContainer(
      overrides: [
        controllersRepositoryProvider.overrideWithValue(controllers),
        devicesRepositoryProvider.overrideWithValue(_Devices(devices)),
        irrigationRepositoryProvider.overrideWithValue(irrigation),
        webSocketMessagesProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  group('toggleIrrigation da controladora', () {
    test('START vai só para os sensores online', () async {
      final c = container([
        _device('a', online: true),
        _device('b', online: false),
        _device('c', online: true),
      ]);

      final zones = await c
          .read(controllersProvider.notifier)
          .toggleIrrigation('ctrl', true);

      expect(zones, 2);
      expect(irrigation.sent, ['a:START', 'c:START']);
    });

    test('STOP vai para todos, inclusive offline', () async {
      final c = container([
        _device('a', online: true),
        _device('b', online: false),
      ]);

      final zones = await c
          .read(controllersProvider.notifier)
          .toggleIrrigation('ctrl', false);

      expect(zones, 2);
      expect(irrigation.sent, ['a:STOP', 'b:STOP']);
    });

    test('sem sensores online, START falha com mensagem clara', () async {
      final c = container([_device('a', online: false)]);

      expect(
        () =>
            c.read(controllersProvider.notifier).toggleIrrigation('ctrl', true),
        throwsA(
          predicate((e) => e.toString().contains('Nenhum sensor online')),
        ),
      );
    });

    test('controladora sem sensores avisa isso', () async {
      final c = container(const []);

      expect(
        () => c
            .read(controllersProvider.notifier)
            .toggleIrrigation('ctrl', false),
        throwsA(
          predicate((e) => e.toString().contains('ainda não tem sensores')),
        ),
      );
    });

    test('falha parcial conta só as zonas que aceitaram', () async {
      final c = container(
        [_device('a', online: true), _device('b', online: true)],
        failFor: {'a'},
      );

      final zones = await c
          .read(controllersProvider.notifier)
          .toggleIrrigation('ctrl', true);

      expect(zones, 1);
      expect(irrigation.sent, ['b:START']);
    });

    test('se todas recusarem, lança erro', () async {
      final c = container([_device('a', online: true)], failFor: {'a'});

      expect(
        () =>
            c.read(controllersProvider.notifier).toggleIrrigation('ctrl', true),
        throwsA(predicate((e) => e.toString().contains('Não foi possível'))),
      );
    });
  });

  test('unlinkController chama a API e limpa a seleção', () async {
    final c = container(const []);
    c.read(controllersProvider);

    await c.read(controllersProvider.notifier).unlinkController('ctrl');

    expect(controllers.unlinked, ['ctrl']);
    expect(c.read(selectedControllerProvider), isNull);
  });

  test(
    'firmware antigo (sem claim_token) é recusado antes de chamar a API',
    () {
      final c = container(const []);

      expect(
        () => c
            .read(controllersProvider.notifier)
            .registerAndClaimBleController(
              deviceUid: '246F28F074DC',
              name: 'x',
              firmwareVersion: '1.0.0',
              firmwareBuild: '1',
              mqttPassword: 'mqtt-secret-0123456789abcdefgh',
            ),
        throwsA(predicate((e) => e.toString().contains('firmware'))),
      );
    },
  );

  group('rotas da controladora no datasource', () {
    late List<RequestOptions> requests;
    late ControllersRemoteDataSourceImpl ds;

    setUp(() {
      requests = [];
      final dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/v1'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              requests.add(o);
              h.resolve(
                Response(
                  requestOptions: o,
                  statusCode: 200,
                  data: <String, dynamic>{},
                ),
              );
            },
          ),
        );
      ds = ControllersRemoteDataSourceImpl(dio);
    });

    test('renomear usa PUT /controller-devices/name/:uuid', () async {
      await ds.updateControllerName('u1', 'Horta');
      expect(requests.single.method, 'PUT');
      expect(requests.single.path, '/controller-devices/name/u1');
      expect(requests.single.data, {'name': 'Horta'});
    });

    test('remover usa PUT /controller-devices/unlink/:uuid', () async {
      await ds.unlinkController('u1');
      expect(requests.single.method, 'PUT');
      expect(requests.single.path, '/controller-devices/unlink/u1');
    });

    test('claim manda mqtt_password e claim_token', () async {
      await ds.claimController(
        '246f28f074dc',
        mqttPassword: 'mqtt-secret-0123456789abcdefgh',
        claimToken: 'claim-token-0123456789abcdefg',
      );
      expect(requests.single.method, 'PUT');
      expect(requests.single.path, '/controller-devices/claim/246F28F074DC');
      expect(requests.single.data, {
        'mqtt_password': 'mqtt-secret-0123456789abcdefgh',
        'claim_token': 'claim-token-0123456789abcdefg',
      });
    });

    test('device_uid forjado pelo periférico nunca vira requisição', () async {
      await expectLater(
        ds.claimController(
          '../../users/me',
          mqttPassword: 'mqtt-secret-0123456789abcdefgh',
          claimToken: 'claim-token-0123456789abcdefg',
        ),
        throwsA(isA<InvalidPathValueException>()),
      );
      await expectLater(
        ds.triggerPairing('ABC/../x'),
        throwsA(isA<InvalidPathValueException>()),
      );
      expect(requests, isEmpty);
    });
  });
}
