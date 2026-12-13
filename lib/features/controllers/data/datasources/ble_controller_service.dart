import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';
import '../ble/gg_ble_channel.dart';
import '../ble/gg_ble_protocol.dart';
import '../models/ble_controller_payloads.dart';
import '../models/ble_wifi_setup_tracker.dart';

class BleControllerService {
  final FlutterReactiveBle _ble = FlutterReactiveBle();

  static final Uuid serviceUuid = Uuid.parse(
    '7b5e0001-4b37-4f0d-9c2e-8f6f7c0d1001',
  );
  static final Uuid characteristicUuid = Uuid.parse(
    '7b5e0002-4b37-4f0d-9c2e-8f6f7c0d1001',
  );

  StreamSubscription<DiscoveredDevice>? _scanSubscription;
  StreamSubscription<ConnectionStateUpdate>? _connectionSubscription;
  String? _connectedDeviceId;
  GgBleChannel? _channel;

  String? get connectedDeviceId => _connectedDeviceId;

  /// Solicita permissões necessárias no Android e iOS
  Future<bool> requestPermissions() async {
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.location,
      ].request();

      final scanGranted = statuses[Permission.bluetoothScan]?.isGranted ?? true;
      final connectGranted =
          statuses[Permission.bluetoothConnect]?.isGranted ?? true;
      final locationGranted = statuses[Permission.location]?.isGranted ?? true;

