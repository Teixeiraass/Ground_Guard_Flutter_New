import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/demo/demo_backend.dart';
import 'package:ground_guard_app/core/demo/demo_interceptor.dart';
import 'package:ground_guard_app/core/websocket/websocket_message.dart';
import 'package:ground_guard_app/features/alerts/data/models/notification_model.dart';
import 'package:ground_guard_app/features/controllers/data/models/controller_device_model.dart';
import 'package:ground_guard_app/features/dashboard/data/models/statistics_model.dart';
import 'package:ground_guard_app/features/device_groups/data/models/device_group_statistics_model.dart';
import 'package:ground_guard_app/features/devices/data/models/device_model.dart';
import 'package:ground_guard_app/features/irrigation/data/models/irrigation_preference_model.dart';
import 'package:ground_guard_app/features/schedule/data/models/schedule_model.dart';
import 'package:ground_guard_app/features/soil_health/data/soil_health_model.dart';
import 'package:ground_guard_app/features/user/data/models/user_model.dart';

Map<String, dynamic> _map(dynamic v) => Map<String, dynamic>.from(v as Map);

void main() {
  late DemoBackend backend;

  setUp(() => backend = DemoMode.start());
  tearDown(DemoMode.stop);

  test('every screen reads its demo data with the real models', () {
    final user = UserModel.fromJson(
      _map(backend.handle('GET', '/users/me').data),
    );
    expect(user.email, isNotEmpty);

    final controllers =
        backend.handle('GET', '/controller-devices').data as List;
    expect(
      ControllerDeviceModel.fromJson(_map(controllers.first)).uuid,
      demoControllerUuid,
    );

    final devices = (backend.handle('GET', '/devices').data as List)
        .map((d) => DeviceModel.fromJson(_map(d)))
        .toList();
    expect(devices, hasLength(4));
    expect(devices.where((d) => !d.isOnline), hasLength(1));
    expect(devices.any((d) => (d.batteryLevel ?? 100) < 20), isTrue);

    final stats = StatisticsModel.fromJson(
      _map(
        backend.handle('GET', '/statistics', query: {'period': 'week'}).data,
      ),
    );
    expect(stats.waterConsumption.points, hasLength(7));
    expect(stats.irrigationHistory, isNotEmpty);

    DeviceGroupStatisticsModel.fromJson(
      _map(
        backend.handle('GET', '/device-groups/$demoGroupUuid/statistics').data,
      ),
    );

    final health = SoilHealthModel.fromJson(
      _map(backend.handle('GET', '/statistics/soil-health').data),
    );
    expect(health.summary.total, 4);

    final schedules =
        (backend.handle('GET', '/irrigation/schedules').data as List)
            .map((s) => ScheduleModel.fromJson(_map(s)))
            .toList();
    expect(schedules.every((s) => s.deviceUuid.isNotEmpty), isTrue);

    final notes = backend.handle('GET', '/notifications').data as List;
    expect(NotificationModel.fromJson(_map(notes.first)).title, isNotEmpty);

    final pref = IrrigationPreferenceModel.fromJson(
      _map(
        backend
            .handle(
              'GET',
              '/irrigation_preference/device/${devices.first.uuid}',
            )
            .data,
      ),
    );
    expect(pref.irrigationMode, 'INTELIGENTE');
    expect(pref.crop, 'alface');
  });

  test(
    'starting an irrigation turns the zone on and pushes the update',
    () async {
      final zone = DeviceModel.fromJson(
        _map((backend.handle('GET', '/devices').data as List)[1]),
      );
      final event = backend.events
          .map(WebSocketMessage.fromJson)
          .firstWhere((m) => m.type == 'device_state');

      final reply = backend.handle(
        'POST',
        '/irrigation/commands',
        body: {'device_id': zone.uuid, 'action': 'START'},
      );
      expect(reply.statusCode, 201);

      final state = await event.timeout(const Duration(seconds: 3));
      expect(state.deviceUid, zone.deviceUid);
      expect(state.isIrrigating, isTrue);

      final command = backend
          .handle('GET', '/irrigation/command/${reply.data['uuid']}')
          .data;
      expect(command['status'], 'SUCCESS');
    },
  );

  test('an offline zone refuses commands like the API', () {
    final offline = (backend.handle('GET', '/devices').data as List)
        .map((d) => DeviceModel.fromJson(_map(d)))
        .firstWhere((d) => !d.isOnline);
    final reply = backend.handle(
      'POST',
      '/irrigation/commands',
      body: {'device_id': offline.uuid, 'action': 'START'},
    );
    expect(reply.statusCode, 409);
    expect(reply.data['code'], 'device_offline');
  });

  test('preference edits are kept for the session', () {
    final uuid = (backend.handle('GET', '/devices').data as List)[2]['uuid'];
    final pref = _map(
      backend.handle('GET', '/irrigation_preference/device/$uuid').data,
    );
    backend.handle(
      'PUT',
      '/irrigation_preference/${pref['uuid']}',
      body: {'moisture_threshold': 60, 'skip_when_rain': false},
    );
    final again = IrrigationPreferenceModel.fromJson(
      _map(backend.handle('GET', '/irrigation_preference/device/$uuid').data),
    );
    expect(again.moistureThreshold, 60);
    expect(again.skipWhenRain, isFalse);
  });

  test('the interceptor answers requests without the network', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://unreachable.invalid'))
      ..interceptors.add(DemoInterceptor());

    final response = await dio.get('/devices');
    expect(response.data, isA<List>());

    expect(
      () => dio.post(
        '/irrigation/commands',
        data: {'device_id': 'nope', 'action': 'START'},
      ),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          404,
        ),
      ),
    );
  });

  test('outside demo mode requests go to the network', () {
    DemoMode.stop();
    expect(DemoMode.active, isFalse);
  });
}
