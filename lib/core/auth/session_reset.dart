import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/alerts/presentation/providers/notification_preferences_provider.dart';
import '../../features/alerts/presentation/providers/notifications_provider.dart';
import '../../features/controllers/presentation/providers/controllers_provider.dart';
import '../../features/dashboard/presentation/providers/statistics_provider.dart';
import '../../features/device_groups/presentation/providers/device_groups_provider.dart';
import '../../features/devices/presentation/providers/all_devices_provider.dart';
import '../../features/devices/presentation/providers/devices_provider.dart';
import '../../features/firmware/presentation/firmware_provider.dart';
import '../../features/irrigation/presentation/providers/irrigation_provider.dart';
import '../../features/schedule/presentation/providers/schedule_provider.dart';
import '../../features/soil_health/presentation/soil_health_provider.dart';
import '../../features/support/presentation/providers/support_provider.dart';
import '../../features/user/presentation/providers/user_provider.dart';
import '../../features/weather/presentation/providers/weather_provider.dart';

/// Every provider that holds data belonging to the logged-in user.
///
/// A provider that caches anything fetched with the user's token MUST be
/// listed here: this is the single place both logout paths (manual and
/// forced) use, so the next person to log in on this phone never sees the
/// previous account's data.
final List<ProviderOrFamily> userScopedProviders = [
  // Account
  userProvider,
  userImageVersionProvider,
  // Controllers and sensors
  controllersProvider,
  selectedControllerProvider,
  devicesProvider,
  allDevicesProvider,
  deviceGroupsProvider,
  deviceGroupDetailProvider,
  deviceGroupStatisticsProvider,
  controllerFirmwareProvider,
  latestFirmwareVersionProvider,
  // Irrigation
  scheduleProvider,
  irrigationHistoryFiltersProvider,
  irrigationHistoryProvider,
  irrigationControllerProvider,
  irrigationPreferenceProvider,
  // Dashboard
  statisticsFiltersProvider,
  statisticsProvider,
  soilHealthProvider,
  weatherProvider,
  rainForecastProvider,
  // Alerts
  notificationsProvider,
  notificationPreferencesProvider,
  // Support
  supportChatProvider,
  termsStatusProvider,
];

void resetUserState(Ref ref) {
  // Through the container on purpose: it only touches providers that already
  // exist. `ref.invalidate` asserts on dependencies in debug builds, which
  // would instantiate every provider here (and fire their fetches) just to
  // throw them away.
  final container = ref.container;
  for (final provider in userScopedProviders) {
    container.invalidate(provider);
  }
}
