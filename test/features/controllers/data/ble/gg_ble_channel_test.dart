import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/controllers/data/ble/gg_ble_channel.dart';
import 'package:ground_guard_app/features/controllers/data/ble/gg_ble_protocol.dart';

const _labelText = 'GG1:246F28F074DC:B4PC2PCLLJUXRB4WUW2MHUXB6A';

/// The controller's side of GG-BLE-1, written independently of the app's
/// implementation (it only shares the `cryptography` primitives), so the
/// two can check each other end to end over a fake BLE link.
class FakeController {
  FakeController(this.pairingCode);

  final List<int> pairingCode;
  final toApp = StreamController<List<int>>.broadcast();
  final received = <Map<String, dynamic>>[];
  final rawWrites = <List<int>>[];
  final _buffer = <int>[];

  SecretKey? _a2d;
  SecretKey? _d2a;
  int _rx = 0;
  int _tx = 0;

  /// Bytes the app writes to the characteristic.
  Future<void> write(List<int> chunk) async {
    rawWrites.add(chunk);
    _buffer.addAll(chunk);
    while (_buffer.contains(0x0A)) {
      final end = _buffer.indexOf(0x0A);
      final line = utf8.decode(_buffer.sublist(0, end));
      _buffer.removeRange(0, end + 1);
      await _onMessage(json.decode(line) as Map<String, dynamic>);
    }
  }

  Future<void> _onMessage(Map<String, dynamic> m) async {
    if (m['t'] == 'hello') {
      final x = X25519();
      final keyPair = await x.newKeyPair();
      final devPk = (await keyPair.extractPublicKey()).bytes;
      final devNonce = SecretKeyData.random(length: 16).bytes;
      final appPk = base64.decode(m['pk'] as String);
      final appNonce = base64.decode(m['n'] as String);
      final shared = await x.sharedSecretKey(
        keyPair: keyPair,
        remotePublicKey: SimplePublicKey(appPk, type: KeyPairType.x25519),
      );
      final okm =
          await (await Hkdf(hmac: Hmac.sha256(), outputLength: 96).deriveKey(
            secretKey: shared,
            nonce: pairingCode,
            info: [
              ...utf8.encode('gg-ble-v1'),
              ...appPk,
              ...devPk,
              ...appNonce,
              ...devNonce,
            ],
          )).extractBytes();
      _a2d = SecretKey(okm.sublist(0, 32));
      _d2a = SecretKey(okm.sublist(32, 64));
      final mac = await Hmac.sha256().calculateMac(
        utf8.encode('device'),
        secretKey: SecretKey(okm.sublist(64, 96)),
      );
      _notify(
        json.encode({
          't': 'hello',
          'v': 1,
          'pk': base64.encode(devPk),
          'n': base64.encode(devNonce),
          'mac': base64.encode(mac.bytes),
        }),
      );
    } else if (m['t'] == 'data') {
      final raw = base64.decode(m['c'] as String);
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(
          raw.sublist(0, raw.length - 16),
          nonce: _nonce(_rx++),
          mac: Mac(raw.sublist(raw.length - 16)),
        ),
        secretKey: _a2d!,
        aad: utf8.encode('gg-ble-v1:a2d'),
      );
      received.add(json.decode(utf8.decode(clear)) as Map<String, dynamic>);
    }
  }

  Future<void> reply(Map<String, dynamic> message) async {
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(json.encode(message)),
      secretKey: _d2a!,
      nonce: _nonce(_tx++),
      aad: utf8.encode('gg-ble-v1:d2a'),
    );
    _notify(
      json.encode({
        't': 'data',
        'c': base64.encode([...box.cipherText, ...box.mac.bytes]),
      }),
    );
  }

  void notifyPlain(Map<String, dynamic> message) =>
      _notify(json.encode(message));

  /// Notifications are capped well below the message size, like a real
  /// link with a small MTU.
  void _notify(String line) {
    final bytes = utf8.encode('$line\n');
    for (var i = 0; i < bytes.length; i += 60) {
      toApp.add(
        bytes.sublist(i, i + 60 > bytes.length ? bytes.length : i + 60),
      );
    }
  }

  static List<int> _nonce(int counter) {
    final n = Uint8List(12);
    ByteData.view(n.buffer).setUint64(4, counter);
    return n;
  }
}

