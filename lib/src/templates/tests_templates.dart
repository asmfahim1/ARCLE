import '../state_management.dart';

class TestsTemplates {
  static String flutterTestConfig() => '''
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  await testMain();
}
''';

  static String widgetTest(StateManagement state) {
    switch (state) {
      case StateManagement.getx:
        return '''
import 'package:dartz/dartz.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lib/app/app.dart';
import '../lib/core/network/result.dart';
import '../lib/core/services/pref_manager.dart';
import '../lib/core/services/session_manager.dart';
import '../lib/features/demo/domain/entities/user_entity.dart';
import '../lib/features/demo/domain/repositories/demo_repository.dart';
import '../lib/features/demo/domain/usecases/login_usecase.dart';
import '../lib/features/demo/domain/usecases/logout_usecase.dart';
import '../lib/features/demo/presentation/controller/auth_controller.dart';
import '../lib/features/settings/presentation/app_settings_controller.dart';

void main() {
  testWidgets('App builds', (tester) async {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    addTearDown(Get.reset);

    final prefManager = PrefManager();
    Get.put(prefManager, permanent: true);
    Get.put(SessionManager(prefManager), permanent: true);
    Get.put(AppSettingsController(), permanent: true);
    final repo = _FakeDemoRepository();
    Get.put(
      AuthController(LoginUseCase(repo), LogoutUseCase(repo)),
      permanent: true,
    );

    await tester.pumpWidget(const App());
    await tester.pump();
    expect(find.byType(App), findsOneWidget);
  });
}

class _FakeDemoRepository implements DemoRepository {
  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return const Right(<UserEntity>[]);
  }

  @override
  Future<Result<String>> login(String email, String password) async {
    return const Right('token');
  }

  @override
  Future<Result<void>> logout() async {
    return const Right(null);
  }
}
''';
      case StateManagement.riverpod:
        return '''
import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lib/app/app.dart';
import '../lib/core/di/providers.dart';
import '../lib/core/network/result.dart';
import '../lib/core/services/pref_manager.dart';
import '../lib/core/services/session_manager.dart';
import '../lib/features/demo/domain/entities/user_entity.dart';
import '../lib/features/demo/domain/repositories/demo_repository.dart';
import '../lib/features/demo/presentation/providers/demo_providers.dart';

void main() {
  testWidgets('App builds', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefManager = PrefManager();
    final sessionManager = SessionManager(prefManager);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefManagerProvider.overrideWithValue(prefManager),
          sessionManagerProvider.overrideWithValue(sessionManager),
          demoRepositoryProvider.overrideWithValue(_FakeDemoRepository()),
        ],
        child: const App(),
      ),
    );
    await tester.pump();
    expect(find.byType(App), findsOneWidget);
  });
}

class _FakeDemoRepository implements DemoRepository {
  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return const Right(<UserEntity>[]);
  }

  @override
  Future<Result<String>> login(String email, String password) async {
    return const Right('token');
  }

  @override
  Future<Result<void>> logout() async {
    return const Right(null);
  }
}
''';
      default:
        return '''
import 'package:dartz/dartz.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lib/app/app.dart';
import '../lib/core/di/injection.dart';
import '../lib/core/network/result.dart';
import '../lib/core/services/pref_manager.dart';
import '../lib/core/services/session_manager.dart';
import '../lib/features/demo/domain/entities/user_entity.dart';
import '../lib/features/demo/domain/repositories/demo_repository.dart';
import '../lib/features/demo/domain/usecases/get_users_usecase.dart';
import '../lib/features/demo/domain/usecases/login_usecase.dart';
import '../lib/features/demo/domain/usecases/logout_usecase.dart';
import '../lib/features/settings/presentation/app_settings_cubit.dart';

void main() {
  testWidgets('App builds', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final prefManager = PrefManager(prefs);
    final sessionManager = SessionManager(prefManager);
    final repo = _FakeDemoRepository();

    await getIt.reset();
    getIt
      ..registerSingleton<PrefManager>(prefManager)
      ..registerSingleton<SessionManager>(sessionManager)
      ..registerSingleton<AppSettingsCubit>(AppSettingsCubit(prefManager))
      ..registerLazySingleton<LoginUseCase>(() => LoginUseCase(repo))
      ..registerLazySingleton<LogoutUseCase>(() => LogoutUseCase(repo))
      ..registerLazySingleton<GetUsersUseCase>(() => GetUsersUseCase(repo));

    await tester.pumpWidget(const App());
    await tester.pump();
    expect(find.byType(App), findsOneWidget);
  });
}

class _FakeDemoRepository implements DemoRepository {
  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return const Right(<UserEntity>[]);
  }

  @override
  Future<Result<String>> login(String email, String password) async {
    return const Right('token');
  }

  @override
  Future<Result<void>> logout() async {
    return const Right(null);
  }
}
''';
    }
  }

