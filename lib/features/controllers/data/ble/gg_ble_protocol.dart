/// GG-BLE-1: the encrypted, authenticated exchange used to pair a
/// controller over Bluetooth.
///
/// Pure Dart on purpose (no Flutter, no BLE plugin): everything here is
/// checked against the protocol's reference vectors in unit tests, so the
/// app and the firmware can't drift apart.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Thrown when the peer can't be trusted or the session is broken. The
/// message is safe to show to the user.
class GgBleException implements Exception {
  final String message;
  const GgBleException(this.message);

  @override
  String toString() => 'Exception: $message';
}

const ggBleMaxMessageBytes = 512;
const ggBleChunkBytes = 150;

/// What the controller's label (QR code) holds: `GG1:<UID>:<POP>`.
///
/// The pairing code never travels over Bluetooth. Both sides mix it into
/// the session keys, so only the controller that owns the label can answer
/// the handshake, and only someone holding the label can configure it.
class PairingLabel {
  /// 12 uppercase hex characters.
  final String deviceUid;

  /// The 16 raw bytes of the pairing code.
  final List<int> pairingCode;

  const PairingLabel._(this.deviceUid, this.pairingCode);

  static final _pattern = RegExp(r'^GG1:([0-9A-F]{12}):([A-Z2-7]{26})$');

  /// Returns null for anything that isn't exactly a Ground Guard label.
  static PairingLabel? tryParse(String raw) {
    final match = _pattern.firstMatch(raw.trim().toUpperCase());
    if (match == null) return null;
    final code = _decodeBase32(match.group(2)!);
    if (code == null) return null;
    return PairingLabel._(match.group(1)!, code);
  }

  /// The BLE name the controller advertises.
  String get advertisedName => 'ground_guard_$deviceUid';

  /// RFC 4648 base32, no padding: 26 characters carry 130 bits, of which
  /// the last 2 must be zero for a canonical 16-byte value.
  static List<int>? _decodeBase32(String text) {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    final out = <int>[];
    var buffer = 0;
    var bits = 0;
    for (final unit in text.codeUnits) {
      final value = alphabet.indexOf(String.fromCharCode(unit));
      if (value < 0) return null;
      buffer = (buffer << 5) | value;
      bits += 5;
      if (bits >= 8) {
        bits -= 8;
        out.add((buffer >> bits) & 0xFF);
        buffer &= (1 << bits) - 1;
      }
    }
    if (out.length != 16 || buffer != 0) return null;
    return out;
  }
}

/// Splits a message into BLE-sized chunks, newline-terminated.
List<List<int>> ggBleFrame(String jsonLine) {
  final bytes = utf8.encode('$jsonLine\n');
  if (bytes.length > ggBleMaxMessageBytes) {
    throw const GgBleException('Mensagem grande demais para a controladora.');
  }
  return [
    for (var i = 0; i < bytes.length; i += ggBleChunkBytes)
      bytes.sublist(
        i,
        i + ggBleChunkBytes > bytes.length ? bytes.length : i + ggBleChunkBytes,
      ),
  ];
}

/// Reassembles newline-terminated messages from notification chunks.
class GgBleLineReader {
  final _buffer = BytesBuilder(copy: false);

  /// Returns every complete JSON object contained in the bytes received so
  /// far. Oversized or malformed input is dropped, never thrown.
  List<Map<String, dynamic>> add(List<int> chunk) {
    final messages = <Map<String, dynamic>>[];
    for (final byte in chunk) {
      if (byte != 0x0A) {
        _buffer.addByte(byte);
        if (_buffer.length > ggBleMaxMessageBytes) _buffer.clear();
        continue;
      }
      final line = _buffer.takeBytes();
      if (line.isEmpty) continue;
      try {
        final decoded = json.decode(utf8.decode(line));
        if (decoded is Map<String, dynamic>) messages.add(decoded);
      } catch (_) {
        // Not a message: ignore it.
      }
    }
    return messages;
  }

  void reset() => _buffer.clear();
}

/// The app's side of the handshake.
class GgBleHandshake {
  final SimpleKeyPair _keyPair;
  final List<int> _publicKey;
  final List<int> _nonce;

  GgBleHandshake._(this._keyPair, this._publicKey, this._nonce);

  static final _x25519 = X25519();

  /// Fresh ephemeral key and nonce. [seed] and [nonce] exist only so tests
  /// can reproduce the reference vectors.
  static Future<GgBleHandshake> start({
    List<int>? seed,
    List<int>? nonce,
  }) async {
    final keyPair = seed == null
        ? await _x25519.newKeyPair()
        : await _x25519.newKeyPairFromSeed(seed);
    final publicKey = (await keyPair.extractPublicKey()).bytes;
    return GgBleHandshake._(
      keyPair,
      publicKey,
      nonce ?? SecretKeyData.random(length: 16).bytes,
    );
  }

  /// First message, app → controller.
  String get hello => json.encode({
    't': 'hello',
    'v': 1,
    'pk': base64.encode(_publicKey),
    'n': base64.encode(_nonce),
  });

