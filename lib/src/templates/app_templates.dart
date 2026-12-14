import '../state_management.dart';

class AppTemplates {
  static String bootstrap(StateManagement state) {
    switch (state) {
      case StateManagement.bloc:
        return '''
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/di/app_di.dart';
import 'core/di/injection.dart';
import 'core/services/error_reporter.dart';
// To restore the last visited screen across app restarts, uncomment the import
// and the AppRouteStorage.restoreInitialRoute() call below:
// import 'core/route_handler/app_route_observer.dart';
import 'app/app.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = const bool.fromEnvironment(
    'ALLOW_RUNTIME_FONTS',
    defaultValue: true,
  );

  await setupDependencies();

  final errorReporter = getIt<ErrorReporter>();
  FlutterError.onError = errorReporter.recordFlutterError;
  PlatformDispatcher.instance.onError = (error, stack) {
    errorReporter.recordError(
      error,
      stack,
      reason: 'Uncaught platform dispatcher error',
      fatal: true,
    );
    return true;
  };

  // To restore the last visited screen across app restarts, uncomment:
  // await AppRouteStorage.restoreInitialRoute();

  runApp(const App());
}
''';
      case StateManagement.getx:
        return '''
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/di/app_di.dart';
import 'core/env/env_factory.dart';
import 'core/services/error_reporter.dart';
// To restore the last visited screen across app restarts, uncomment the import
// and the AppRouteStorage.restoreInitialRoute() call below:
// import 'core/route_handler/app_route_observer.dart';
import 'app/app.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = const bool.fromEnvironment(
    'ALLOW_RUNTIME_FONTS',
    defaultValue: true,
  );

  final env = EnvFactory.current();
  await AppDi().register(env);

  final errorReporter = Get.find<ErrorReporter>();
  FlutterError.onError = errorReporter.recordFlutterError;
  PlatformDispatcher.instance.onError = (error, stack) {
    errorReporter.recordError(
      error,
      stack,
      reason: 'Uncaught platform dispatcher error',
      fatal: true,
    );
    return true;
  };

  // To restore the last visited screen across app restarts, uncomment:
  // await AppRouteStorage.restoreInitialRoute();

  runApp(const App());
}
''';
      case StateManagement.riverpod:
        return '''
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/di/app_di.dart';
import 'core/di/providers.dart';
import 'core/env/env_factory.dart';
// To restore the last visited screen across app restarts, uncomment the import
// and the AppRouteStorage.restoreInitialRoute() call below:
// import 'core/route_handler/app_route_observer.dart';
import 'app/app.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = const bool.fromEnvironment(
    'ALLOW_RUNTIME_FONTS',
    defaultValue: true,
  );

  final env = EnvFactory.current();
  final container = await AppDi().register(env);

  final errorReporter = container.read(errorReporterProvider);
  FlutterError.onError = errorReporter.recordFlutterError;
  PlatformDispatcher.instance.onError = (error, stack) {
    errorReporter.recordError(
      error,
      stack,
      reason: 'Uncaught platform dispatcher error',
      fatal: true,
    );
    return true;
  };

  // To restore the last visited screen across app restarts, uncomment:
  // await AppRouteStorage.restoreInitialRoute();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const App(),
    ),
  );
}
''';
    }
  }

