import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypted local storage backed by [FlutterSecureStorage] with an
/// in-memory read cache hydrated via [init].
///
/// Always `await` [init] once during app startup (handled automatically in DI)
/// so synchronous reads (`getString`, `getBool`, etc.) reflect persisted data.
///
/// Note for iOS: Keychain items can survive app uninstall unless cleared
/// explicitly by application logic.
class SecureStorageService {
  SecureStorageService([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final Map<String, String> _cache = <String, String>{};
  bool _initialized = false;
  bool _recoveredFromError = false;

  /// Whether [init] has hydrated the in-memory cache from platform storage.
  bool get isInitialized => _initialized;

  /// Whether [init] recovered from a corrupted/unreadable keystore state.
  bool get recoveredFromError => _recoveredFromError;

  /// Loads all stored entries into the in-memory cache.
  ///
  /// Recovers gracefully if platform keystore decryption fails (e.g. backup
  /// restore or biometric key invalidation) so app startup cannot crash loop.
  Future<void> init() async {
    try {
      final entries = await _storage.readAll();
      _cache
        ..clear()
        ..addAll(entries);
      _recoveredFromError = false;
    } catch (_) {
      _recoveredFromError = true;
      _cache.clear();
      try {
        await _storage.deleteAll();
      } catch (_) {}
    } finally {
      _initialized = true;
    }
  }

  /// Writes or deletes a string value in encrypted storage and cache.
  Future<void> saveString(String key, String? value) async {
    if (value == null) {
      await remove(key);
      return;
    }
    _cache[key] = value;
    await _storage.write(key: key, value: value);
  }

  String? getString(String key) => _cache[key];

  String getStringValue(String key, {String defaultValue = ''}) =>
      _cache[key] ?? defaultValue;

  /// Reads directly from encrypted storage and refreshes the cache.
  Future<String?> readAsync(String key) async {
    final value = await _storage.read(key: key);
    if (value == null) {
      _cache.remove(key);
    } else {
      _cache[key] = value;
    }
    return value;
  }

  /// Writes or deletes an integer value.
  Future<void> saveInt(String key, int? value) =>
      saveString(key, value?.toString());

  int? getInt(String key) {
    final raw = _cache[key];
    return raw == null ? null : int.tryParse(raw);
  }

  int getIntValue(String key, {int defaultValue = 0}) =>
      getInt(key) ?? defaultValue;

  /// Writes a boolean value.
  Future<void> saveBool(String key, bool value) =>
      saveString(key, value ? 'true' : 'false');

  bool? getBool(String key) {
    final raw = _cache[key];
    if (raw == 'true') return true;
    if (raw == 'false') return false;
    return null;
  }

  bool getBoolValue(String key, {bool defaultValue = false}) =>
      getBool(key) ?? defaultValue;

  /// Writes or deletes a double value.
  Future<void> saveDouble(String key, double? value) =>
      saveString(key, value?.toString());

  double? getDouble(String key) {
    final raw = _cache[key];
    return raw == null ? null : double.tryParse(raw);
  }

  double getDoubleValue(String key, {double defaultValue = 0.0}) =>
      getDouble(key) ?? defaultValue;

  /// Writes or deletes a list of strings as JSON.
  Future<void> saveStringList(String key, List<String>? value) =>
      saveString(key, value == null ? null : jsonEncode(value));

  List<String>? getStringList(String key) {
    final raw = _cache[key];
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((item) => item.toString()).toList();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Writes or deletes a JSON map.
  Future<void> saveJson(String key, Map<String, dynamic>? value) =>
      saveString(key, value == null ? null : jsonEncode(value));

  Map<String, dynamic>? getJson(String key) {
    final raw = _cache[key];
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  bool containsKey(String key) => _cache.containsKey(key);

  Set<String> get keys => _cache.keys.toSet();

  /// Removes a single key from encrypted storage and cache.
  Future<void> remove(String key) async {
    _cache.remove(key);
    await _storage.delete(key: key);
  }

  /// Deletes all keys from encrypted storage and clears the cache.
  Future<void> clear() async {
    _cache.clear();
    await _storage.deleteAll();
  }

  /// Clears all entries except those listed in [preservedKeys].
  Future<void> clearExcept(Iterable<String> preservedKeys) async {
    final preserved = <String, String>{};
    for (final key in preservedKeys) {
      var value = _cache[key];
      if (value == null && !_initialized) {
        try {
          value = await readAsync(key);
        } catch (_) {}
      }
      if (value != null) {
        preserved[key] = value;
      }
    }
    await clear();
    for (final entry in preserved.entries) {
      await saveString(entry.key, entry.value);
    }
  }
}

/// Centralized storage keys to prevent typos across services and features.
class StorageKeys {
  static const String accessToken = 'access_token';
  static const String refreshToken = 'refresh_token';
  static const String userId = 'user_id';
  static const String userEmail = 'user_email';
  static const String userName = 'user_name';
  static const String isLoggedIn = 'is_logged_in';
  static const String isFirstLaunch = 'is_first_launch';
  static const String onboardingCompleted = 'onboarding_completed';
  static const String themeMode = 'theme_mode';
  static const String languageCode = 'language_code';
  static const String fcmToken = 'fcm_token';
  static const String lastSyncTime = 'last_sync_time';
  static const String lastRoute = 'last_route';
}
