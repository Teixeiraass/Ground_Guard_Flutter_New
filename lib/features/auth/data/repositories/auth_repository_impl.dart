import '../../domain/repositories/auth_repository.dart';
import '../datasource/auth_remote_datasource.dart';
import '../models/login_request.dart';
import '../models/login_response.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/storage/token_store.dart';
import '../../../../core/network/token_refresher.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/device/device_metadata_service.dart';
import 'package:dio/dio.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remoteDataSource;
  final TokenStore _store;
  final TokenRefresher? _refresher;

  AuthRepositoryImpl(
    this._remoteDataSource, {
    TokenStore store = const SecureTokenStore(),
    TokenRefresher? refresher,
  }) : _store = store,
       _refresher = refresher;

  Future<void> _saveLogin(LoginResponse response) async {
    await _store.saveSession(
      accessToken: response.accessToken,
      refreshToken: response.refreshToken,
      sessionId: response.sessionId,
      accessTokenExpiresAt: response.accessTokenExpiresAt,
    );
    await SecureStorageService.saveUser(response.user);
  }

  @override
  Future<LoginResponse> login(String email, String password) async {
    try {
      final device = await DeviceMetadataService.collect();
      final request = LoginRequest(
        email: email,
        password: password,
        device: device,
      );
      final response = await _remoteDataSource.login(request);

      await _saveLogin(response);

      return response;
    } on DioException catch (e) {
      // A 401 here is a wrong email or password, not an expired session.
      if (e.response?.statusCode == 401) {
        throw ApiException('Email ou senha incorretos.', 401);
      }
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<void> register({
    required String username,
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      await _remoteDataSource.register({
        'username': username,
        'full_name': fullName,
        'email': email,
        'password': password,
      });
    } on DioException catch (e) {
      final data = e.response?.data;
      if (e.response?.statusCode == 409 &&
          data is Map &&
          data['code'] == 'username_taken') {
        throw ApiException('Este nome de usuário já está em uso.', 409);
      }
      throw ApiException.fromDioError(e);
    }
  }

  /// Revokes the session on the server and only then forgets the tokens.
  /// Clearing first (the old order) left nothing to authenticate the revoke
  /// with, so "Sair" never reached the API and the refresh token stayed
  /// valid. Local cleanup always happens, even offline.
  @override
  Future<void> logout() async {
    try {
      await _revokeSession().timeout(const Duration(seconds: 6));
    } catch (_) {
      // Best effort: the user is logged out locally regardless.
    } finally {
      await _store.clear();
    }
  }

  Future<void> _revokeSession() async {
    var sessionId = await _store.getSessionId();
    if (sessionId == null || sessionId.isEmpty) return;

    try {
      await _remoteDataSource.logout(sessionId);
    } on DioException catch (e) {
      // Access token expired: renew once (which also replaces the session
      // id) and revoke the session that is actually live now.
      final refresher = _refresher;
      if (e.response?.statusCode != 401 || refresher == null) return;
      if (await refresher.refresh() != RefreshOutcome.refreshed) return;

      sessionId = await _store.getSessionId();
      if (sessionId == null || sessionId.isEmpty) return;
      await _remoteDataSource.logout(sessionId);
    }
  }

  @override
  Future<bool> hasDevices() async {
    // This could be moved to a DevicesRepository if appropriate,
    // but adding it here as per the interface requirement.
    return false; // Default or actual implementation
  }

  @override
  Future<LoginResponse> oauthLogin(String provider, String idToken) async {
    try {
      final device = await DeviceMetadataService.collect();
      final response = await _remoteDataSource.oauthLogin(
        provider,
        idToken,
        device: device,
      );

      await _saveLogin(response);

      return response;
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    try {
      await _remoteDataSource.requestPasswordReset(email);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