  /// Derives the session from the controller's answer and checks that the
  /// controller knows the pairing code. Nothing secret may be sent before
  /// this returns.
  Future<GgBleSession> finish(
    Map<String, dynamic> deviceHello,
    PairingLabel label,
  ) async {
    const untrusted = GgBleException(
      'Este aparelho não é a controladora do código lido.',
    );

    if (deviceHello['t'] == 'error') {
      throw GgBleException(ggBleErrorMessage(deviceHello['reason']));
    }
    if (deviceHello['t'] != 'hello' || deviceHello['v'] != 1) throw untrusted;

    final devicePublicKey = _decode(deviceHello['pk'], 32);
    final deviceNonce = _decode(deviceHello['n'], 16);
    final deviceMac = _decode(deviceHello['mac'], 32);
    if (devicePublicKey == null || deviceNonce == null || deviceMac == null) {
      throw untrusted;
    }

    final shared = await (await _x25519.sharedSecretKey(
      keyPair: _keyPair,
      remotePublicKey: SimplePublicKey(
        devicePublicKey,
        type: KeyPairType.x25519,
      ),
    )).extractBytes();
    // A low-order public key forces an all-zero secret anyone can compute.
    if (shared.every((b) => b == 0)) throw untrusted;

    final okm =
        await (await Hkdf(hmac: Hmac.sha256(), outputLength: 96).deriveKey(
          secretKey: SecretKey(shared),
          nonce: label.pairingCode,
          info: [
            ...utf8.encode('gg-ble-v1'),
            ..._publicKey,
            ...devicePublicKey,
            ..._nonce,
            ...deviceNonce,
          ],
        )).extractBytes();

    final expectedMac = await Hmac.sha256().calculateMac(
      utf8.encode('device'),
      secretKey: SecretKey(okm.sublist(64, 96)),
    );
    if (!_constantTimeEquals(expectedMac.bytes, deviceMac)) throw untrusted;

    return GgBleSession._(
      SecretKey(okm.sublist(0, 32)),
      SecretKey(okm.sublist(32, 64)),
    );
  }

  static List<int>? _decode(dynamic value, int length) {
    if (value is! String) return null;
    try {
      final bytes = base64.decode(value);
      return bytes.length == length ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

/// An established session: AES-256-GCM in each direction, with a counter
/// nonce so a message can't be replayed or reordered.
class GgBleSession {
  final SecretKey _appToDevice;
  final SecretKey _deviceToApp;
  int _sendCounter = 0;
  int _receiveCounter = 0;
  bool _broken = false;

  GgBleSession._(this._appToDevice, this._deviceToApp);

  static final _gcm = AesGcm.with256bits();
  static final _aadSend = utf8.encode('gg-ble-v1:a2d');
  static final _aadReceive = utf8.encode('gg-ble-v1:d2a');

  /// Wraps [plaintext] as a `{"t":"data","c":…}` message.
  Future<String> encrypt(String plaintext) async {
    _ensureAlive();
    final box = await _gcm.encrypt(
      utf8.encode(plaintext),
      secretKey: _appToDevice,
      nonce: _nonce(_sendCounter++),
      aad: _aadSend,
    );
    return json.encode({
      't': 'data',
      'c': base64.encode([...box.cipherText, ...box.mac.bytes]),
    });
  }

  /// Opens a `data` message from the controller. Any failure (tampering,
  /// replay, wrong key) ends the session: the caller must start over.
  Future<Map<String, dynamic>> decrypt(Map<String, dynamic> message) async {
    _ensureAlive();
    try {
      final raw = base64.decode(message['c'] as String);
      if (raw.length < 16) throw const FormatException('short');
      final clear = await _gcm.decrypt(
        SecretBox(
          raw.sublist(0, raw.length - 16),
          nonce: _nonce(_receiveCounter),
          mac: Mac(raw.sublist(raw.length - 16)),
        ),
        secretKey: _deviceToApp,
        aad: _aadReceive,
      );
      _receiveCounter++;
      return json.decode(utf8.decode(clear)) as Map<String, dynamic>;
    } catch (_) {
      _broken = true;
      throw const GgBleException(
        'A comunicação segura com a controladora falhou. Refaça o pareamento.',
      );
    }
  }

  void _ensureAlive() {
    if (_broken) {
      throw const GgBleException(
        'A comunicação segura com a controladora falhou. Refaça o pareamento.',
      );
    }
  }

  /// 4 zero bytes followed by the 64-bit big-endian counter.
  static List<int> _nonce(int counter) {
    final nonce = Uint8List(12);
    ByteData.view(nonce.buffer).setUint64(4, counter);
    return nonce;
  }
}

/// Text for the controller's plaintext `{"t":"error","reason":…}`.
String ggBleErrorMessage(dynamic reason) {
  switch (reason) {
    case 'locked':
      return 'A controladora bloqueou o pareamento após várias tentativas '
          'inválidas. Desligue e ligue a controladora e tente de novo.';
    case 'handshake_failed':
      return 'A controladora recusou o código de pareamento.';
    default:
      return 'A controladora não entendeu o pedido. Refaça o pareamento.';
  }
}