  static String app(StateManagement state, {String projectName = 'my_app'}) {
    final stateImports = switch (state) {
      StateManagement.bloc =>
        "import 'package:flutter_bloc/flutter_bloc.dart';\n"
            "import '../core/di/injection.dart';\n"
            "import '../core/di/bloc_providers.dart';\n"
            "import '../core/services/session_manager.dart';\n"
            "import '../features/settings/presentation/app_settings_cubit.dart';\n"
            "import '../features/settings/presentation/app_settings_state.dart';\n",
      StateManagement.getx =>
        "import 'package:get/get.dart';\n"
            "import '../core/services/session_manager.dart';\n"
            "import '../features/settings/presentation/app_settings_controller.dart';\n"
            "import '../core/localization/getx_localization.dart';\n",
      StateManagement.riverpod =>
        "import 'package:flutter_riverpod/flutter_riverpod.dart';\n"
            "import '../core/di/providers.dart';\n"
            "import '../features/settings/presentation/app_settings_provider.dart';\n",
    };

    final routeImports =
        "import '../core/route_handler/app_navigator.dart';\n"
        "import '../core/route_handler/app_router.dart';\n"
        "import '../core/route_handler/app_routes.dart';\n";

    final sessionLookup = switch (state) {
      StateManagement.bloc => 'getIt<SessionManager>()',
      StateManagement.getx => 'Get.find<SessionManager>()',
      StateManagement.riverpod => 'ref.read(sessionManagerProvider)',
    };

    final appBody = switch (state) {
      StateManagement.bloc => _blocAppBody(),
      StateManagement.getx => _getxAppBody(),
      StateManagement.riverpod => _riverpodAppBody(),
    };

    if (state == StateManagement.riverpod) {
      return '''
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:$projectName/core/utils/constants.dart';
$stateImports
import '../core/localization/app_strings.dart';
$routeImports
// To observe routes or track navigation analytics, uncomment the import below:
// import '../core/route_handler/app_route_observer.dart';
import '../core/theme_manager/app_theme.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  StreamSubscription<void>? _sessionExpiredSub;

  @override
  void initState() {
    super.initState();
    _sessionExpiredSub = $sessionLookup.onSessionExpired.listen((_) {
      unawaited(AppNavigator.toLogin());
    });
  }

  @override
  void dispose() {
    unawaited(_sessionExpiredSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return $appBody;
  }
}
''';
    }

    return '''
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:$projectName/core/utils/constants.dart';
$stateImports
import '../core/localization/app_strings.dart';
$routeImports
// To observe routes or track navigation analytics, uncomment the import below:
// import '../core/route_handler/app_route_observer.dart';
import '../core/theme_manager/app_theme.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  StreamSubscription<void>? _sessionExpiredSub;

  @override
  void initState() {
    super.initState();
    _sessionExpiredSub = $sessionLookup.onSessionExpired.listen((_) {
      unawaited(AppNavigator.toLogin());
    });
  }

  @override
  void dispose() {
    unawaited(_sessionExpiredSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return $appBody;
  }
}
''';
  }

  static String mainEntry() {
    return '''
import 'bootstrap.dart';

Future<void> main() async {
  await bootstrap();
}
''';
  }

  static String _blocAppBody() {
    return '''
MultiBlocProvider(
      providers: AppBlocProviders.providers,
      child: BlocBuilder<AppSettingsCubit, AppSettingsState>(
        bloc: getIt<AppSettingsCubit>(),
        builder: (context, settings) {
          return MaterialApp(
            title: AppConstants.appName,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: settings.themeMode,
            locale: settings.locale,
            supportedLocales: AppStrings.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              final media = MediaQuery.of(context);
              return MediaQuery(
                data: media.copyWith(
                  textScaler: media.textScaler.clamp(
                    minScaleFactor: 0.85,
                    maxScaleFactor: 1.3,
                  ),
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
            // To observe routes or track route changes, uncomment the line below:
            // navigatorObservers: [appRouteObserver],
            navigatorKey: AppRoutes.navigatorKey,
            initialRoute: AppRoutes.initialRoute,
            onGenerateRoute: AppRouter.onGenerateRoute,
          );
        },
      ),
    )''';
  }

  static String _getxAppBody() {
    return '''
GetBuilder<AppSettingsController>(
      init: Get.find<AppSettingsController>(),
      builder: (controller) {
        return GetMaterialApp(
          title: AppConstants.appName,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: controller.themeMode.value,
          locale: controller.locale.value,
          supportedLocales: AppStrings.supportedLocales,
          translations: Language(),
          fallbackLocale: const Locale('en', 'US'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                textScaler: media.textScaler.clamp(
                  minScaleFactor: 0.85,
                  maxScaleFactor: 1.3,
                ),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          // To observe routes or track route changes, uncomment the line below:
          // navigatorObservers: [appRouteObserver],
          initialRoute: AppRoutes.initialRoute,
          getPages: AppRouter.pages,
          unknownRoute: AppRouter.unknownRoute,
        );
      },
    )''';
  }

  static String _riverpodAppBody() {
    return '''
Consumer(
      builder: (context, ref, child) {
        final settings = ref.watch(appSettingsProvider);
        return MaterialApp(
          title: AppConstants.appName,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: settings.themeMode,
          locale: settings.locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                textScaler: media.textScaler.clamp(
                  minScaleFactor: 0.85,
                  maxScaleFactor: 1.3,
                ),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          // To observe routes or track route changes, uncomment the line below:
          // navigatorObservers: [appRouteObserver],
          navigatorKey: AppRoutes.navigatorKey,
          initialRoute: AppRoutes.initialRoute,
          onGenerateRoute: AppRouter.onGenerateRoute,
        );
      },
    )''';
  }
}
