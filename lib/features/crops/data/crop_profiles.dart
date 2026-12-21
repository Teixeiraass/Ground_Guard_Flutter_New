import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

class CropPhase {
  final String key;
  final String name;
  final String? notes;

  const CropPhase({required this.key, required this.name, this.notes});

  factory CropPhase.fromJson(Map<String, dynamic> json) => CropPhase(
    key: json['key'] ?? '',
    name: json['name'] ?? '',
    notes: json['notes'],
  );
}

class Crop {
  final String key;
  final String name;
  final List<CropPhase> phases;

  const Crop({required this.key, required this.name, required this.phases});

  factory Crop.fromJson(Map<String, dynamic> json) => Crop(
    key: json['key'] ?? '',
    name: json['name'] ?? '',
    phases: ((json['phases'] as List?) ?? [])
        .map((p) => CropPhase.fromJson(p as Map<String, dynamic>))
        .toList(),
  );
}

class SoilType {
  final String key;
  final String name;

  const SoilType({required this.key, required this.name});

  factory SoilType.fromJson(Map<String, dynamic> json) =>
      SoilType(key: json['key'] ?? '', name: json['name'] ?? '');
}

class CropCatalog {
  final List<Crop> crops;
  final List<SoilType> soils;

  const CropCatalog({required this.crops, required this.soils});

  factory CropCatalog.fromJson(Map<String, dynamic> json) => CropCatalog(
    crops: ((json['crops'] as List?) ?? [])
        .map((c) => Crop.fromJson(c as Map<String, dynamic>))
        .toList(),
    soils: ((json['soils'] as List?) ?? [])
        .map((s) => SoilType.fromJson(s as Map<String, dynamic>))
        .toList(),
  );

  Crop? crop(String? key) {
    for (final c in crops) {
      if (c.key == key) return c;
    }
    return null;
  }

  /// "Tomate · Floração e frutificação" for what a zone has saved.
  String? describe(String? cropKey, String? phaseKey) {
    final c = crop(cropKey);
    if (c == null) return null;
    final phase = c.phases.where((p) => p.key == phaseKey);
    return phase.isEmpty ? c.name : '${c.name} · ${phase.first.name}';
  }
}

/// Settings the server suggests for a crop, phase and soil.
class CropSuggestion {
  final String crop;
  final String phase;
  final String soil;
  final int moistureThreshold;
  final int dryTimeMinutes;
  final int irrigationDurationSeconds;
  final int maxIrrigationsPerDay;
  final String? notes;

  const CropSuggestion({
    required this.crop,
    required this.phase,
    required this.soil,
    required this.moistureThreshold,
    required this.dryTimeMinutes,
    required this.irrigationDurationSeconds,
    required this.maxIrrigationsPerDay,
    this.notes,
  });

  factory CropSuggestion.fromJson(Map<String, dynamic> json) => CropSuggestion(
    crop: json['crop'] ?? '',
    phase: json['phase'] ?? '',
    soil: json['soil'] ?? '',
    moistureThreshold: json['moisture_threshold'] ?? 30,
    dryTimeMinutes: json['dry_time_minutes'] ?? 10,
    irrigationDurationSeconds: json['irrigation_duration_seconds'] ?? 600,
    maxIrrigationsPerDay: json['max_irrigations_per_day'] ?? 3,
    notes: json['notes'],
  );

  /// The preference fields this suggestion sets.
  Map<String, dynamic> toPreferenceChanges() => {
    'crop': crop,
    'crop_phase': phase,
    'soil_type': soil,
    'moisture_threshold': moistureThreshold,
    'dry_time_minutes': dryTimeMinutes,
    'irrigation_duration_seconds': irrigationDurationSeconds,
    'max_irrigations_per_day': maxIrrigationsPerDay,
  };
}

class CropProfilesApi {
  final Dio _dio;

  CropProfilesApi(this._dio);

  Future<CropCatalog> catalog() async {
    final response = await _dio.get('/crop_profiles');
    return CropCatalog.fromJson(response.data as Map<String, dynamic>);
  }

  Future<CropSuggestion> suggestion(
    String crop,
    String phase,
    String soil,
  ) async {
    final response = await _dio.get(
      '/crop_profiles/suggestion',
      queryParameters: {'crop': crop, 'phase': phase, 'soil': soil},
    );
    return CropSuggestion.fromJson(response.data as Map<String, dynamic>);
  }
}

final cropProfilesApiProvider = Provider<CropProfilesApi>(
  (ref) => CropProfilesApi(ref.watch(dioProvider)),
);

/// The catalog never changes while the app runs: fetched once.
final cropCatalogProvider = FutureProvider<CropCatalog>(
  (ref) => ref.watch(cropProfilesApiProvider).catalog(),
);
