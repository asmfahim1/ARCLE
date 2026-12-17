// To restore the last visited screen across app restarts, uncomment the import
// and the AppRouteStorage.restoreInitialRoute() call below:
// import 'core/route_handler/app_route_observer.dart';
import 'package:flavor/app/app.dart';
import 'package:flavor/core/di/app_di.dart';
import 'package:flavor/core/env/env_factory.dart';
import 'package:flavor/core/services/error_reporter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';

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
