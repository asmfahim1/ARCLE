import 'dart:io';

import 'package:arcle/src/generators/project_generator.dart';
import 'package:arcle/src/generators/state/bloc/bloc_project_files.dart';
import 'package:arcle/src/generators/state/common_project_files.dart';
import 'package:arcle/src/state_management.dart';
import 'package:arcle/src/templates/app_templates.dart';
import 'package:arcle/src/templates/core/route_templates.dart';
import 'package:arcle/src/templates/core/utils_templates.dart';
import 'package:arcle/src/templates/feature_templates.dart';
import 'package:arcle/src/templates/features/settings_templates.dart';
import 'package:arcle/src/ui/cli_ui.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:test/test.dart';

void main() {
  group('ProjectScaffoldTemplates', () {
    test(
      'buildCommonProjectFiles registers .env, .env.example, and common_retry_widget',
      () {
        final files = buildCommonProjectFiles(StateManagement.bloc);
        expect(files.containsKey('.env'), isTrue);
        expect(files.containsKey('.env.example'), isTrue);
        expect(
          files.containsKey('lib/core/common_widgets/common_retry_widget.dart'),
          isTrue,
        );
        expect(files['.env'], contains('FLAVOR=stag'));
        expect(
          files['.env.example'],
          contains('PROD_API_BASE_URL=https://api.example.com'),
        );
      },
    );

    test(
      'bootstrap comments out restoreInitialRoute across all state managements',
      () {
        for (final state in StateManagement.values) {
          final code = AppTemplates.bootstrap(state);
          expect(
            code,
            contains(
              '// To restore the last visited screen across app restarts, uncomment:',
            ),
          );
          expect(
            code,
            contains('// await AppRouteStorage.restoreInitialRoute();'),
          );
          expect(
            code,
            contains(
              '// import \'core/route_handler/app_route_observer.dart\';',
            ),
          );
          expect(
            code,
            isNot(contains('\n  await AppRouteStorage.restoreInitialRoute();')),
          );
        }
      },
    );

    test('app comments out navigatorObservers across all state managements', () {
      for (final state in StateManagement.values) {
        final code = AppTemplates.app(state, projectName: 'test_app');
        expect(
          code,
          contains(
            '// To observe routes or track route changes, uncomment the line below:',
          ),
        );
        expect(code, contains('// navigatorObservers: [appRouteObserver],'));
        expect(
          code,
          isNot(
            contains('\n            navigatorObservers: [appRouteObserver],'),
          ),
        );
      }
    });

    test(
      'route observer template provides clear documentation for developers',
      () {
        final code = RouteTemplates.observer();
        expect(
          code,
          contains(
            'Handles persistent storage of the user\'s last visited route.',
          ),
        );
        expect(
          code,
          contains(
            'Route observer that saves each navigated route to [AppRouteStorage].',
          ),
        );
      },
    );

    test(
      'common scaffold includes api_client_test and session_manager_test and feature scaffold includes unit/widget tests',
      () {
        for (final state in StateManagement.values) {
          final common = buildCommonProjectFiles(state);
          expect(
            common.containsKey('test/core/network/api_client_test.dart'),
            isTrue,
          );
          expect(
            common.containsKey('test/core/services/session_manager_test.dart'),
            isTrue,
          );

          final feature = FeatureTemplates.files(state, 'orders');
          expect(
            feature.containsKey(
              'lib/features/orders/data/source/orders_local_source.dart',
            ),
            isTrue,
          );
          expect(
            feature.containsKey(
              'test/features/orders/data/source/orders_local_source_test.dart',
            ),
            isTrue,
          );
          expect(
            feature.containsKey(
              'test/features/orders/data/model/orders_model_test.dart',
            ),
            isTrue,
          );
          expect(
            feature.containsKey(
              'test/features/orders/data/repository/orders_repository_impl_test.dart',
            ),
            isTrue,
          );
          expect(
            feature.containsKey(
              'test/features/orders/domain/usecase/orders_usecase_test.dart',
            ),
            isTrue,
          );
          expect(
            feature.containsKey(
              'test/features/orders/presentation/pages/orders_screen_test.dart',
            ),
            isTrue,
          );
        }
      },
    );

    test(
      'ProjectGenerator adds mocktail, R8 minify/shrink flags, and allowBackup=false',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_sec_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('''
name: sec_app
version: 1.0.0+1
environment:
  sdk: ">=3.10.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  flutter_test:
    sdk: flutter
''');
          final gradleKts = File(
            '${tempDir.path}${Platform.pathSeparator}android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle.kts',
          )..parent.createSync(recursive: true);
          gradleKts.writeAsStringSync('''
android {
    compileSdk = 34
    defaultConfig {
        minSdk = 21
        targetSdk = 34
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
flutter {
}
dependencies {
}
''');
          final manifest = File(
            '${tempDir.path}${Platform.pathSeparator}android${Platform.pathSeparator}app${Platform.pathSeparator}src${Platform.pathSeparator}main${Platform.pathSeparator}AndroidManifest.xml',
          )..parent.createSync(recursive: true);
          manifest.writeAsStringSync(
            '<manifest><application android:label="sec_app"></application></manifest>',
          );

          final generator = ProjectGenerator(
            ui: CliUi(Console(enableColor: false, hasTerminal: false)),
            state: StateManagement.riverpod,
            stateVersion: null,
            force: true,
            projectName: 'sec_app',
          );
          await generator.scaffold(tempDir);

          final pubspec = File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).readAsStringSync();
          expect(pubspec, contains('mocktail: ^1.0.4'));

          final updatedGradle = gradleKts.readAsStringSync();
          expect(updatedGradle, contains('isMinifyEnabled = true'));
          expect(updatedGradle, contains('isShrinkResources = true'));
          expect(updatedGradle, contains('proguard-rules.pro'));

          expect(
            manifest.readAsStringSync(),
            contains('android:allowBackup="false"'),
          );
          expect(pubspec, contains('flutter_secure_storage'));
          expect(pubspec, isNot(contains('shared_preferences')));
          expect(pubspec, isNot(contains('dartz')));
          expect(
            File(
              '${tempDir.path}${Platform.pathSeparator}.arcle${Platform.pathSeparator}manifest.json',
            ).existsSync(),
            isTrue,
          );
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      'Wave 2 scaffold emits sealed Result, SecureStorageService, ErrorReporter, and AppNavigator without dartz/shared_preferences',
      () {
        expect(
          UtilsTemplates.utilsResult(),
          contains('sealed class Result<T>'),
        );
        expect(UtilsTemplates.utilsResult(), isNot(contains('dartz')));
        for (final state in StateManagement.values) {
          final common = buildCommonProjectFiles(state);
          expect(
            common.containsKey('lib/core/services/secure_storage_service.dart'),
            isTrue,
          );
          expect(
            common.containsKey('lib/core/services/error_reporter.dart'),
            isTrue,
          );
          expect(
            common.containsKey('lib/core/route_handler/app_navigator.dart'),
            isTrue,
          );
          expect(
            common.containsKey('lib/core/services/pref_manager.dart'),
            isFalse,
          );
          expect(
            common['lib/core/services/secure_storage_service.dart'],
            contains('recoveredFromError'),
          );
          expect(
            common['lib/core/services/session_manager.dart'],
            contains('_expiryDispatched'),
          );
          expect(
            common['lib/core/route_handler/app_navigator.dart'],
            contains('_normalizePath'),
          );
          expect(
            common['lib/core/route_handler/app_router.dart'],
            contains('authGuard'),
          );
          expect(
            FeatureTemplates.files(
              state,
              'orders',
            )['lib/features/orders/data/repository/orders_repository_impl.dart'],
            contains('_extractRawList'),
          );
          expect(
            common.keys.any((k) => k.startsWith('lib/features/demo/')),
            isFalse,
          );
          expect(
            common.containsKey(
              'lib/features/auth/presentation/pages/splash_screen.dart',
            ),
            isTrue,
          );
          final splash =
              common['lib/features/auth/presentation/pages/splash_screen.dart']!;
          expect(splash, contains('Duration(seconds: 2)'));
          expect(splash, contains('_splashTimer?.cancel()'));
          expect(splash, isNot(contains('AnimationController')));
          expect(
            common.containsKey(
              'lib/features/users/presentation/pages/user_list_screen.dart',
            ),
            isTrue,
          );
          for (final entry in common.entries) {
            if (entry.key.startsWith('lib/features/auth/')) {
              expect(entry.value, isNot(contains('features/users/')));
            }
          }
          expect(
            common['lib/core/route_handler/app_navigator.dart'],
            isNot(contains('AppRoutes.users')),
          );
        }
      },
    );

    test(
      'BLoC scaffold annotates AppSettingsCubit with @lazySingleton and shares it in AppBlocProviders',
      () {
        final cubit = SettingsTemplates.blocCubit();
        expect(cubit, contains("import 'package:injectable/injectable.dart';"));
        expect(
          cubit,
          contains(
            '@lazySingleton\nclass AppSettingsCubit extends Cubit<AppSettingsState>',
          ),
        );

        final blocFiles = buildBlocProjectFiles(projectName: 'test_app');
        final providers = blocFiles['lib/core/di/bloc_providers.dart']!;
        expect(
          providers,
          contains(
            'BlocProvider<AppSettingsCubit>.value(\n      value: getIt<AppSettingsCubit>(),',
          ),
        );
        expect(
          providers,
          isNot(contains('AppSettingsCubit(getIt<SecureStorageService>())')),
        );
        expect(providers, isNot(contains('secure_storage_service.dart')));
        expect(
          blocFiles['lib/core/di/injection.config.dart'],
          contains('registerLazySingleton<AppSettingsCubit>'),
        );
      },
    );
  });
}
