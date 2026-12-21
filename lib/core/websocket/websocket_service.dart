import '../demo/demo_backend.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as status;
import 'package:web_socket_channel/io.dart';
import '../util/api_config.dart';
import '../network/token_refresher.dart';
import '../storage/token_store.dart';
import 'websocket_message.dart';

enum WebSocketStatus { connecting, connected, disconnected, reconnecting }

class WebSocketService {
  /// Renews the session when the access token has expired. Shared with the
  /// HTTP interceptor so both never renew at the same time.
  final Future<RefreshOutcome> Function()? _refresh;
  final TokenStore _store;

  WebSocketService({this._refresh, this._store = const SecureTokenStore()});

  WebSocketChannel? _channel;
  final StreamController<WebSocketMessage> _messageController =
      StreamController<WebSocketMessage>.broadcast();

  final StreamController<WebSocketStatus> _statusController =
      StreamController<WebSocketStatus>.broadcast();

  bool _isConnecting = false;
  StreamSubscription<Map<String, dynamic>>? _demoSubscription;
  bool _shouldReconnect = false;
  Timer? _reconnectTimer;
  int _retryCount = 0;

  Stream<WebSocketMessage> get messages => _messageController.stream;
  Stream<WebSocketStatus> get statusStream => _statusController.stream;

  Future<void> connect() async {
    // Demonstration: live updates come from the simulated farm.
    final demo = DemoMode.backend;
    if (demo != null) {
      _demoSubscription ??= demo.events.listen(
        (event) => _messageController.add(WebSocketMessage.fromJson(event)),
      );
      _statusController.add(WebSocketStatus.connected);
      return;
    }

    // Se já estiver conectando ou já tiver um canal ativo, ignora
    if (_isConnecting || _channel != null) {
      return;
    }

    _isConnecting = true;
    _shouldReconnect = true;

    if (_retryCount == 0) {
      _statusController.add(WebSocketStatus.connecting);
    } else {
      _statusController.add(WebSocketStatus.reconnecting);
    }

    // Cancela timer de reconexão se existir (evita spam)
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    try {
      // The handshake is authenticated with the access token, which expires
      // while the app is in background. Reconnecting forever with a dead
      // token never works, so renew it first.
      final refresh = _refresh;
      final expiry = await _store.getAccessTokenExpiry();
      final expired =
          expiry != null &&
          DateTime.now().isAfter(expiry.subtract(const Duration(seconds: 15)));
      // Without a stored expiry (session from an older app version), assume
      // an expired token after repeated handshake failures.
      if (refresh != null &&
          (expired || (expiry == null && _retryCount >= 2))) {
        final outcome = await refresh();
        if (outcome == RefreshOutcome.rejected) {
          debugPrint('WebSocket: sessão encerrada, sem reconexão');
          _isConnecting = false;
          _shouldReconnect = false;
          _statusController.add(WebSocketStatus.disconnected);
          return;
        }
      }

      final token = await _store.getAccessToken();
      if (token == null) {
        debugPrint('WebSocket: Erro - Token não encontrado');
        _isConnecting = false;
        _shouldReconnect = false; // Não tenta reconectar sem token
        _statusController.add(WebSocketStatus.disconnected);
        return;
      }

      // Only the scheme: replaceAll would also rewrite "http" inside a host.
      final baseUrl = ApiConfig.baseUrl.replaceFirst(RegExp('^http'), 'ws');
      final wsUrl = Uri.parse('$baseUrl/ws');

      debugPrint('WebSocket: Conectando em $wsUrl');

      if (kIsWeb) {
        _channel = WebSocketChannel.connect(wsUrl);
      } else {
        _channel = IOWebSocketChannel.connect(
          wsUrl,
          headers: {'Authorization': 'Bearer $token'},
          connectTimeout: const Duration(seconds: 5),
        );
      }

      // Aguarda handshake
      await _channel!.ready;

      _channel!.stream.listen(
        (data) {
          _onMessage(data);
        },
        onDone: () {
          debugPrint('WebSocket fechado');
          _cleanupAndReconnect();
        },
        onError: (error) {
          debugPrint('WebSocket erro no stream: $error');
          _cleanupAndReconnect();
        },
      );

      debugPrint('WebSocket conectado com sucesso');
      _retryCount = 0;
      _statusController.add(WebSocketStatus.connected);
    } catch (e) {
      debugPrint('WebSocket falha na conexão: $e');
      // _reconnect() does nothing while _isConnecting is set, and the
      // finally below runs only after it: without this the app never
      // retried after one failed attempt.
      _isConnecting = false;
      _cleanupAndReconnect();
    } finally {
      _isConnecting = false;
    }
  }

  void _cleanupAndReconnect() {
    _channel = null;
    // Se devemos reconectar, não emitimos disconnected imediatamente para evitar flicker na UI
    if (!_shouldReconnect) {
      _statusController.add(WebSocketStatus.disconnected);
    } else {
      _statusController.add(WebSocketStatus.reconnecting);
    }
    _reconnect();
  }

  void _onMessage(dynamic data) {
    try {
      final Map<String, dynamic> json = jsonDecode(data);
      final message = WebSocketMessage.fromJson(json);
      debugPrint(
        'WebSocket evento: type=${message.type}, '
        'device_uid=${message.deviceUid}, '
        'controller_uuid=${message.controllerUuid}, '
        'is_online=${message.isOnline}',
      );
      _messageController.add(message);
    } catch (e) {
      debugPrint('Erro ao processar mensagem WebSocket: $e');
    }
  }

  void _reconnect() {
    if (!_shouldReconnect ||
        _isConnecting ||
        (_reconnectTimer?.isActive ?? false)) {
      return;
    }

    _retryCount++;
    // Exponential backoff: 1s, 2s, 4s, 8s, até 30s
    final seconds = (1 << (_retryCount - 1)).clamp(1, 30);
    final delay = Duration(seconds: seconds);

    _reconnectTimer?.cancel();
    debugPrint(
      'WebSocket: Reconectando em $seconds segundos (tentativa $_retryCount)...',
    );

    _reconnectTimer = Timer(delay, () {
      connect();
    });
  }

  void disconnect() {
    debugPrint('WebSocket: Desconectando manual...');
    _demoSubscription?.cancel();
    _demoSubscription = null;
    _shouldReconnect = false;
    _retryCount = 0;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _channel?.sink.close(status.normalClosure);
    _channel = null;
    _isConnecting = false;
    _statusController.add(WebSocketStatus.disconnected);
  }

  void dispose() {
    disconnect();
    _messageController.close();
    _statusController.close();
  }
}