  static String loginScreenTest(StateManagement state) {
    switch (state) {
      case StateManagement.bloc:
        return _blocLoginScreenTest();
      case StateManagement.getx:
        return _getxLoginScreenTest();
      case StateManagement.riverpod:
        return _riverpodLoginScreenTest();
    }
  }

  static String _blocLoginScreenTest() => '''
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/common_widgets/common_button.dart';
import '../../../lib/core/common_widgets/common_text_field.dart';
import '../../../lib/core/localization/app_strings.dart';
import '../../../lib/core/network/result.dart';
import '../../../lib/features/demo/domain/entities/user_entity.dart';
import '../../../lib/features/demo/domain/repositories/demo_repository.dart';
import '../../../lib/features/demo/domain/usecases/login_usecase.dart';
import '../../../lib/features/demo/domain/usecases/logout_usecase.dart';
import '../../../lib/features/demo/presentation/bloc/auth_bloc.dart';
import '../../../lib/features/demo/presentation/pages/login_screen.dart';

void main() {
  testWidgets('Login screen renders', (tester) async {
    final repo = _FakeDemoRepository();
    await tester.pumpWidget(
      BlocProvider<AuthBloc>(
        create: (_) => AuthBloc(LoginUseCase(repo), LogoutUseCase(repo)),
        child: const MaterialApp(
          home: LoginScreen(),
          locale: Locale('en', 'US'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CommonTextField), findsNWidgets(2));
    expect(find.byType(CommonButton), findsNWidgets(2));
  });
}

class _FakeDemoRepository implements DemoRepository {
  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return const Right(<UserEntity>[]);
  }

  @override
  Future<Result<String>> login(String email, String password) async {
    return const Right('token');
  }

  @override
  Future<Result<void>> logout() async {
    return const Right(null);
  }
}
''';

  static String _getxLoginScreenTest() => '''
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/common_widgets/common_button.dart';
import '../../../lib/core/common_widgets/common_text_field.dart';
import '../../../lib/core/localization/getx_localization.dart';
import '../../../lib/core/network/result.dart';
import '../../../lib/core/services/pref_manager.dart';
import '../../../lib/features/demo/domain/entities/user_entity.dart';
import '../../../lib/features/demo/domain/repositories/demo_repository.dart';
import '../../../lib/features/demo/domain/usecases/login_usecase.dart';
import '../../../lib/features/demo/domain/usecases/logout_usecase.dart';
import '../../../lib/features/demo/presentation/controller/auth_controller.dart';
import '../../../lib/features/demo/presentation/pages/login_screen.dart';
import '../../../lib/features/settings/presentation/app_settings_controller.dart';

void main() {
  setUp(() async {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    Get.put(PrefManager(), permanent: true);
    final repo = _FakeDemoRepository();
    Get.put(AppSettingsController(), permanent: true);
    Get.put(
      AuthController(LoginUseCase(repo), LogoutUseCase(repo)),
      permanent: true,
    );
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('Login screen renders', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        translations: Language(),
        locale: const Locale('en', 'US'),
        home: const LoginScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CommonTextField), findsNWidgets(2));
    expect(find.byType(CommonButton), findsNWidgets(2));
  });
}

class _FakeDemoRepository implements DemoRepository {
  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return const Right(<UserEntity>[]);
  }

  @override
  Future<Result<String>> login(String email, String password) async {
    return const Right('token');
  }

  @override
  Future<Result<void>> logout() async {
    return const Right(null);
  }
}
''';

