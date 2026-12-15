import '../../state_management.dart';

class ServicesTemplates {
  static String secureStorageService(StateManagement state) => '''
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
''';

  static String sessionManager(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@lazySingleton\n'
        : '';
    return '''
import 'dart:async';

${injectableImport}import 'secure_storage_service.dart';

/// Manages user authentication session, profile metadata, and tokens
/// inside encrypted storage via [SecureStorageService].
${injectableAnno}class SessionManager {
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
''';
  }

  static String errorReporter() => '''
import 'package:flutter/foundation.dart';

import '../utils/logger.dart';

/// Abstraction for reporting runtime and Flutter framework errors.
///
/// Ships with a zero-dependency [DebugErrorReporter] so apps avoid telemetry
/// lock-in until ready; replace the binding in DI to integrate Crashlytics/Sentry.
abstract interface class ErrorReporter {
  /// Records an unhandled async or platform error with optional context.
  void recordError(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    Map<String, Object?>? context,
    bool fatal = false,
  });

  /// Records a Flutter framework or widget build error.
  void recordFlutterError(FlutterErrorDetails details);

  /// Records a diagnostic breadcrumb for tracing user flows.
  void logBreadcrumb(String message, {Map<String, Object?>? data});
}

/// Default console-backed [ErrorReporter] routed through [AppLogger].
class DebugErrorReporter implements ErrorReporter {
  const DebugErrorReporter();

  @override
  void recordError(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    Map<String, Object?>? context,
    bool fatal = false,
  }) {
    final prefix = fatal ? '[FATAL] ' : '';
    final ctx =
        context == null || context.isEmpty ? '' : ' context=\$context';
    AppLogger.error(
      '\$prefix\${reason ?? 'Unhandled error'}\$ctx',
      error: error,
      stackTrace: stackTrace,
      tag: 'ErrorReporter',
    );
  }

  @override
  void recordFlutterError(FlutterErrorDetails details) {
    FlutterError.presentError(details);
    AppLogger.error(
      'FlutterError: \${details.exceptionAsString()}',
      error: details.exception,
      stackTrace: details.stack,
      tag: 'ErrorReporter',
    );
  }

  @override
  void logBreadcrumb(String message, {Map<String, Object?>? data}) {
    AppLogger.debug(message, tag: 'Breadcrumb', data: data);
  }
}
''';

  static String permissionService(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@lazySingleton\n'
        : '';
    return '''
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
$injectableImport

$injectableAnno
class PermissionService {
  bool get _isWeb => kIsWeb;
  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;
  bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;
  bool get _isMacOS => defaultTargetPlatform == TargetPlatform.macOS;

  bool get supportsNotifications => !_isWeb && (_isAndroid || _isIOS || _isMacOS);
  bool get supportsStoragePermission => !_isWeb && _isAndroid;
  bool get supportsPhotosPermission => !_isWeb && (_isIOS || _isMacOS);

  // Camera permissions
  Future<bool> hasCamera() async {
    if (_isWeb) return false;
    return Permission.camera.isGranted;
  }
  
  Future<bool> requestCamera() async {
    if (_isWeb) return false;
    final status = await Permission.camera.request();
    return status.isGranted;
  }

  // Notification permissions
  Future<bool> hasNotifications() async {
    if (!supportsNotifications) return false;
    return Permission.notification.isGranted;
  }
  
  Future<bool> requestNotifications() async {
    if (!supportsNotifications) return false;
    final status = await Permission.notification.request();
    return status.isGranted;
  }

  // Storage permissions
  Future<bool> hasStorage() async {
    if (supportsStoragePermission) {
      return Permission.storage.isGranted;
    }
    if (supportsPhotosPermission) {
      return hasPhotos();
    }
    return false;
  }
  
  Future<bool> requestStorage() async {
    if (supportsPhotosPermission) {
      return requestPhotos();
    }
    if (!supportsStoragePermission) return false;

    final status = await Permission.storage.request();
    if (status.isPermanentlyDenied) {
      return false;
    }
    return status.isGranted;
  }

  // Location permissions
  Future<bool> hasLocation() async {
    if (_isWeb) return false;
    return Permission.locationWhenInUse.isGranted;
  }
  
  Future<bool> requestLocation() async {
    if (_isWeb) return false;
    final status = await Permission.locationWhenInUse.request();
    return status.isGranted;
  }

  // Microphone permissions
  Future<bool> hasMicrophone() async {
    if (_isWeb) return false;
    return Permission.microphone.isGranted;
  }
  
  Future<bool> requestMicrophone() async {
    if (_isWeb) return false;
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  // Photos/Gallery permissions
  Future<bool> hasPhotos() async {
    if (!supportsPhotosPermission) return false;
    return Permission.photos.isGranted;
  }
  
  Future<bool> requestPhotos() async {
    if (!supportsPhotosPermission) return false;
    final status = await Permission.photos.request();
    return status.isGranted;
  }

  // Request multiple permissions at once
  Future<Map<Permission, bool>> requestMultiple(List<Permission> permissions) async {
    if (_isWeb) {
      return {
        for (final permission in permissions) permission: false,
      };
    }
    final statuses = await permissions.request();
    return statuses.map((key, value) => MapEntry(key, value.isGranted));
  }

  // Open app settings (when permission permanently denied)
  Future<bool> openSettings() => openAppSettings();
  
  // Permission status check
  Future<PermissionStatus> checkStatus(Permission permission) => permission.status;
}
''';
  }

