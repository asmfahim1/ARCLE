import 'package:flavor/core/env/env.dart';
import 'package:flavor/core/network/api_service.dart';
import 'package:flavor/core/network/dio_client.dart';
import 'package:flavor/core/services/error_reporter.dart';
import 'package:flavor/core/services/notification_service.dart';
import 'package:flavor/core/services/permission_service.dart';
import 'package:flavor/core/services/secure_storage_service.dart';
import 'package:flavor/core/services/session_manager.dart';
import 'package:flavor/features/settings/presentation/app_settings_controller.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';

class AppDi {
  Future<void> register(Env env) async {
    // Environment config (base URLs, flavor, feature toggles).
    Get.put(env, permanent: true);

    // Structured runtime error reporter (console/AppLogger by default).
    Get.put<ErrorReporter>(const DebugErrorReporter(), permanent: true);

    // Unified encrypted local storage used across sessions and app caches.
    final storage = SecureStorageService();
    await storage.init();
    Get.put(storage, permanent: true);

    // Session/auth data for API calls and app state.
    final sessionManager = SessionManager(storage);
    Get.put(sessionManager, permanent: true);

    // Network stack shared across repositories.
    final apiClient = DioClient(sessionManager);
    final apiService = ApiService(apiClient);
    Get.put(apiService, permanent: true);

    // Permissions used by core services/features.
    final permissionService = PermissionService();
    Get.put(permissionService, permanent: true);

    // Push/local notifications initialized once app-wide.
    final notifications = NotificationService(
      FlutterLocalNotificationsPlugin(),
    );
    await notifications.init();
    Get.put(notifications, permanent: true);

    // App-wide settings controller (theme/locale) used by App widget.
    Get.put(AppSettingsController(), permanent: true);
    await Get.find<AppSettingsController>().loadFromStorage();
  }
}
