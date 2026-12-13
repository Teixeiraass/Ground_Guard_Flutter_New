import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/util/path_segments.dart';
import 'package:ground_guard_app/features/controllers/data/models/ble_controller_payloads.dart';

void main() {
  group('qrTokenSegment', () {
    test('aceita tokens reais (hex e código impresso)', () {
      expect(qrTokenSegment('686f6ee1906ed6ea'), '686f6ee1906ed6ea');
      expect(qrTokenSegment('  GG-SNS-0042 '), 'GG-SNS-0042');
    });

    for (final bad in [
      '../controller-devices/unlink/7d1e4a8c-1111-4a5b-9c2d-000000000001',
      '../../../x',
      'abc/def',
      'abc?controller_uuid=x',
      'abc#frag',
      'abc%2F..',
      'https://evil.example/qr',
      'a b',
      '',
      'a' * 129,
    ]) {
      test('recusa "$bad"', () {
        expect(
          () => qrTokenSegment(bad),
          throwsA(isA<InvalidPathValueException>()),
        );
      });
    }
  });

  group('hardwareUid', () {
    test('normaliza para maiúsculas', () {
      expect(normalizeHardwareUid(' 246f28f074dc '), '246F28F074DC');
      expect(hardwareUidSegment('246f28f074dc'), '246F28F074DC');
    });

    for (final bad in [
      '../users/me',
      '246F28F074D',
      '246F28F074DCA',
      '246F28F074DG',
      'ground-guard-api',
      '+',
      '#',
      '',
    ]) {
      test('recusa "$bad"', () {
        expect(normalizeHardwareUid(bad), isNull);
        expect(
          () => hardwareUidSegment(bad),
          throwsA(isA<InvalidPathValueException>()),
        );
      });
    }
  });

  group('payloads BLE', () {
    test('ready com device_uid forjado é recusado', () {
      expect(
        () => BleControllerReadyPayload.fromJson({
          'status': 'ready',
          'device_uid': '../../users/me',
        }),
        throwsFormatException,
      );
    });

    test('ready normaliza o device_uid', () {
      final p = BleControllerReadyPayload.fromJson({
        'status': 'ready',
        'device_uid': '246f28f074dc',
      });
      expect(p.deviceUid, '246F28F074DC');
    });

    test('saved lê mqtt_password e claim_token', () {
      final p = BleControllerSavedPayload.fromJson({
        'status': 'saved',
        'device_uid': '246F28F074DC',
        'mqtt_password': 'mqtt-secret-0123456789abcdefgh',
        'claim_token': 'claim-token-0123456789abcdefg',
      });
      expect(p.isSaved, isTrue);
      expect(p.mqttPassword, 'mqtt-secret-0123456789abcdefgh');
      expect(p.claimToken, 'claim-token-0123456789abcdefg');
      expect(p.hasClaimCredentials, isTrue);
    });

    test('firmware antigo (sem claim_token) não tem credenciais', () {
      final p = BleControllerSavedPayload.fromJson({
        'status': 'saved',
        'device_uid': '246F28F074DC',
        'mqtt_password': 'mqtt-secret-0123456789abcdefgh',
      });
      expect(p.claimToken, isNull);
      expect(p.hasClaimCredentials, isFalse);
    });

    test('segredo malformado é tratado como ausente', () {
      final p = BleControllerSavedPayload.fromJson({
        'status': 'saved',
        'device_uid': '246F28F074DC',
        'mqtt_password': 'curta',
        'claim_token': 'tem espaço e é inválido de propósito!!',
      });
      expect(p.mqttPassword, isNull);
      expect(p.claimToken, isNull);
    });
  });
}