  static String notificationService(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@lazySingleton\n'
        : '';
    return '''
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
$injectableImport
/// Comprehensive notification service for local and scheduled notifications.
/// 
/// Usage:
/// ```dart
/// await notificationService.init();
/// await notificationService.show(title: 'Hello', body: 'World');
/// await notificationService.scheduleAt(title: 'Reminder', body: 'Time!', scheduledAt: time);
/// ```
$injectableAnno
class NotificationService {
  NotificationService(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;
  
  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  void Function(String? payload)? _onNotificationTapped;
  
  static const String defaultChannel = 'default';
  static const String reminderChannel = 'reminders';
  
  int _notificationIdCounter = 0;
  int get _nextId => ++_notificationIdCounter;

  Future<void> init({void Function(String? payload)? onNotificationTapped}) async {
    _onNotificationTapped = onNotificationTapped;
    if (!isSupportedPlatform) return;

    tz.initializeTimeZones();
    
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );
    
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: _onNotificationResponse,
    );
    
    await _createChannels();
  }
  
  Future<void> _createChannels() async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          defaultChannel,
          'General Notifications',
          description: 'General app notifications',
          importance: Importance.high,
        ),
      );
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          reminderChannel,
          'Reminders',
          description: 'Scheduled reminders',
          importance: Importance.high,
        ),
      );
    }
  }
  
  void _onNotificationResponse(NotificationResponse response) {
    _onNotificationTapped?.call(response.payload);
  }

  Future<void> show({
    int? id,
    required String title,
    required String body,
    String? payload,
    String channel = defaultChannel,
  }) async {
    if (!isSupportedPlatform) return;

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        channel == defaultChannel ? 'General Notifications' : 'Reminders',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
      macOS: const DarwinNotificationDetails(),
    );
    await _plugin.show(id ?? _nextId, title, body, details, payload: payload);
  }
  
  Future<void> showWithData({
    int? id,
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) async {
    await show(id: id, title: title, body: body, payload: jsonEncode(data));
  }

  Future<void> scheduleAt({
    int? id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    if (!isSupportedPlatform) return;

    final tzTime = tz.TZDateTime.from(scheduledAt, tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(reminderChannel, 'Reminders'),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );
    
    await _plugin.zonedSchedule(
      id ?? _nextId,
      title,
      body,
      tzTime,
      details,
      payload: payload,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  Future<void> scheduleDaily({
    int? id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? payload,
  }) async {
    if (!isSupportedPlatform) return;

    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    
    const details = NotificationDetails(
      android: AndroidNotificationDetails(reminderChannel, 'Reminders'),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );
    
    await _plugin.zonedSchedule(
      id ?? _nextId,
      title,
      body,
      scheduledDate,
      details,
      payload: payload,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  Future<void> cancel(int id) async {
    if (!isSupportedPlatform) return;
    await _plugin.cancel(id);
  }

  Future<void> cancelAll() async {
    if (!isSupportedPlatform) return;
    await _plugin.cancelAll();
  }

  Future<List<PendingNotificationRequest>> getPending() async {
    if (!isSupportedPlatform) return [];
    return _plugin.pendingNotificationRequests();
  }
}
''';
  }
}
