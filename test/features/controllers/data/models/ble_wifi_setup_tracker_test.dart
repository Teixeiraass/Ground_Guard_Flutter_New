import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/controllers/data/models/ble_wifi_setup_tracker.dart';

const _saved = {
  'status': 'saved',
  'device_uid': '246F28F074DC',
  'mqtt_password': 'mqtt-secret-0123456789abcdefgh',
  'claim_token': 'claim-token-0123456789abcdefg',
};

void main() {
  group('BleWifiSetupTracker', () {
    test('status intermediários não encerram a espera', () async {
      final progress = <String>[];
      final tracker = BleWifiSetupTracker(onProgress: progress.add);

      for (final status in ['receiving', 'connecting', 'ready', 'connecting']) {
        tracker.onMessage({'status': status});
        expect(tracker.isFinished, isFalse, reason: status);
      }
      tracker.onMessage(_saved);

      final result = await tracker.result;
      expect(result.claimToken, 'claim-token-0123456789abcdefg');
      expect(result.mqttPassword, 'mqtt-secret-0123456789abcdefgh');
      expect(progress, contains('Testando o Wi-Fi…'));
    });

    test('status desconhecido é ignorado', () {
      final tracker = BleWifiSetupTracker();
      tracker.onMessage({'status': 'whatever'});
      expect(tracker.isFinished, isFalse);
      tracker.dispose();
    });

    for (final entry in {
      'wifi_failed': 'Não foi possível conectar nesse Wi-Fi',
      'api_unreachable': 'não alcançou o servidor',
      'invalid_wifi_credentials': 'entre 8 e 63 caracteres',
      'missing_user_id': 'identificar o usuário',
      'something_new': 'Wi-Fi rejeitado',
    }.entries) {
      test('erro ${entry.key} vira mensagem clara', () async {
        final tracker = BleWifiSetupTracker();
        final expectation = expectLater(
          tracker.result,
          throwsA(predicate((e) => e.toString().contains(entry.value))),
        );
        tracker.onMessage({'status': 'error', 'reason': entry.key});
        await expectation;
      });
    }

    test('done sem ter recebido saved pede novo pareamento', () async {
      final tracker = BleWifiSetupTracker(
        doneGrace: const Duration(milliseconds: 20),
      );
      final expectation = expectLater(
        tracker.result,
        throwsA(predicate((e) => e.toString().contains('Refaça o pareamento'))),
      );
      tracker.onMessage({'status': 'done', 'device_uid': '246F28F074DC'});
      await expectation;
    });

    test('saved que chega logo depois de um done ainda vale', () async {
      final tracker = BleWifiSetupTracker(
        doneGrace: const Duration(milliseconds: 200),
      );
      tracker.onMessage({'status': 'done', 'device_uid': '246F28F074DC'});
      tracker.onMessage(_saved);

      expect((await tracker.result).hasClaimCredentials, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });

    test('mensagens depois do resultado final são ignoradas', () async {
      final tracker = BleWifiSetupTracker();
      tracker.onMessage(_saved);
      tracker.onMessage({'status': 'error', 'reason': 'wifi_failed'});
      tracker.onMessage({'status': 'done'});

      expect((await tracker.result).isSaved, isTrue);
    });

    test('timeout encerra com erro', () async {
      final tracker = BleWifiSetupTracker();
      final expectation = expectLater(
        tracker.result,
        throwsA(predicate((e) => e.toString().contains('demorou demais'))),
      );
      tracker.timeout();
      await expectation;
    });
  });

  group('validateWifiPassword', () {
    test('rede aberta é recusada', () {
      expect(validateWifiPassword(''), contains('Redes abertas'));
    });
    test('limites de 8 a 63 caracteres', () {
      expect(validateWifiPassword('1234567'), isNotNull);
      expect(validateWifiPassword('12345678'), isNull);
      expect(validateWifiPassword('a' * 63), isNull);
      expect(validateWifiPassword('a' * 64), isNotNull);
    });
  });
}
