import '../../state_management.dart';

class DiTemplates {
  static String di(
    StateManagement state, [
    NetworkClient network = NetworkClient.dio,
  ]) {
    final clientImport = network.isHttp
        ? "import '../network/http_client.dart';"
        : "import '../network/dio_client.dart';";
    final clientCreate = network.isHttp
        ? 'final apiClient = ApiHttpClient(sessionManager);'
        : 'final apiClient = DioClient(sessionManager);';
    switch (state) {
      case StateManagement.bloc:
        return '''
import '../services/notification_service.dart';
import 'injection.dart';

Future<void> setupDependencies() async {
  await configureDependencies();
  await getIt.allReady();
  await getIt<NotificationService>().init();
}
''';
      case StateManagement.getx:
        return '''
import 'package:get/get.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../env/env.dart';
import '../network/api_service.dart';
$clientImport
import '../services/error_reporter.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../services/secure_storage_service.dart';
import '../services/session_manager.dart';
import '../../features/settings/presentation/app_settings_controller.dart';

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
    $clientCreate
    final apiService = ApiService(apiClient);
    Get.put(apiService, permanent: true);

    // Permissions used by core services/features.
    final permissionService = PermissionService();
    Get.put(permissionService, permanent: true);

    // Push/local notifications initialized once app-wide.
    final notifications =
        NotificationService(FlutterLocalNotificationsPlugin());
    await notifications.init();
    Get.put(notifications, permanent: true);

    // App-wide settings controller (theme/locale) used by App widget.
    Get.put(AppSettingsController(), permanent: true);
    await Get.find<AppSettingsController>().loadFromStorage();
  }
}
''';
      case StateManagement.riverpod:
        return '''
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../env/env.dart';
import '../network/api_service.dart';
$clientImport
import '../services/error_reporter.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../services/secure_storage_service.dart';
import '../services/session_manager.dart';
import '../../features/settings/presentation/app_settings_provider.dart';
import 'providers.dart';

class AppDi {
  Future<ProviderContainer> register(Env env) async {
    const errorReporter = DebugErrorReporter();
    final storage = SecureStorageService();
    await storage.init();
    final sessionManager = SessionManager(storage);
    $clientCreate
    final apiService = ApiService(apiClient);
    final permissionService = PermissionService();
    final notifications =
        NotificationService(FlutterLocalNotificationsPlugin());
    await notifications.init();

    final container = ProviderContainer(
      overrides: [
        envProvider.overrideWithValue(env),
        errorReporterProvider.overrideWithValue(errorReporter),
        secureStorageProvider.overrideWithValue(storage),
        sessionManagerProvider.overrideWithValue(sessionManager),
        apiServiceProvider.overrideWithValue(apiService),
        permissionServiceProvider.overrideWithValue(permissionService),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
    );

    await container.read(appSettingsProvider.notifier).loadFromStorage();
    return container;
  }
}
''';
    }
  }

  static String riverpodProviders() => '''
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_service.dart';
import '../env/env.dart';
import '../services/error_reporter.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../services/secure_storage_service.dart';
import '../services/session_manager.dart';
// arcle:feature_imports

// arcle:feature_exports

// ============================================================================
// Core Providers - Overridden in AppDi.register()
// ============================================================================

/// Environment configuration provider.
/// Overridden at startup with the current environment (local/stag/prod).
final envProvider = Provider<Env>((ref) {
  throw UnimplementedError('Env is not initialized. Call AppDi.register() first.');
});

/// Structured error reporter provider.
final errorReporterProvider = Provider<ErrorReporter>((ref) {
  return const DebugErrorReporter();
});

/// Session manager for handling authentication state and tokens.
final sessionManagerProvider = Provider<SessionManager>((ref) {
  throw UnimplementedError('SessionManager is not initialized. Call AppDi.register() first.');
});

/// Encrypted key-value storage provider.
final secureStorageProvider = Provider<SecureStorageService>((ref) {
  throw UnimplementedError('SecureStorageService is not initialized. Call AppDi.register() first.');
});

/// API service for making HTTP requests.
final apiServiceProvider = Provider<ApiService>((ref) {
  throw UnimplementedError('ApiService is not initialized. Call AppDi.register() first.');
});

/// Permission service for handling runtime permissions.
final permissionServiceProvider = Provider<PermissionService>((ref) {
  throw UnimplementedError('PermissionService is not initialized. Call AppDi.register() first.');
});

/// Notification service for local and push notifications.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  throw UnimplementedError('NotificationService is not initialized. Call AppDi.register() first.');
});
''';

