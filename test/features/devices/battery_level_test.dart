import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/websocket/websocket_message.dart';
import 'package:ground_guard_app/features/devices/data/models/device_model.dart';

void main() {
  test('device reads battery_level', () {
    final d = DeviceModel.fromJson({'uuid': 'x', 'battery_level': 42});
    expect(d.batteryLevel, 42);
    expect(DeviceModel.fromJson({'uuid': 'x'}).batteryLevel, isNull);
  });

  test('telemetry message carries the battery', () {
    final m = WebSocketMessage.fromJson({
      'type': 'device_telemetry',
      'device_uid': 'AABB',
      'battery': 17,
    });
    expect(m.battery, 17);
  });
}
