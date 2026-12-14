import 'package:dio/dio.dart';
import 'package:ground_guard_app/core/network/auth_interceptor.dart';
import '../../../../core/device/device_metadata_service.dart';
import '../models/login_request.dart';
import '../models/login_response.dart';

abstract class AuthRemoteDataSource {
  Future<LoginResponse> login(LoginRequest request);
  Future<void> register(Map<String, dynamic> userData);
  Future<void> logout(String sessionId);
  Future<LoginResponse> oauthLogin(
    String provider,
    String idToken, {
    DeviceMetadata device = DeviceMetadata.empty,
  });
  Future<void> requestPasswordReset(String email);
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final Dio _dio;

  AuthRemoteDataSourceImpl(this._dio);

  @override
  Future<LoginResponse> login(LoginRequest request) async {
    try {
      final response = await _dio.post('/users/login', data: request.toJson());
      return LoginResponse.fromJson(response.data);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<LoginResponse> oauthLogin(
    String provider,
    String idToken, {
    DeviceMetadata device = DeviceMetadata.empty,
  }) async {
    try {
      final response = await _dio.post(
        '/users/oauth/$provider',
        data: {'id_token': idToken, ...device.toJson()},
      );
      return LoginResponse.fromJson(response.data);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<void> register(Map<String, dynamic> userData) async {
    try {
      await _dio.post('/users', data: userData);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<void> logout(String sessionId) async {
    try {
      // No automatic renewal: it would replace the session named in the
      // body. The repository renews and retries with the new session id.
      await _dio.post(
        '/users/logout',
        data: {'session_id': sessionId},
        options: Options(extra: {kAuthNoRefresh: true}),
      );
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    try {
      await _dio.post('/password-reset/request', data: {'email': email});
    } catch (e) {
      rethrow;
    }
  }
}