  static String blocInjection() => '''
import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';

import 'injection.config.dart';

final getIt = GetIt.instance;

@InjectableInit()
Future<void> configureDependencies() async => getIt.init();
''';

  static String blocInjectableModule() => '''
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

import '../services/error_reporter.dart';
import '../services/secure_storage_service.dart';

@module
abstract class AppModule {
  @lazySingleton
  FlutterSecureStorage get secureStorage => const FlutterSecureStorage();

  @preResolve
  Future<SecureStorageService> get storageService async {
    final service = SecureStorageService(secureStorage);
    await service.init();
    return service;
  }

  @lazySingleton
  ErrorReporter get errorReporter => const DebugErrorReporter();

  @lazySingleton
  FlutterLocalNotificationsPlugin get notificationsPlugin =>
      FlutterLocalNotificationsPlugin();
}
''';

  static String blocInjectionConfig([
    NetworkClient network = NetworkClient.dio,
  ]) {
    final clientImport = network.isHttp
        ? "import '../network/http_client.dart';"
        : "import '../network/dio_client.dart';";
    final clientClass = network.isHttp ? 'ApiHttpClient' : 'DioClient';
    return '''
// GENERATED CODE - Fallback stub until build_runner regenerates injection.config.dart.
import 'package:get_it/get_it.dart';

import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/data/sources/auth_remote_data_source.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/domain/usecases/check_auth_usecase.dart';
import '../../features/auth/domain/usecases/login_usecase.dart';
import '../../features/auth/domain/usecases/logout_usecase.dart';
import '../../features/settings/presentation/app_settings_cubit.dart';
import '../../features/users/data/repositories/users_repository_impl.dart';
import '../../features/users/data/sources/users_remote_data_source.dart';
import '../../features/users/domain/repositories/users_repository.dart';
import '../../features/users/domain/usecases/get_users_usecase.dart';
import '../network/api_service.dart';
$clientImport
import '../services/error_reporter.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../services/secure_storage_service.dart';
import '../services/session_manager.dart';
import 'injectable_module.dart';

extension GetItInjectableX on GetIt {
  Future<GetIt> init() async {
    final module = _StubAppModule();
    registerLazySingleton<ErrorReporter>(() => module.errorReporter);
    registerSingletonAsync<SecureStorageService>(() => module.storageService);
    registerLazySingleton<SessionManager>(
      () => SessionManager(this<SecureStorageService>()),
    );
    registerLazySingleton<AppSettingsCubit>(
      () => AppSettingsCubit(this<SecureStorageService>()),
    );
    registerLazySingleton<$clientClass>(
      () => $clientClass(this<SessionManager>()),
    );
    registerLazySingleton<ApiService>(
      () => ApiService(this<$clientClass>()),
    );
    registerLazySingleton<PermissionService>(PermissionService.new);
    registerLazySingleton<NotificationService>(
      () => NotificationService(module.notificationsPlugin),
    );
    registerFactory<AuthRemoteDataSource>(
      () => AuthRemoteDataSource(this<ApiService>()),
    );
    registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        this<AuthRemoteDataSource>(),
        this<SessionManager>(),
      ),
    );
    registerFactory<LoginUseCase>(() => LoginUseCase(this<AuthRepository>()));
    registerFactory<LogoutUseCase>(
      () => LogoutUseCase(this<AuthRepository>()),
    );
    registerFactory<CheckAuthUseCase>(
      () => CheckAuthUseCase(this<AuthRepository>()),
    );
    registerFactory<UsersRemoteDataSource>(
      () => UsersRemoteDataSource(this<ApiService>()),
    );
    registerLazySingleton<UsersRepository>(
      () => UsersRepositoryImpl(this<UsersRemoteDataSource>()),
    );
    registerFactory<GetUsersUseCase>(
      () => GetUsersUseCase(this<UsersRepository>()),
    );
    return this;
  }
}

class _StubAppModule extends AppModule {}
''';
  }
}