      return scanGranted && connectGranted && locationGranted;
    } else if (Platform.isIOS) {
      final bluetoothStatus = await Permission.bluetooth.request();
      return bluetoothStatus.isGranted;
    }
    return true;
  }

  /// Inicia o scan BLE filtrando pelo Service UUID
  Stream<DiscoveredDevice> scanForControllers() {
    _scanSubscription?.cancel();

    final controller = StreamController<DiscoveredDevice>.broadcast();

    _scanSubscription = _ble
        .scanForDevices(
          withServices: [serviceUuid],
          scanMode: ScanMode.lowLatency,
        )
        .listen(
          (device) {
            if (!controller.isClosed) {
              controller.add(device);
            }
          },
          onError: (error) {
            if (!controller.isClosed) {
              controller.addError(Exception('Erro no scan BLE: $error'));
            }
          },
        );

    return controller.stream;
  }

  /// Para o scan BLE
  Future<void> stopScan() async {
    await _scanSubscription?.cancel();
    _scanSubscription = null;
  }

  /// Conecta ao dispositivo BLE selecionado
  Future<void> connectToDevice(
    String deviceId, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    await stopScan();
    await disconnectAndCleanup();

    final completer = Completer<void>();

    _connectionSubscription = _ble
        .connectToDevice(id: deviceId, connectionTimeout: timeout)
        .listen(
          (stateUpdate) {
            if (stateUpdate.connectionState ==
                DeviceConnectionState.connected) {
              _connectedDeviceId = deviceId;
              if (!completer.isCompleted) {
                completer.complete(_negotiateMtu(deviceId));
              }
            } else if (stateUpdate.connectionState ==
                DeviceConnectionState.disconnected) {
              if (!completer.isCompleted) {
                completer.completeError(
                  Exception('Falha ao conectar à controladora via BLE.'),
                );
              }
            }
          },
          onError: (error) {
            if (!completer.isCompleted) {
              completer.completeError(Exception('Erro de conexão BLE: $error'));
            }
          },
        );

    return completer.future.timeout(
      timeout,
      onTimeout: () {
        disconnectAndCleanup();
        throw Exception('Timeout ao conectar à controladora via BLE.');
      },
    );
  }

  /// Android começa com MTU de 23 bytes (20 úteis), menor que os blocos de
  /// 150 bytes do protocolo de pareamento. iOS já negocia sozinho.
  Future<void> _negotiateMtu(String deviceId) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final mtu = await _ble.requestMtu(deviceId: deviceId, mtu: 247);
      debugPrint('BLE MTU negociado: $mtu');
    } catch (e) {
      debugPrint('BLE MTU não negociado: $e');
    }
  }

  /// Lê a característica BLE e interpreta o JSON inicial ("status": "ready")
  Future<BleControllerReadyPayload> readReadyPayload(String deviceId) async {
    final characteristic = QualifiedCharacteristic(
      serviceId: serviceUuid,
      characteristicId: characteristicUuid,
      deviceId: deviceId,
    );

    try {
      final bytes = await _ble
          .readCharacteristic(characteristic)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () =>
                throw Exception('Timeout ao ler dados da controladora.'),
          );

      final jsonString = utf8.decode(bytes);

      final Map<String, dynamic> jsonMap = json.decode(jsonString);
      final payload = BleControllerReadyPayload.fromJson(jsonMap);

      if (payload.deviceUid.isEmpty) {
        throw Exception('device_uid ausente na resposta da controladora.');
      }

      return payload;
    } on FormatException catch (e) {
      throw Exception(
        'JSON inválido retornado pela controladora: ${e.message}',
      );
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Falha ao ler característica da controladora: $e');
    }
  }

  /// Checks that the connected peripheral is the controller of [label]
  /// and opens the encrypted session with it.
  ///
  /// Advertising our service proves nothing: any device can do that. What
  /// identifies the controller is answering the handshake with the pairing
  /// code printed on its label, which never travels over Bluetooth. Nothing
  /// secret is sent before that check passes.
  Future<void> openSecureSession({
    required String deviceId,
    required BleControllerReadyPayload ready,
    required PairingLabel label,
  }) async {
    if (ready.deviceUid != label.deviceUid) {
      throw const GgBleException(
        'Este aparelho não é a controladora do código lido.',
      );
    }
    if (!ready.supportsSecurePairing) {
      throw const GgBleException(
        'Atualize o firmware da controladora: esta versão não suporta o '
        'pareamento seguro.',
      );
    }

    final characteristic = QualifiedCharacteristic(
      serviceId: serviceUuid,
      characteristicId: characteristicUuid,
      deviceId: deviceId,
    );

    await _channel?.close();
    final channel = _channel = GgBleChannel(
      notifications: _ble.subscribeToCharacteristic(characteristic),
      write: (chunk) => _ble
          .writeCharacteristicWithResponse(characteristic, value: chunk)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => throw const GgBleException(
              'Timeout ao enviar dados para a controladora.',
            ),
          ),
    );
    try {
      await channel.open(label);
    } catch (_) {
      await channel.close();
      _channel = null;
      rethrow;
    }
  }

  /// How long the controller may take to join the Wi-Fi, register with the
  /// API and answer `saved`.
  static const wifiSetupTimeout = Duration(seconds: 45);

  /// Envia SSID e senha do Wi-Fi pela sessão cifrada e aguarda a
  /// controladora confirmar com `saved` (ela só confirma depois de testar o
  /// Wi-Fi e se registrar na API). [onProgress] recebe textos de andamento
  /// para a tela. Exige [openSecureSession] antes.
  Future<BleControllerSavedPayload> sendWifiSetupAndConfirm({
    required String wifiSsid,
    required String wifiPassword,
    void Function(String message)? onProgress,
  }) async {
    final channel = _channel;
    if (channel == null || !channel.isOpen) {
      throw const GgBleException(
        'A sessão segura com a controladora não está aberta. '
        'Refaça o pareamento.',
      );
    }

    final tracker = BleWifiSetupTracker(onProgress: onProgress);
    Timer? timeoutTimer;

    // Replies are never logged: `saved` carries the controller's secrets.
    // Only messages authenticated by the session reach the tracker.
    final subscription = channel.messages.listen(
      tracker.onMessage,
      onError: (Object e) => tracker.fail(
        e is GgBleException
            ? e.message
            : 'A conexão Bluetooth com a controladora caiu.',
      ),
    );

    try {
      await channel.send(
        BleWifiSetupPayload(
          wifiSsid: wifiSsid,
          wifiPassword: wifiPassword,
        ).toJson(),
      );
      onProgress?.call(bleSetupProgressMessage('connecting'));
      timeoutTimer = Timer(wifiSetupTimeout, tracker.timeout);

      return await tracker.result;
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Erro na comunicação Wi-Fi com a controladora.');
    } finally {
      timeoutTimer?.cancel();
      tracker.dispose();
      await subscription.cancel();
    }
  }

  /// Cancela o scan, desconecta e limpa todos os recursos em qualquer fluxo
  Future<void> disconnectAndCleanup() async {
    await stopScan();
    await _channel?.close();
    _channel = null;
    await _connectionSubscription?.cancel();
    _connectionSubscription = null;
    _connectedDeviceId = null;
  }
}
