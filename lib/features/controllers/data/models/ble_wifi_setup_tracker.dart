import 'dart:async';

import 'ble_controller_payloads.dart';

/// Wi-Fi rules the controller enforces (WPA2 passphrase length; open
/// networks are refused). Checked in the form so the user gets the reason
/// before anything is sent over Bluetooth.
String? validateWifiPassword(String password) {
  if (password.isEmpty) {
    return 'Informe a senha do Wi-Fi. Redes abertas (sem senha) não são aceitas.';
  }
  if (password.length < 8 || password.length > 63) {
    return 'A senha do Wi-Fi deve ter entre 8 e 63 caracteres.';
  }
  return null;
}

/// What to tell the user for an `{"status":"error","reason":...}` reply.
String bleSetupErrorMessage(String? reason) {
  switch (reason) {
    case 'wifi_failed':
      return 'Não foi possível conectar nesse Wi-Fi. Confira o nome e a senha.';
    case 'api_unreachable':
      return 'A controladora conectou no Wi-Fi mas não alcançou o servidor.';
    case 'invalid_wifi_credentials':
      return 'Wi-Fi inválido: a senha deve ter entre 8 e 63 caracteres e '
          'redes abertas não são aceitas.';
    case 'missing_user_id':
      return 'Não foi possível identificar o usuário autenticado.';
    default:
      return 'Wi-Fi rejeitado pela controladora. Verifique o SSID e a senha.';
  }
}

/// Progress text for the controller's intermediate statuses.
String bleSetupProgressMessage(String status) {
  switch (status) {
    case 'connecting':
      return 'Testando o Wi-Fi…';
    case 'receiving':
      return 'Enviando configuração Wi-Fi...';
    default:
      return 'Aguardando a controladora…';
  }
}

/// Follows the controller's replies after the Wi-Fi credentials are written.
///
/// The controller only answers `saved` after it joined the Wi-Fi and
/// registered itself with the API, which can take ~30s. Until then it
/// reports intermediate statuses that must not be mistaken for a result.
/// The secrets travel only in the `saved` notification: a later read shows
/// `done`, so seeing `done` without having received `saved` means the
/// notification was lost and the pairing has to be redone.
class BleWifiSetupTracker {
  static const _intermediate = {'receiving', 'connecting', 'ready'};

  final void Function(String message)? onProgress;
  final Duration doneGrace;
  final _completer = Completer<BleControllerSavedPayload>();
  Timer? _doneTimer;

  BleWifiSetupTracker({
    this.onProgress,
    this.doneGrace = const Duration(seconds: 2),
  });

  Future<BleControllerSavedPayload> get result => _completer.future;
  bool get isFinished => _completer.isCompleted;

  void onMessage(Map<String, dynamic> json) {
    if (isFinished) return;
    final payload = BleControllerSavedPayload.fromJson(json);
    final status = payload.status.toLowerCase();

    if (status == 'saved') {
      _doneTimer?.cancel();
      _completer.complete(payload);
    } else if (status == 'error') {
      _fail(bleSetupErrorMessage(payload.reason));
    } else if (status == 'done') {
      // The `saved` notification may still be in flight behind this read.
      _doneTimer ??= Timer(doneGrace, () {
        _fail(
          'A controladora concluiu a configuração, mas o app não recebeu a '
          'confirmação. Refaça o pareamento.',
        );
      });
    } else if (_intermediate.contains(status)) {
      onProgress?.call(bleSetupProgressMessage(status));
    }
    // Anything else is ignored: keep waiting for a final status.
  }

  void timeout() => _fail(
    'A controladora demorou demais para confirmar o Wi-Fi. Tente de novo.',
  );

  /// Ends the wait with [message] (the secure session broke, the link
  /// dropped...).
  void fail(String message) => _fail(message);

  void _fail(String message) {
    _doneTimer?.cancel();
    if (!isFinished) _completer.completeError(Exception(message));
  }

  void dispose() => _doneTimer?.cancel();
}
