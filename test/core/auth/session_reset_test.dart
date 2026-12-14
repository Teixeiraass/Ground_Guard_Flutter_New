import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/auth/session_reset.dart';
import 'package:ground_guard_app/features/alerts/presentation/providers/notification_preferences_provider.dart';
import 'package:ground_guard_app/features/alerts/presentation/providers/notifications_provider.dart';
import 'package:ground_guard_app/features/controllers/data/models/controller_device_model.dart';
import 'package:ground_guard_app/features/controllers/presentation/providers/controllers_provider.dart';
import 'package:ground_guard_app/features/dashboard/presentation/providers/statistics_provider.dart';
import 'package:ground_guard_app/features/device_groups/presentation/providers/device_groups_provider.dart';
import 'package:ground_guard_app/features/irrigation/presentation/providers/irrigation_provider.dart';
import 'package:ground_guard_app/features/schedule/presentation/providers/schedule_provider.dart';
import 'package:ground_guard_app/features/soil_health/presentation/soil_health_provider.dart';
import 'package:ground_guard_app/features/support/presentation/providers/support_provider.dart';

final _resetter = Provider<void Function()>(
  (ref) =>
      () => resetUserState(ref),
);

void main() {
  test('cobre os providers que guardam dados do usuário', () {
    // The ones the audit found surviving a logout, plus the newer ones.
    expect(
      userScopedProviders,
      containsAll(<ProviderOrFamily>[
        notificationsProvider,
        notificationPreferencesProvider,
        scheduleProvider,
        deviceGroupsProvider,
        deviceGroupDetailProvider,
        deviceGroupStatisticsProvider,
        statisticsProvider,
        soilHealthProvider,
        supportChatProvider,
        termsStatusProvider,
        irrigationHistoryProvider,
        controllersProvider,
        selectedControllerProvider,
      ]),
    );
  });

  test('resetUserState apaga o estado da conta anterior', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    container
        .read(selectedControllerProvider.notifier)
        .state = ControllerDeviceModel(
      uuid: 'u1',
      hardwareUid: '246F28F074DC',
      name: 'Jardim do usuário A',
      firmwareVersion: '1.0.0',
      status: 'ONLINE',
    );
    container.read(irrigationHistoryFiltersProvider.notifier).state =
        HistoryFilters(deviceUuid: 'sensor-do-usuario-a');

    container.read(_resetter)();

    expect(container.read(selectedControllerProvider), isNull);
    expect(container.read(irrigationHistoryFiltersProvider).deviceUuid, isNull);
  });
}
