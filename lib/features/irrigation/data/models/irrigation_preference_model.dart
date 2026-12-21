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

  /// Automatic mode skips a run when rain is forecast for the zone.
  final bool skipWhenRain;

  /// Hours ("HH:MM") automatic irrigation may run in; null means any time.
  final String? startHour;
  final String? endHour;

  /// What automatic mode is doing, as reported by the server (read-only).
  final DateTime? drySince;
  final DateTime? lastAutoRunAt;
  final int autoRunsToday;

  /// What is planted (keys from the crop profiles); all null until chosen.
  final String? crop;
  final String? cropPhase;
  final String? soilType;

  bool get hasHourWindow =>
      startHour != null && endHour != null && startHour != endHour;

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
    this.skipWhenRain = true,
    this.startHour,
    this.endHour,
    this.drySince,
    this.lastAutoRunAt,
    this.autoRunsToday = 0,
    this.crop,
    this.cropPhase,
    this.soilType,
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
      skipWhenRain: json['skip_when_rain'] ?? true,
      startHour: json['start_hour'],
      endHour: json['end_hour'],
      drySince: _date(json['dry_since']),
      lastAutoRunAt: _date(json['last_auto_run_at']),
      autoRunsToday: json['auto_runs_today'] ?? 0,
      crop: json['crop'],
      cropPhase: json['crop_phase'],
      soilType: json['soil_type'],
    );
  }

  static DateTime? _date(dynamic value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;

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
      'skip_when_rain': skipWhenRain,
      'start_hour': startHour,
      'end_hour': endHour,
      // Read-only on the server; kept so a local edit doesn't lose them.
      'dry_since': drySince?.toUtc().toIso8601String(),
      'last_auto_run_at': lastAutoRunAt?.toUtc().toIso8601String(),
      'auto_runs_today': autoRunsToday,
      'crop': crop,
      'crop_phase': cropPhase,
      'soil_type': soilType,
    };
  }
}
