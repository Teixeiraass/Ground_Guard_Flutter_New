import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/controllers/data/ble/gg_ble_protocol.dart';

List<int> _hex(String s) => [
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
];

void main() {
  // Reference vectors shared with the firmware: both must reproduce them.
  final v =
      json.decode(File('test/fixtures/gg_ble_vectors.json').readAsStringSync())
          as Map<String, dynamic>;

  final label = PairingLabel.tryParse(v['label'] as String)!;

  Map<String, dynamic> deviceHello({String? mac, String? pk}) => {
    't': 'hello',
    'v': 1,
    'pk': pk ?? v['dev_public_b64'],
    'n': v['dev_nonce_b64'],
    'mac': mac ?? v['device_mac_b64'],
  };

  Future<GgBleHandshake> handshake() => GgBleHandshake.start(
    seed: _hex(v['app_private_hex'] as String),
    nonce: base64.decode(v['app_nonce_b64'] as String),
  );

  Future<GgBleSession> session() async =>
      (await handshake()).finish(deviceHello(), label);

  group('PairingLabel', () {
    test('reads the uid and the 16-byte code from the label', () {
      expect(label.deviceUid, '246F28F074DC');
      expect(label.pairingCode, _hex(v['pop_hex'] as String));
      expect(label.advertisedName, 'ground_guard_246F28F074DC');
    });

    test('accepts lowercase and surrounding spaces', () {
      final parsed = PairingLabel.tryParse(
        '  ${(v['label'] as String).toLowerCase()}\n',
      );
      expect(parsed?.pairingCode, label.pairingCode);
    });

    test('rejects everything that is not exactly a label', () {
      const pop = 'B4PC2PCLLJUXRB4WUW2MHUXB6A';
      for (final bad in [
        '',
        'GG1:246F28F074DC',
        'GG2:246F28F074DC:$pop',
        'GG1:246F28F074D:$pop', // uid too short
        'GG1:246F28F074DG:$pop', // uid not hex
        'GG1:246F28F074DC:${pop.substring(1)}', // code too short
        'GG1:246F28F074DC:${pop}A', // code too long
        'GG1:246F28F074DC:B4PC2PCLLJUXRB4WUW2MHUXB61', // 1 is not base32
        'GG1:246F28F074DC:B4PC2PCLLJUXRB4WUW2MHUXB6B', // non-zero tail bits
        'https://evil.example/GG1:246F28F074DC:$pop',
        'GG1:../../users:$pop',
      ]) {
        expect(PairingLabel.tryParse(bad), isNull, reason: bad);
      }
    });
  });

  group('handshake', () {
    test('hello carries the public key and nonce of the vectors', () async {
      final hello =
          json.decode((await handshake()).hello) as Map<String, dynamic>;
      expect(hello, {
        't': 'hello',
        'v': 1,
        'pk': v['app_public_b64'],
        'n': v['app_nonce_b64'],
      });
    });

    test('accepts the controller that knows the pairing code', () async {
      await expectLater(session(), completes);
    });

    test('rejects a device that does not know the pairing code', () async {
      final wrongLabel = PairingLabel.tryParse(
        'GG1:246F28F074DC:AAAAAAAAAAAAAAAAAAAAAAAAAA',
      )!;
      await expectLater(
        (await handshake()).finish(deviceHello(), wrongLabel),
        throwsA(
          isA<GgBleException>().having(
            (e) => e.message,
            'message',
            'Este aparelho não é a controladora do código lido.',
          ),
        ),
      );
    });

    test('rejects a forged or malformed answer', () async {
      final flipped = base64.decode(v['device_mac_b64'] as String);
      flipped[0] ^= 1;
      final answers = <Map<String, dynamic>>[
        deviceHello(mac: base64.encode(flipped)),
        deviceHello(mac: 'AAAA'),
        deviceHello(mac: 'not base64 !!'),
        // Low-order point: forces an all-zero shared secret.
        deviceHello(pk: base64.encode(List.filled(32, 0))),
        {...deviceHello(), 'v': 2},
        {...deviceHello(), 't': 'data'},
        {...deviceHello()}..remove('mac'),
        {...deviceHello()}..remove('pk'),
      ];
      for (final answer in answers) {
        await expectLater(
          (await handshake()).finish(answer, label),
          throwsA(isA<GgBleException>()),
          reason: '$answer',
        );
      }
    });

    test('reports the controller refusing the handshake', () async {
      await expectLater(
        (await handshake()).finish({'t': 'error', 'reason': 'locked'}, label),
        throwsA(
          isA<GgBleException>().having(
            (e) => e.message,
            'message',
            contains('bloqueou'),
          ),
        ),
      );
    });

    test('each handshake uses a fresh key and nonce', () async {
      final a = json.decode((await GgBleHandshake.start()).hello);
      final b = json.decode((await GgBleHandshake.start()).hello);
      expect(a['pk'], isNot(b['pk']));
      expect(a['n'], isNot(b['n']));
    });
  });

  group('session', () {
    test('encrypts app → controller exactly as the vectors', () async {
      final s = await session();
      final message =
          json.decode(await s.encrypt(v['a2d_0_plain'] as String))
              as Map<String, dynamic>;
      expect(message, {'t': 'data', 'c': v['a2d_0_c_b64']});
    });

    test('decrypts controller → app in order', () async {
      final s = await session();
      expect(await s.decrypt({'t': 'data', 'c': v['d2a_0_c_b64']}), {
        'status': 'connecting',
      });
      final saved = await s.decrypt({'t': 'data', 'c': v['d2a_1_c_b64']});
      expect(saved['status'], 'saved');
      expect(saved['mqtt_password'], 'f3b1c9d27a5e48c0b6d1e2f3a4b5c6d7');
      expect(saved['claim_token'], 'kT9xLm2Qw7Zr4Yb8Nc3Vd6Hs1Jf5Gp0A');
    });

    test('a replayed message ends the session', () async {
      final s = await session();
      await s.decrypt({'t': 'data', 'c': v['d2a_0_c_b64']});
      await expectLater(
        s.decrypt({'t': 'data', 'c': v['d2a_0_c_b64']}),
        throwsA(isA<GgBleException>()),
      );
      // Even a valid message is refused afterwards.
      await expectLater(
        s.decrypt({'t': 'data', 'c': v['d2a_1_c_b64']}),
        throwsA(isA<GgBleException>()),
      );
      await expectLater(s.encrypt('{}'), throwsA(isA<GgBleException>()));
    });

    test('an out-of-order message is refused', () async {
      final s = await session();
      await expectLater(
        s.decrypt({'t': 'data', 'c': v['d2a_1_c_b64']}),
        throwsA(isA<GgBleException>()),
      );
    });

    test('a tampered message is refused', () async {
      final raw = base64.decode(v['d2a_0_c_b64'] as String);
      raw[3] ^= 0x40;
      for (final c in [base64.encode(raw), 'AAAA', '', '!!!', 42, null]) {
        final s = await session();
        await expectLater(
          s.decrypt({'t': 'data', 'c': c}),
          throwsA(isA<GgBleException>()),
          reason: '$c',
        );
      }
    });

    test('the app cannot be fed its own messages back', () async {
      final s = await session();
      final own = json.decode(await s.encrypt('{"status":"saved"}'));
      await expectLater(
        s.decrypt(own as Map<String, dynamic>),
        throwsA(isA<GgBleException>()),
      );
    });

    test('successive messages never reuse a nonce', () async {
      final s = await session();
      final first = await s.encrypt('{"a":1}');
      final second = await s.encrypt('{"a":1}');
      expect(first, isNot(second));
    });
  });

  group('framing', () {
    test('splits into chunks of at most 150 bytes ending in a newline', () {
      final line = json.encode({'t': 'data', 'c': 'x' * 400});
      final chunks = ggBleFrame(line);
      expect(chunks.length, 3);
      expect(chunks.every((c) => c.length <= ggBleChunkBytes), isTrue);
      expect(utf8.decode(chunks.expand((c) => c).toList()), '$line\n');
    });

    test('refuses a message over the protocol limit', () {
      expect(() => ggBleFrame('x' * 600), throwsA(isA<GgBleException>()));
    });

    test('reassembles messages split across notifications', () {
      final reader = GgBleLineReader();
      final bytes = utf8.encode(
        '{"t":"hello","v":1}\n{"t":"data","c":"QQ=="}\n',
      );
      final out = <Map<String, dynamic>>[];
      for (var i = 0; i < bytes.length; i += 7) {
        out.addAll(
          reader.add(
            bytes.sublist(i, i + 7 > bytes.length ? bytes.length : i + 7),
          ),
        );
      }
      expect(out, [
        {'t': 'hello', 'v': 1},
        {'t': 'data', 'c': 'QQ=='},
      ]);
    });

    test('drops garbage and oversized input without throwing', () {
      final reader = GgBleLineReader();
      expect(reader.add(utf8.encode('not json\n')), isEmpty);
      expect(reader.add(utf8.encode('[1,2]\n')), isEmpty);
      expect(reader.add(List.filled(2000, 0x41)), isEmpty);
      // Still usable afterwards.
      expect(reader.add(utf8.encode('\n{"t":"hello"}\n')), [
        {'t': 'hello'},
      ]);
    });
  });
}
