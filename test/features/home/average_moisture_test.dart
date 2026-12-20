import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/devices/data/models/device_model.dart';
import 'package:ground_guard_app/features/home/presentation/pages/home_page.dart';

DeviceModel _device(String id, {bool online = true, int? moisture}) =>
    DeviceModel(
      uuid: id,
      deviceUid: id,
      name: id,
      firmwareVersion: '1.0.0',
      status: 'ativo',
      isOnline: online,
      soilMoisture: moisture,
    );

void main() {
  test('averages only online sensors with a reading', () {
    final devices = [
      _device('a', moisture: 40),
      _device('b', moisture: 61),
      _device('c', online: false, moisture: 5),
      _device('d'),
    ];
    expect(averageMoisture(devices), 51);
  });

  test('is null when no sensor has a reading', () {
    expect(
      averageMoisture([_device('a', online: false, moisture: 30)]),
      isNull,
    );
    expect(averageMoisture([]), isNull);
  });
}
