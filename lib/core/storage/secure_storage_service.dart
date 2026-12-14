import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:ground_guard_app/features/user/data/models/user_model.dart';

class SecureStorageService {
  static const _storage = FlutterSecureStorage();

  static Future<void> saveAccessToken(String token) async {
    await _storage.write(key: 'access_token', value: token);
  }

  static Future<void> saveRefreshToken(String token) async {
    await _storage.write(key: 'refresh_token', value: token);
  }

  static Future<void> saveSessionId(String sessionId) async {
    await _storage.write(key: 'session_id', value: sessionId);
  }

  static Future<void> saveAccessTokenExpiry(DateTime? expiresAt) async {
    if (expiresAt == null) {
      await _storage.delete(key: 'access_token_expires_at');
      return;
    }
    await _storage.write(
      key: 'access_token_expires_at',
      value: expiresAt.toUtc().toIso8601String(),
    );
  }

  static Future<DateTime?> getAccessTokenExpiry() async {
    final raw = await _storage.read(key: 'access_token_expires_at');
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static Future<void> saveUser(UserModel user) async {
    await _storage.write(key: 'user_data', value: jsonEncode(user.toJson()));
  }

  static Future<String?> getAccessToken() async {
    return _storage.read(key: 'access_token');
  }

  static Future<String?> getRefreshToken() async {
    return _storage.read(key: 'refresh_token');
  }

  static Future<String?> getSessionId() async {
    return _storage.read(key: 'session_id');
  }

  static Future<UserModel?> getUser() async {
    final data = await _storage.read(key: 'user_data');
    if (data == null) return null;
    try {
      return UserModel.fromJson(jsonDecode(data));
    } catch (e) {
      return null;
    }
  }

  static Future<void> clear() async {
    await _storage.deleteAll();
  }

  static Future<void> setBiometricsEnabled(bool enabled) async {
    await _storage.write(key: 'biometrics_enabled', value: enabled.toString());
  }

  static Future<bool> isBiometricsEnabled() async {
    final enabled = await _storage.read(key: 'biometrics_enabled');
    return enabled == 'true';
  }
}