void main() {
  final label = PairingLabel.tryParse(_labelText)!;

  (FakeController, GgBleChannel) link({List<int>? deviceCode}) {
    final controller = FakeController(deviceCode ?? label.pairingCode);
    final channel = GgBleChannel(
      notifications: controller.toApp.stream,
      write: controller.write,
    );
    addTearDown(channel.close);
    return (controller, channel);
  }

  test('pairs, sends Wi-Fi encrypted and receives the secrets', () async {
    final (controller, channel) = link();
    await channel.open(label);
    expect(channel.isOpen, isTrue);

    final incoming = <Map<String, dynamic>>[];
    channel.messages.listen(incoming.add);

    await channel.send({'ssid': 'Casa', 'password': 'senha-do-wifi'});
    expect(controller.received, [
      {'ssid': 'Casa', 'password': 'senha-do-wifi'},
    ]);

    await controller.reply({'status': 'connecting'});
    await controller.reply({
      'status': 'saved',
      'mqtt_password': 'f3b1c9d27a5e48c0b6d1e2f3a4b5c6d7',
      'claim_token': 'kT9xLm2Qw7Zr4Yb8Nc3Vd6Hs1Jf5Gp0A',
    });
    await pumpEventQueue();

    expect(incoming.map((m) => m['status']), ['connecting', 'saved']);
    expect(incoming.last['claim_token'], 'kT9xLm2Qw7Zr4Yb8Nc3Vd6Hs1Jf5Gp0A');
  });

  test('nothing the app writes contains the Wi-Fi password in clear', () async {
    final (controller, channel) = link();
    await channel.open(label);
    await channel.send({'ssid': 'MinhaRede', 'password': 'segredo-do-wifi'});

    final onTheAir = utf8.decode(
      controller.rawWrites.expand((c) => c).toList(),
    );
    expect(onTheAir, isNot(contains('segredo-do-wifi')));
    expect(onTheAir, isNot(contains('MinhaRede')));
    expect(
      controller.rawWrites.every((c) => c.length <= ggBleChunkBytes),
      isTrue,
    );
  });

  test(
    'a device with another pairing code is refused before any secret',
    () async {
      final (controller, channel) = link(deviceCode: List.filled(16, 7));

      await expectLater(
        channel.open(label),
        throwsA(
          isA<GgBleException>().having(
            (e) => e.message,
            'message',
            'Este aparelho não é a controladora do código lido.',
          ),
        ),
      );
      expect(channel.isOpen, isFalse);
      await expectLater(
        channel.send({'ssid': 'Casa', 'password': 'senha-do-wifi'}),
        throwsA(isA<GgBleException>()),
      );
      // Only the hello ever left the phone.
      expect(controller.received, isEmpty);
    },
  );

  test('a silent device times out', () async {
    final silent = StreamController<List<int>>();
    final channel = GgBleChannel(
      notifications: silent.stream,
      write: (_) async {},
    );
    addTearDown(channel.close);

    await expectLater(
      channel.open(label, timeout: const Duration(milliseconds: 50)),
      throwsA(isA<GgBleException>()),
    );
  });

  test('plaintext statuses after the handshake are ignored', () async {
    final (controller, channel) = link();
    await channel.open(label);
    final incoming = <Map<String, dynamic>>[];
    channel.messages.listen(incoming.add);

    // What an attacker in range could inject without the session key.
    controller.notifyPlain({
      'status': 'saved',
      'mqtt_password': 'x' * 32,
      'claim_token': 'y' * 32,
    });
    await pumpEventQueue();

    expect(incoming, isEmpty);
  });

  test('a forged encrypted frame ends the session with an error', () async {
    final (controller, channel) = link();
    await channel.open(label);
    final errors = <Object>[];
    channel.messages.listen((_) {}, onError: errors.add);

    controller.notifyPlain({
      't': 'data',
      'c': base64.encode(List.filled(40, 1)),
    });
    await pumpEventQueue();

    expect(errors.single, isA<GgBleException>());
    expect(channel.isOpen, isFalse);
  });

  test('the controller locking the pairing is reported', () async {
    final (controller, channel) = link();
    await channel.open(label);
    final errors = <Object>[];
    channel.messages.listen((_) {}, onError: errors.add);

    controller.notifyPlain({'t': 'error', 'reason': 'locked'});
    await pumpEventQueue();

    expect((errors.single as GgBleException).message, contains('bloqueou'));
  });
}
