import 'secure_storage_service.dart';

/// Where the session tokens live. An interface so the auth flow (interceptor,
/// refresher, logout) can be unit-tested without the platform keystore.
abstract class TokenStore {
  Future<String?> getAccessToken();
  Future<String?> getRefreshToken();
  Future<String?> getSessionId();
  Future<DateTime?> getAccessTokenExpiry();

  /// Persists a full token set. The API rotates the refresh token on every
  /// renewal, so all of them are always written together.
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String sessionId,
    DateTime? accessTokenExpiresAt,
  });

  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  const SecureTokenStore();

  @override
  Future<String?> getAccessToken() => SecureStorageService.getAccessToken();

  @override
  Future<String?> getRefreshToken() => SecureStorageService.getRefreshToken();

  @override
  Future<String?> getSessionId() => SecureStorageService.getSessionId();

  @override
  Future<DateTime?> getAccessTokenExpiry() =>
      SecureStorageService.getAccessTokenExpiry();

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String sessionId,
    DateTime? accessTokenExpiresAt,
  }) async {
    await SecureStorageService.saveAccessToken(accessToken);
    await SecureStorageService.saveRefreshToken(refreshToken);
    await SecureStorageService.saveSessionId(sessionId);
    await SecureStorageService.saveAccessTokenExpiry(accessTokenExpiresAt);
  }

  @override
  Future<void> clear() => SecureStorageService.clear();
}