  static String _riverpodLoginScreenTest() => '''
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/common_widgets/common_button.dart';
import '../../../lib/core/common_widgets/common_text_field.dart';
import '../../../lib/core/localization/app_strings.dart';
import '../../../lib/core/network/result.dart';
import '../../../lib/features/demo/domain/entities/user_entity.dart';
import '../../../lib/features/demo/domain/repositories/demo_repository.dart';
import '../../../lib/features/demo/presentation/providers/demo_providers.dart';
import '../../../lib/features/demo/presentation/pages/login_screen.dart';

void main() {
  testWidgets('Login screen renders', (tester) async {
    final repo = _FakeDemoRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          demoRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: LoginScreen(),
          locale: Locale('en', 'US'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CommonTextField), findsNWidgets(2));
    expect(find.byType(CommonButton), findsNWidgets(2));
  });
}

class _FakeDemoRepository implements DemoRepository {
  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return const Right(<UserEntity>[]);
  }

  @override
  Future<Result<String>> login(String email, String password) async {
    return const Right('token');
  }

  @override
  Future<Result<void>> logout() async {
    return const Right(null);
  }
}
''';

  static String userModelTest() => '''
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/demo/data/models/user_model.dart';

void main() {
  test('UserModel.fromJson parses values', () {
    final model = UserModel.fromJson({
      'id': 1,
      'name': 'Jane',
      'email': 'jane@example.com',
    });
    expect(model.id, 1);
    expect(model.name, 'Jane');
    expect(model.email, 'jane@example.com');
  });
}
''';

  static String settingsScreenTest(StateManagement state) {
    switch (state) {
      case StateManagement.bloc:
        return '''
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/localization/app_strings.dart';
import '../../../lib/core/services/pref_manager.dart';
import '../../../lib/features/settings/presentation/app_settings_cubit.dart';
import '../../../lib/features/settings/presentation/settings_screen.dart';

void main() {
  testWidgets('Settings screen renders', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final prefManager = PrefManager(prefs);
    await tester.pumpWidget(
      BlocProvider<AppSettingsCubit>(
        create: (_) => AppSettingsCubit(prefManager),
        child: const MaterialApp(
          home: SettingsScreen(),
          locale: Locale('en', 'US'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });
}
''';
      case StateManagement.getx:
        return '''
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/localization/getx_localization.dart';
import '../../../lib/core/services/pref_manager.dart';
import '../../../lib/features/settings/presentation/app_settings_controller.dart';
import '../../../lib/features/settings/presentation/settings_screen.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    Get.put(PrefManager(), permanent: true);
    Get.put(AppSettingsController(), permanent: true);
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('Settings screen renders', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        translations: Language(),
        locale: const Locale('en', 'US'),
        home: const SettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });
}
''';
      case StateManagement.riverpod:
        return '''
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/di/providers.dart';
import '../../../lib/core/localization/app_strings.dart';
import '../../../lib/core/services/pref_manager.dart';
import '../../../lib/features/settings/presentation/settings_screen.dart';

void main() {
  testWidgets('Settings screen renders', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefManager = PrefManager();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefManagerProvider.overrideWithValue(prefManager),
        ],
        child: const MaterialApp(
          home: SettingsScreen(),
          locale: Locale('en', 'US'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });
}
''';
    }
  }

  static String sessionManagerTest(StateManagement state) {
    final prefSetup = state == StateManagement.bloc
        ? '''
    final prefs = await SharedPreferences.getInstance();
    final prefManager = PrefManager(prefs);'''
        : '''
    final prefManager = PrefManager();''';
    final asyncPrefix = state == StateManagement.bloc ? '' : 'await ';
    return '''
import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/services/pref_manager.dart';
import '../../../lib/core/services/session_manager.dart';

void main() {
  test(
    'SessionManager stores tokens securely and emits expiry on clearSession',
    () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
$prefSetup
      final sessionManager = SessionManager(prefManager);
      addTearDown(sessionManager.dispose);

      await sessionManager.saveSession(
        accessToken: 'access-123',
        refreshToken: 'refresh-456',
        userId: 'u-1',
      );

      expect(await sessionManager.getToken(), 'access-123');
      expect(await sessionManager.getRefreshToken(), 'refresh-456');
      expect(${asyncPrefix}sessionManager.isAuthenticated, isTrue);

      final expired = Completer<void>();
      final sub = sessionManager.onSessionExpired.listen((_) {
        if (!expired.isCompleted) expired.complete();
      });
      addTearDown(sub.cancel);

      await sessionManager.clearSession(expired: true);
      await expired.future;

      expect(await sessionManager.getToken(), isNull);
      expect(${asyncPrefix}sessionManager.isAuthenticated, isFalse);
    },
  );
}
''';
  }

