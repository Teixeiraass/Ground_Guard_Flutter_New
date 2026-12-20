import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/alerts/data/models/notification_model.dart';
import 'package:ground_guard_app/features/dashboard/data/models/statistics_model.dart';
import 'package:ground_guard_app/features/irrigation/data/models/irrigation_preference_model.dart';

void main() {
  automaticModeTests();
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

void automaticModeTests() {
  group('automatic mode fields', () {
    test('reads the automatic state from the server', () {
      final pref = IrrigationPreferenceModel.fromJson({
        'uuid': 'u',
        'enabled': true,
        'irrigation_mode': 'INTELIGENTE',
        'skip_when_rain': false,
        'start_hour': '05:00',
        'end_hour': '09:00',
        'dry_since': '2026-12-20T12:00:00Z',
        'auto_runs_today': 2,
      });
      expect(pref.skipWhenRain, isFalse);
      expect(pref.hasHourWindow, isTrue);
      expect(pref.drySince!.isUtc, isFalse);
      expect(pref.autoRunsToday, 2);
    });

    test('defaults: skip on rain, any time', () {
      final pref = IrrigationPreferenceModel.fromJson({'uuid': 'u'});
      expect(pref.skipWhenRain, isTrue);
      expect(pref.hasHourWindow, isFalse);
    });

    test('same start and end means no window', () {
      final pref = IrrigationPreferenceModel.fromJson({
        'start_hour': '00:00',
        'end_hour': '00:00',
      });
      expect(pref.hasHourWindow, isFalse);
    });

    test('survives a local edit round trip', () {
      final pref = IrrigationPreferenceModel.fromJson({
        'uuid': 'u',
        'skip_when_rain': false,
        'start_hour': '18:00',
        'end_hour': '21:00',
        'last_auto_run_at': '2026-12-20T09:30:00Z',
        'auto_runs_today': 1,
      });
      final again = IrrigationPreferenceModel.fromJson(pref.toJson());
      expect(again.skipWhenRain, isFalse);
      expect(again.startHour, '18:00');
      expect(again.lastAutoRunAt, pref.lastAutoRunAt);
      expect(again.autoRunsToday, 1);
    });
  });
}
