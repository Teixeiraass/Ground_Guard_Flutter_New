import '../../../../core/util/path_segments.dart';

class BleControllerReadyPayload {
  final String status;
  final String deviceUid;
  final String deviceName;
  final String firmwareVersion;
  final String firmwareBuild;

  /// Whether the firmware speaks the encrypted pairing protocol
  /// (`"sec":1`). Without it the app sends nothing to the controller.
  final bool supportsSecurePairing;

  BleControllerReadyPayload({
    required this.status,
    required this.deviceUid,
    required this.deviceName,
    required this.firmwareVersion,
    required this.firmwareBuild,
    this.supportsSecurePairing = false,
  });

  factory BleControllerReadyPayload.fromJson(Map<String, dynamic> json) {
    final rawUid = (json['device_uid'] ?? json['deviceUid'] ?? '')
        .toString()
        .trim();
    if (rawUid.isEmpty) {
      throw const FormatException(
        'O campo device_uid está ausente ou vazio na resposta BLE.',
      );
    }
    // The peripheral is untrusted and this value ends up in API paths:
    // only a real hardware id (12 hex digits) is accepted.
    final deviceUid = normalizeHardwareUid(rawUid);
    if (deviceUid == null) {
      throw const FormatException(
        'O aparelho informou um identificador inválido. '
        'Ele não parece ser uma controladora Ground Guard.',
      );
    }

    final defaultName = 'ground_guard_$deviceUid';
    final name = (json['device_name'] ?? json['deviceName'] ?? defaultName)
        .toString()
        .trim();

    return BleControllerReadyPayload(
      status: (json['status'] ?? '').toString(),
      deviceUid: deviceUid,
      deviceName: name.isEmpty ? defaultName : name,
      firmwareVersion:
          (json['firmware_version'] ?? json['firmwareVersion'] ?? '1.0.0')
              .toString(),
      firmwareBuild: (json['firmware_build'] ?? json['firmwareBuild'] ?? '1')
          .toString(),
      supportsSecurePairing: json['sec'] == 1,
    );
  }
}

class BleWifiSetupPayload {
  final String wifiSsid;
  final String wifiPassword;

  BleWifiSetupPayload({required this.wifiSsid, required this.wifiPassword});

  /// Only ever sent inside the encrypted session.
  Map<String, dynamic> toJson() {
    return {'ssid': wifiSsid, 'password': wifiPassword};
  }
}

class BleControllerSavedPayload {
  final String status;
  final String deviceUid;
  final String? reason;

  /// Senha do broker MQTT gerada pela controladora (firmware novo). Vai só
  /// para a API no claim; nunca é guardada no app.
  final String? mqttPassword;

  /// Prova de posse gerada pela controladora (firmware novo). A API só
  /// aceita o vínculo de quem apresenta este token, que só sai do aparelho
  /// pelo Bluetooth. Também vai só para a API; nunca é guardado nem logado.
  final String? claimToken;

  BleControllerSavedPayload({
    required this.status,
    required this.deviceUid,
    this.reason,
    this.mqttPassword,
    this.claimToken,
  });

  factory BleControllerSavedPayload.fromJson(Map<String, dynamic> json) {
    return BleControllerSavedPayload(
      status: (json['status'] ?? '').toString(),
      deviceUid: (json['device_uid'] ?? json['deviceUid'] ?? '').toString(),
      reason: json['reason'] as String?,
      mqttPassword: _secret(json['mqtt_password']),
      claimToken: _secret(json['claim_token']),
    );
  }

  static final _secretPattern = RegExp(r'^[A-Za-z0-9_-]{24,128}$');

  /// Anything that isn't a well-formed secret is treated as absent, so a
  /// malformed value from the peripheral never reaches the API.
  static String? _secret(dynamic value) =>
      value is String && _secretPattern.hasMatch(value) ? value : null;

  /// Firmware antigo não envia as credenciais; sem elas a API recusa o
  /// vínculo.
  bool get hasClaimCredentials => mqttPassword != null && claimToken != null;

  bool get isSaved => status.toLowerCase() == 'saved';
  bool get isMissingUserIdError => reason == 'missing_user_id';
}