  static String apiClientTest(StateManagement state, NetworkClient network) {
    final prefSetup = state == StateManagement.bloc
        ? '''
    final prefs = await SharedPreferences.getInstance();
    final prefManager = PrefManager(prefs);'''
        : '''
    final prefManager = PrefManager();''';
    if (network.isHttp) {
      return '''
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/network/http_client.dart';
import '../../../lib/core/services/pref_manager.dart';
import '../../../lib/core/services/session_manager.dart';

void main() {
  test(
    'ApiHttpClient refreshes expired token on 401 and retries once',
    () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
$prefSetup
      final sessionManager = SessionManager(prefManager);
      addTearDown(sessionManager.dispose);
      await sessionManager.saveSession(
        accessToken: 'old_token',
        refreshToken: 'refresh_token_1',
      );

      var protectedCalls = 0;
      var refreshCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/auth/refresh') {
          refreshCalls++;
          return http.Response(
            jsonEncode({
              'access_token': 'new_token',
              'refresh_token': 'refresh_token_2',
            }),
            200,
          );
        }
        protectedCalls++;
        if (protectedCalls == 1) {
          return http.Response('{"error":"unauthorized"}', 401);
        }
        expect(request.headers['authorization'], 'Bearer new_token');
        return http.Response('{"ok":true}', 200);
      });

      final apiClient = ApiHttpClient(
        sessionManager,
        client,
        null,
        '/auth/refresh',
        0,
        Duration.zero,
      );
      final response = await apiClient.send(method: 'GET', path: '/items');

      expect(response.isSuccess, isTrue);
      expect(refreshCalls, 1);
      expect(protectedCalls, 2);
      expect(await sessionManager.getToken(), 'new_token');
    },
  );
}
''';
    }

    return '''
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/network/dio_client.dart';
import '../../../lib/core/services/pref_manager.dart';
import '../../../lib/core/services/session_manager.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._handler);

  final ResponseBody Function(RequestOptions options) _handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return _handler(options);
  }
}

void main() {
  test(
    'DioClient refreshes expired token on 401 and retries once',
    () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
$prefSetup
      final sessionManager = SessionManager(prefManager);
      addTearDown(sessionManager.dispose);
      await sessionManager.saveSession(
        accessToken: 'old_token',
        refreshToken: 'refresh_token_1',
      );

      var protectedCalls = 0;
      var refreshCalls = 0;
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _StubAdapter((options) {
        if (options.path == '/auth/refresh') {
          refreshCalls++;
          return ResponseBody.fromString(
            jsonEncode({
              'access_token': 'new_token',
              'refresh_token': 'refresh_token_2',
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        protectedCalls++;
        if (protectedCalls == 1) {
          return ResponseBody.fromString('{"error":"unauthorized"}', 401);
        }
        expect(options.headers['Authorization'], 'Bearer new_token');
        return ResponseBody.fromString(
          '{"ok":true}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final dioClient = DioClient(
        sessionManager,
        null,
        '/auth/refresh',
        0,
        Duration.zero,
        null,
        const [],
        dio,
      );
      final response = await dioClient.instance.get<dynamic>('/items');

      expect(response.statusCode, 200);
      expect(refreshCalls, 1);
      expect(protectedCalls, 2);
      expect(await sessionManager.getToken(), 'new_token');
    },
  );

  test(
    'DioClient clears session and emits expiry when refresh fails',
    () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
$prefSetup
      final sessionManager = SessionManager(prefManager);
      addTearDown(sessionManager.dispose);
      await sessionManager.saveSession(
        accessToken: 'old_token',
        refreshToken: 'refresh_token_1',
      );

      final expired = Completer<void>();
      final sub = sessionManager.onSessionExpired.listen((_) {
        if (!expired.isCompleted) expired.complete();
      });
      addTearDown(sub.cancel);

      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _StubAdapter((options) {
        return ResponseBody.fromString('{"error":"unauthorized"}', 401);
      });

      final dioClient = DioClient(
        sessionManager,
        null,
        '/auth/refresh',
        0,
        Duration.zero,
        null,
        const [],
        dio,
      );
      await expectLater(
        dioClient.instance.get<dynamic>('/items'),
        throwsA(isA<DioException>()),
      );
      await expired.future;
      expect(await sessionManager.getToken(), isNull);
    },
  );
}
''';
  }
}
