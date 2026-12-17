import 'dart:async';

import 'package:flavor/core/localization/app_strings.dart';
import 'package:flavor/core/localization/getx_localization.dart';
import 'package:flavor/core/route_handler/app_navigator.dart';
import 'package:flavor/core/route_handler/app_router.dart';
import 'package:flavor/core/route_handler/app_routes.dart';
import 'package:flavor/core/services/session_manager.dart';
// To observe routes or track navigation analytics, uncomment the import below:
// import '../core/route_handler/app_route_observer.dart';
import 'package:flavor/core/theme_manager/app_theme.dart';
import 'package:flavor/core/utils/constants.dart';
import 'package:flavor/features/settings/presentation/app_settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';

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
    _sessionExpiredSub = Get.find<SessionManager>().onSessionExpired.listen((
      _,
    ) {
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
    return GetBuilder<AppSettingsController>(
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
    );
  }
}
