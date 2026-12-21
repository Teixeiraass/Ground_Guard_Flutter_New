import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/crops/data/crop_profiles.dart';

void main() {
  final catalog = CropCatalog.fromJson({
    'crops': [
      {
        'key': 'tomate',
        'name': 'Tomate',
        'phases': [
          {'key': 'floracao', 'name': 'Floração e frutificação'},
        ],
      },
    ],
    'soils': [
      {'key': 'medio', 'name': 'Médio'},
    ],
  });

  test('describes what a zone has planted', () {
    expect(
      catalog.describe('tomate', 'floracao'),
      'Tomate · Floração e frutificação',
    );
    expect(catalog.describe('tomate', 'x'), 'Tomate');
    expect(catalog.describe(null, null), isNull);
  });

  test('suggestion becomes preference changes', () {
    final s = CropSuggestion.fromJson({
      'crop': 'tomate',
      'phase': 'floracao',
      'soil': 'medio',
      'moisture_threshold': 55,
      'dry_time_minutes': 30,
      'irrigation_duration_seconds': 900,
      'max_irrigations_per_day': 3,
    });
    final changes = s.toPreferenceChanges();
    expect(changes['crop_phase'], 'floracao');
    expect(changes['moisture_threshold'], 55);
    expect(changes['irrigation_duration_seconds'], 900);
  });
}
