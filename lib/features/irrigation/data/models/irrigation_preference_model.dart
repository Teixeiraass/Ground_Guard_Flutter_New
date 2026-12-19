class IrrigationPreferenceModel {
  final String uuid;
  final int deviceId;
  final bool enabled;
  final String irrigationMode;
  final int moistureThreshold;
  final int dryTimeMinutes;
  final int irrigationDurationSeconds;
  final int maxIrrigationsPerDay;

  /// Flow of the zone's valve in litres per minute, used to estimate water
  /// use; null until the user sets it.
  final double? flowRateLpm;

  IrrigationPreferenceModel({
    required this.uuid,
    required this.deviceId,
    required this.enabled,
    required this.irrigationMode,
    required this.moistureThreshold,
    required this.dryTimeMinutes,
    required this.irrigationDurationSeconds,
    required this.maxIrrigationsPerDay,
    this.flowRateLpm,
  });

  factory IrrigationPreferenceModel.fromJson(Map<String, dynamic> json) {
    return IrrigationPreferenceModel(
      uuid: json['uuid'] ?? '',
      deviceId: json['device_id'] ?? 0,
      enabled: json['enabled'] ?? false,
      irrigationMode: json['irrigation_mode'] ?? '',
      moistureThreshold: json['moisture_threshold'] ?? 0,
      dryTimeMinutes: json['dry_time_minutes'] ?? 0,
      irrigationDurationSeconds: json['irrigation_duration_seconds'] ?? 0,
      maxIrrigationsPerDay: json['max_irrigations_per_day'] ?? 0,
      flowRateLpm: (json['flow_rate_lpm'] as num?)?.toDouble(),
    );
  }

  /// A zone with nothing saved yet starts from the server's defaults. All
  /// zeros were refused by the API (every field must be at least 1), so the
  /// first save always failed.
  factory IrrigationPreferenceModel.empty() {
    return IrrigationPreferenceModel(
      uuid: '',
      deviceId: 0,
      enabled: false,
      irrigationMode: 'MANUAL',
      moistureThreshold: 30,
      dryTimeMinutes: 10,
      irrigationDurationSeconds: 10 * 60,
      maxIrrigationsPerDay: 4,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uuid': uuid,
      'device_id': deviceId,
      'enabled': enabled,
      'irrigation_mode': irrigationMode,
      'moisture_threshold': moistureThreshold,
      'dry_time_minutes': dryTimeMinutes,
      'irrigation_duration_seconds': irrigationDurationSeconds,
      'max_irrigations_per_day': maxIrrigationsPerDay,
      if (flowRateLpm != null) 'flow_rate_lpm': flowRateLpm,
    };
  }
}
