import 'package:dio/dio.dart';
import '../../../../core/util/path_segments.dart';
import '../../domain/repositories/controllers_repository.dart';
import '../datasources/controllers_remote_datasource.dart';
import '../models/controller_device_model.dart';
import '../../../../core/network/api_exception.dart';

class ControllersRepositoryImpl implements ControllersRepository {
  final ControllersRemoteDataSource _remoteDataSource;

  static const claimNotReadyRetries = 6;
  final Duration _claimRetryDelay;

  ControllersRepositoryImpl(
    this._remoteDataSource, {
    Duration claimRetryDelay = const Duration(seconds: 2),
  }) : _claimRetryDelay = claimRetryDelay;

  @override
  Future<List<ControllerDeviceModel>> getControllers() async {
    try {
      final List<dynamic> data = await _remoteDataSource.getControllers();
      return data.map((json) => ControllerDeviceModel.fromJson(json)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<ControllerDeviceModel> registerController({
    required String name,
    required String bluetoothMacAddress,
  }) async {
    try {
      final data = await _remoteDataSource.registerController(
        name: name,
        bluetoothMacAddress: bluetoothMacAddress,
      );
      return ControllerDeviceModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<ControllerDeviceModel> registerBleController({
    required String deviceUid,
    required String name,
    required String firmwareVersion,
    required String firmwareBuild,
  }) async {
    try {
      final data = await _remoteDataSource.registerBleController(
        deviceUid: deviceUid,
        name: name,
        firmwareVersion: firmwareVersion,
        firmwareBuild: firmwareBuild,
      );
      return ControllerDeviceModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// Right after provisioning the controller may not have reached the API
  /// yet to register its proof of possession. The API answers 409
  /// `claim_not_ready` until it does, so the claim is retried a few times.
  @override
  Future<ControllerDeviceModel> claimController(
    String deviceUid, {
    required String mqttPassword,
    required String claimToken,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final data = await _remoteDataSource.claimController(
          deviceUid,
          mqttPassword: mqttPassword,
          claimToken: claimToken,
        );
        return ControllerDeviceModel.fromJson(data);
      } on InvalidPathValueException catch (e) {
        throw Exception(e.message);
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        final body = e.response?.data;
        final code = body is Map ? body['code'] : null;

        if (status == 409 && code == 'claim_not_ready') {
          if (attempt < claimNotReadyRetries) {
            await Future<void>.delayed(_claimRetryDelay);
            continue;
          }
          throw Exception(
            'A controladora ainda não se conectou à internet. '
            'Confira o Wi-Fi informado e tente de novo.',
          );
        }
        if (status == 403 && code == 'claim_token_invalid') {
          throw Exception(
            'Não foi possível comprovar a posse da controladora. '
            'Refaça o pareamento.',
          );
        }
        if (status == 409) {
          throw Exception('Controladora já vinculada a outro usuário.');
        }
        throw ApiException.fromDioError(e);
      }
    }
  }

  @override
  Future<ControllerDeviceModel> triggerPairing(String deviceUid) async {
    try {
      final data = await _remoteDataSource.triggerPairing(deviceUid);
      return ControllerDeviceModel.fromJson(data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 409) {
        throw Exception('Controladora já vinculada a outro usuário.');
      }
      if (e.response?.statusCode == 404) {
        throw Exception(
          'Controladora não encontrada. Ela já conectou ao Wi-Fi?',
        );
      }
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<void> updateControllerName(String uuid, String name) async {
    try {
      await _remoteDataSource.updateControllerName(uuid, name);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<void> unlinkController(String uuid) async {
    try {
      await _remoteDataSource.unlinkController(uuid);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
