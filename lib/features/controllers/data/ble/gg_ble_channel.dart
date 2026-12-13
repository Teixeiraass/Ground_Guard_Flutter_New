import 'dart:async';
import 'dart:convert';

import 'gg_ble_protocol.dart';

/// Runs GG-BLE-1 over any byte transport: one stream of incoming chunks
/// (BLE notifications) and one function that writes a chunk.
///
/// Kept apart from the BLE plugin so the whole exchange, handshake
/// included, runs in unit tests against a simulated controller.
class GgBleChannel {
  final Future<void> Function(List<int> chunk) _write;
  final _reader = GgBleLineReader();
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  late final StreamSubscription<List<int>> _subscription;

  Completer<Map<String, dynamic>>? _pendingHello;
  GgBleSession? _session;

  /// Incoming messages are decrypted one at a time, in arrival order: the
  /// counter nonce makes order part of the protocol.
  Future<void> _queue = Future.value();

  GgBleChannel({
    required Stream<List<int>> notifications,
    required Future<void> Function(List<int> chunk) write,
  }) : _write = write {
    _subscription = notifications.listen(
      (chunk) {
        for (final message in _reader.add(chunk)) {
          _queue = _queue.then((_) => _handle(message));
        }
      },
      onError: (Object _) => _fail(
        const GgBleException('A conexão Bluetooth com a controladora caiu.'),
      ),
    );
  }

  bool get isOpen => _session != null;

  /// Decrypted messages from the controller. A [GgBleException] on this
  /// stream means the session is over.
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  /// Handshake. Returns only after the controller proved it knows the
  /// pairing code on [label]; until then nothing secret has been sent.
  Future<void> open(
    PairingLabel label, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (_session != null || _pendingHello != null) {
      throw StateError('handshake already started');
    }
    final handshake = await GgBleHandshake.start();
    final pending = _pendingHello = Completer<Map<String, dynamic>>();

    await _send(handshake.hello);
    final Map<String, dynamic> answer;
    try {
      answer = await pending.future.timeout(timeout);
    } on TimeoutException {
      throw const GgBleException(
        'A controladora não respondeu ao pareamento seguro. Tente de novo.',
      );
    } finally {
      _pendingHello = null;
    }
    _session = await handshake.finish(answer, label);
  }

  /// Encrypts and sends [message].
  Future<void> send(Map<String, dynamic> message) async {
    final session = _session;
    if (session == null) {
      throw const GgBleException(
        'A sessão segura com a controladora não está aberta. '
        'Refaça o pareamento.',
      );
    }
    await _send(await session.encrypt(json.encode(message)));
  }

  Future<void> _send(String line) async {
    for (final chunk in ggBleFrame(line)) {
      await _write(chunk);
    }
  }

  Future<void> _handle(Map<String, dynamic> message) async {
    final pending = _pendingHello;
    if (pending != null && !pending.isCompleted) {
      pending.complete(message);
      return;
    }

    final session = _session;
    if (message['t'] == 'error') {
      _fail(GgBleException(ggBleErrorMessage(message['reason'])));
    } else if (message['t'] == 'data' && session != null) {
      try {
        final clear = await session.decrypt(message);
        if (!_messages.isClosed) _messages.add(clear);
      } on GgBleException catch (e) {
        _fail(e);
      }
    }
    // Anything else (including plaintext statuses) is ignored: after the
    // handshake only authenticated messages count.
  }

  void _fail(GgBleException error) {
    _session = null;
    if (!_messages.isClosed) _messages.addError(error);
  }

  Future<void> close() async {
    _session = null;
    await _subscription.cancel();
    if (!_messages.isClosed) await _messages.close();
  }
}
