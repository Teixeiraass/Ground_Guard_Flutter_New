import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/alerts/data/models/notification_model.dart';
import 'package:ground_guard_app/features/dashboard/data/models/statistics_model.dart';
import 'package:ground_guard_app/features/irrigation/data/models/irrigation_preference_model.dart';

void main() {
  group('IrrigationPreferenceModel', () {
    test('a zone with nothing saved starts from values the API accepts', () {
      final pref = IrrigationPreferenceModel.empty();
      // The API refuses anything below 1 in these fields.
      expect(pref.moistureThreshold, greaterThanOrEqualTo(1));
      expect(pref.dryTimeMinutes, greaterThanOrEqualTo(1));
      expect(pref.maxIrrigationsPerDay, greaterThanOrEqualTo(1));
      expect(pref.irrigationDurationSeconds, greaterThanOrEqualTo(60));
      expect(pref.flowRateLpm, isNull);
    });

    test('flow rate round-trips and is left out when unset', () {
      final pref = IrrigationPreferenceModel.fromJson({
        'uuid': 'u',
        'moisture_threshold': 40,
        'flow_rate_lpm': 12.5,
      });
      expect(pref.flowRateLpm, 12.5);
      expect(pref.toJson()['flow_rate_lpm'], 12.5);

      final unset = IrrigationPreferenceModel.fromJson({'uuid': 'u'});
      expect(unset.toJson().containsKey('flow_rate_lpm'), isFalse);
    });
  });

  test('notification times are shown in local time', () {
    final n = NotificationModel.fromJson({
      'uuid': 'n',
      'type': 'X',
      'source': 'SYSTEM',
      'title': 't',
      'body': 'b',
      'created_at': '2026-12-17T10:00:00Z',
      'read_at': '2026-12-17T11:00:00Z',
    });
    expect(n.createdAt.isUtc, isFalse);
    expect(n.createdAt, DateTime.utc(2026, 12, 17, 10).toLocal());
    expect(n.readAt!.isUtc, isFalse);
  });

  test('water consumption says when litres are incomplete', () {
    final c = WaterConsumption.fromJson({
      'current_total_ml': 0,
      'current_total_seconds': 900,
      'volume_complete': false,
      'points': [],
    });
    expect(c.currentTotalSeconds, 900);
    expect(c.volumeComplete, isFalse);

    // An older API without the fields: assume complete, no hint.
    expect(WaterConsumption.fromJson({}).volumeComplete, isTrue);
  });
}
