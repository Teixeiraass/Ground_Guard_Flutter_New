import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../devices/data/models/device_model.dart';
import '../../devices/presentation/providers/devices_provider.dart';
import 'providers/irrigation_provider.dart';

/// Starts or stops irrigation on one sensor zone and tells the user how it
/// went. The device list is refreshed so the switch reflects the real state
/// (the controller also pushes it over the websocket).
Future<void> toggleDeviceIrrigation(
  BuildContext context,
  WidgetRef ref,
  DeviceModel device,
  bool start,
) async {
  final messenger = ScaffoldMessenger.of(context);
  if (start && !device.isOnline) {
    messenger.showSnackBar(
      SnackBar(content: Text('"${device.name}" está offline.')),
    );
    return;
  }
  try {
    await ref
        .read(irrigationRepositoryProvider)
        .sendCommand(device.uuid, start ? 'START' : 'STOP');
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          start
              ? 'Irrigando "${device.name}".'
              : 'Irrigação de "${device.name}" parada.',
        ),
      ),
    );
    await ref.read(devicesProvider.notifier).fetchDevices();
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: Colors.red,
      ),
    );
  }
}
