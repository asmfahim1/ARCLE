import 'dart:async';

import 'package:flavor/core/services/secure_storage_service.dart';

/// Manages user authentication session, profile metadata, and tokens
/// inside encrypted storage via [SecureStorageService].
class SessionManager {
  SessionManager(this._storage);

  final SecureStorageService _storage;
  final StreamController<void> _sessionExpiredController =
      StreamController<void>.broadcast();
  bool _expiryDispatched = false;

  /// Emits whenever an authenticated session expires or fails token refresh.
  Stream<void> get onSessionExpired => _sessionExpiredController.stream;

  // Token getters backed by the hydrated encrypted cache.
  String? get accessToken => _storage.getString(StorageKeys.accessToken);
  String? get refreshToken => _storage.getString(StorageKeys.refreshToken);

  // Auth state flag
  bool get isAuthenticated =>
      _storage.getBoolValue(StorageKeys.isLoggedIn) &&
      (accessToken?.isNotEmpty ?? false);

  // User info
  String? get userId => _storage.getString(StorageKeys.userId);
  String? get userEmail => _storage.getString(StorageKeys.userEmail);
  String? get userName => _storage.getString(StorageKeys.userName);

  /// Save complete session after login.
  Future<void> saveSession({
    required String accessToken,
    String? refreshToken,
    String? userId,
    String? email,
    String? name,
  }) async {
    _expiryDispatched = false;
    await _storage.saveString(StorageKeys.accessToken, accessToken);
    if (refreshToken != null) {
      await _storage.saveString(StorageKeys.refreshToken, refreshToken);
    }
    if (userId != null) {
      await _storage.saveString(StorageKeys.userId, userId);
    }
    if (email != null) {
      await _storage.saveString(StorageKeys.userEmail, email);
    }
    if (name != null) {
      await _storage.saveString(StorageKeys.userName, name);
    }
    await _storage.saveBool(StorageKeys.isLoggedIn, true);
  }

  /// Get access token from cache or encrypted storage.
  Future<String?> getToken() async =>
      _storage.getString(StorageKeys.accessToken) ??
      await _storage.readAsync(StorageKeys.accessToken);

  /// Get refresh token from cache or encrypted storage.
  Future<String?> getRefreshToken() async =>
      _storage.getString(StorageKeys.refreshToken) ??
      await _storage.readAsync(StorageKeys.refreshToken);

  /// Update tokens after refresh.
  Future<void> updateTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    _expiryDispatched = false;
    await _storage.saveString(StorageKeys.accessToken, accessToken);
    if (refreshToken != null) {
      await _storage.saveString(StorageKeys.refreshToken, refreshToken);
    }
  }

  /// Clear only auth tokens (soft logout).
  Future<void> clearToken() async {
    await _storage.remove(StorageKeys.accessToken);
    await _storage.remove(StorageKeys.refreshToken);
    await _storage.saveBool(StorageKeys.isLoggedIn, false);
  }

  /// Clear entire session (full logout).
  Future<void> clearSession({bool expired = false}) async {
    await clearToken();
    await _storage.remove(StorageKeys.userId);
    await _storage.remove(StorageKeys.userEmail);
    await _storage.remove(StorageKeys.userName);
    if (expired) {
      notifySessionExpired();
    }
  }

  /// Notifies session listeners that the current session has expired.
  void notifySessionExpired() {
    if (_expiryDispatched || _sessionExpiredController.isClosed) {
      return;
    }
    _expiryDispatched = true;
    _sessionExpiredController.add(null);
  }

  /// Releases internal stream resources.
  Future<void> dispose() => _sessionExpiredController.close();

  /// Full logout preserving non-auth UI preferences.
  Future<void> logout() async {
    await clearSession();
    await _storage.clearExcept(const [
      StorageKeys.themeMode,
      StorageKeys.languageCode,
    ]);
  }
}
