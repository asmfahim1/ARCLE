import '../../state_management.dart';

class RouteTemplates {
  static String routes() => '''
import 'package:flutter/material.dart';

class AppRoutes {
  static final navigatorKey = GlobalKey<NavigatorState>();

  static const splash = '/splash';
  static const login = '/';
  static const users = '/users';
  static const settings = '/settings';
  static const notFound = '/not-found';
  static String initialRoute = splash;
  // arcle:feature_routes

  /// Routes that do not require an authenticated session.
  /// Add public feature routes (e.g. onboarding, forgot password) here when
  /// enabling session-based route protection.
  static const Set<String> publicRoutes = {
    splash,
    login,
    notFound,
  };

  /// Returns `true` when [route] requires an authenticated session.
  static bool isProtected(String? route) {
    if (route == null || route.isEmpty) return false;
    final parsed = Uri.tryParse(route);
    final path = (parsed == null || parsed.path.isEmpty) ? route : parsed.path;
    return !publicRoutes.contains(path);
  }
}
''';

  static String observer() => '''
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/secure_storage_service.dart';
import 'app_routes.dart';

/// Handles persistent storage of the user's last visited route.
///
/// By default, route restoration is disabled in `lib/bootstrap.dart` so fresh app launches
/// begin cleanly at [AppRoutes.initialRoute]. To enable route restoration, uncomment
/// [AppRouteStorage.restoreInitialRoute] in `lib/bootstrap.dart`.
class AppRouteStorage {
  static const _key = StorageKeys.lastRoute;

  static Future<void> restoreInitialRoute([
    SecureStorageService? storage,
  ]) async {
    final store = storage ?? SecureStorageService();
    final route = await store.readAsync(_key);
    if (route != null && route.isNotEmpty) {
      AppRoutes.initialRoute = route;
    }
  }

  static Future<void> save(
    String route, [
    SecureStorageService? storage,
  ]) async {
    if (route.isEmpty) return;
    final store = storage ?? SecureStorageService();
    await store.saveString(_key, route);
  }
}

/// Route observer that saves each navigated route to [AppRouteStorage].
///
/// To enable route tracking across the app, uncomment [appRouteObserver] in
/// `lib/app/app.dart` under `navigatorObservers`.
class AppRouteObserver extends RouteObserver<PageRoute<dynamic>> {
  void _saveRoute(Route<dynamic>? route) {
    final name = route?.settings.name;
    if (name == null || name.isEmpty) return;
    unawaited(AppRouteStorage.save(name));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _saveRoute(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _saveRoute(newRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _saveRoute(previousRoute);
  }
}

final appRouteObserver = AppRouteObserver();
''';

  static String navigator(StateManagement state) {
    if (state == StateManagement.getx) {
      return '''
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'app_routes.dart';

/// Lightweight parsed representation of route path, query parameters,
/// and typed arguments extracted from Flutter SDK navigation.
class RouteData {
  const RouteData({
    required this.path,
    this.queryParameters = const <String, String>{},
    this.arguments,
  });

  factory RouteData.fromSettings(RouteSettings settings) {
    final rawName = settings.name ?? AppRoutes.login;
    final uri = Uri.tryParse(rawName);
    final path = (uri == null || uri.path.isEmpty) ? rawName : uri.path;
    return RouteData(
      path: path,
      queryParameters: uri?.queryParameters ?? const <String, String>{},
      arguments: settings.arguments,
    );
  }

  final String path;
  final Map<String, String> queryParameters;
  final Object? arguments;

  String? query(String key) => queryParameters[key];
  int? intQuery(String key) => int.tryParse(queryParameters[key] ?? '');
  T? arg<T>() => arguments is T ? arguments as T : null;
}

/// Zero-dependency developer-friendly navigation helper built over GetX routing.
class AppNavigator {
  const AppNavigator._();

  static String _buildTarget(String route, [Map<String, String>? query]) {
    if (query == null || query.isEmpty) return route;
    return Uri(path: route, queryParameters: query).toString();
  }

  /// Reads query parameters from the active route or URL string.
  static RouteData read(BuildContext context) {
    final settings = ModalRoute.of(context)?.settings ??
        RouteSettings(name: Get.currentRoute, arguments: Get.arguments);
    return RouteData.fromSettings(settings);
  }

  static Future<T?> push<T>(
    String route, {
    BuildContext? context,
    Object? arguments,
    Map<String, String>? query,
  }) async {
    final target = _buildTarget(route, query);
    final future = Get.toNamed<T>(target, arguments: arguments);
    if (future == null) return null;
    return future;
  }

  static Future<T?> replace<T>(
    String route, {
    BuildContext? context,
    Object? arguments,
    Map<String, String>? query,
    Object? result,
  }) async {
    final target = _buildTarget(route, query);
    final future = Get.offNamed<T>(target, arguments: arguments);
    if (future == null) return null;
    return future;
  }

  static Future<T?> replaceAll<T>(
    String route, {
    BuildContext? context,
    Object? arguments,
    Map<String, String>? query,
  }) async {
    final target = _buildTarget(route, query);
    final future = Get.offAllNamed<T>(target, arguments: arguments);
    if (future == null) return null;
    return future;
  }

  static void pop<T>([T? result, BuildContext? context]) {
    if (context != null && Navigator.canPop(context)) {
      Navigator.pop<T>(context, result);
      return;
    }
    Get.back<T>(result: result);
  }

  static String _normalizePath(String? route) {
    if (route == null || route.isEmpty) return '';
    final uri = Uri.tryParse(route);
    return (uri == null || uri.path.isEmpty) ? route : uri.path;
  }

  static void popUntil(String route, {BuildContext? context}) {
    final targetPath = _normalizePath(route);
    bool matches(Route<dynamic> current) =>
        RouteData.fromSettings(current.settings).path == targetPath;
    if (context != null) {
      Navigator.popUntil(context, matches);
      return;
    }
    Get.until(matches);
  }

  static Future<void> toLogin({BuildContext? context, Object? arguments}) =>
      replaceAll<void>(AppRoutes.login, context: context, arguments: arguments);

  static Future<void> toUsers({BuildContext? context}) =>
      replaceAll<void>(AppRoutes.users, context: context);

  static Future<void> toSettings({BuildContext? context}) =>
      push<void>(AppRoutes.settings, context: context);
}
''';
    }

    return '''
import 'package:flutter/widgets.dart';

import 'app_routes.dart';

/// Lightweight parsed representation of route path, query parameters,
/// and typed arguments extracted from Flutter's built-in [Navigator].
class RouteData {
  const RouteData({
    required this.path,
    this.queryParameters = const <String, String>{},
    this.arguments,
  });

  factory RouteData.fromSettings(RouteSettings settings) {
    final rawName = settings.name ?? AppRoutes.login;
    final uri = Uri.tryParse(rawName);
    final path = (uri == null || uri.path.isEmpty) ? rawName : uri.path;
    return RouteData(
      path: path,
      queryParameters: uri?.queryParameters ?? const <String, String>{},
      arguments: settings.arguments,
    );
  }

  final String path;
  final Map<String, String> queryParameters;
  final Object? arguments;

  String? query(String key) => queryParameters[key];
  int? intQuery(String key) => int.tryParse(queryParameters[key] ?? '');
  T? arg<T>() => arguments is T ? arguments as T : null;
}

/// Zero-dependency developer-friendly navigation helper built purely on Flutter SDK.
class AppNavigator {
  const AppNavigator._();

  static NavigatorState? _resolveState(BuildContext? context) {
    if (context != null) {
      return Navigator.maybeOf(context);
    }
    return AppRoutes.navigatorKey.currentState;
  }

  static String _buildTarget(String route, [Map<String, String>? query]) {
    if (query == null || query.isEmpty) return route;
    return Uri(path: route, queryParameters: query).toString();
  }

  /// Extracts parsed [RouteData] (path, query parameters, arguments) from [context].
  static RouteData read(BuildContext context) {
    final settings =
        ModalRoute.of(context)?.settings ?? const RouteSettings();
    return RouteData.fromSettings(settings);
  }

  static Future<T?> push<T>(
    String route, {
    BuildContext? context,
    Object? arguments,
    Map<String, String>? query,
  }) async {
    final state = _resolveState(context);
    if (state == null) return null;
    return state.pushNamed<T>(_buildTarget(route, query), arguments: arguments);
  }

  static Future<T?> replace<T>(
    String route, {
    BuildContext? context,
    Object? arguments,
    Map<String, String>? query,
    Object? result,
  }) async {
    final state = _resolveState(context);
    if (state == null) return null;
    return state.pushReplacementNamed<T, Object?>(
      _buildTarget(route, query),
      arguments: arguments,
      result: result,
    );
  }

  static Future<T?> replaceAll<T>(
    String route, {
    BuildContext? context,
    Object? arguments,
    Map<String, String>? query,
  }) async {
    final state = _resolveState(context);
    if (state == null) return null;
    return state.pushNamedAndRemoveUntil<T>(
      _buildTarget(route, query),
      (_) => false,
      arguments: arguments,
    );
  }

  static void pop<T>([T? result, BuildContext? context]) {
    final state = _resolveState(context);
    if (state != null && state.canPop()) {
      state.pop<T>(result);
    }
  }

  static String _normalizePath(String? route) {
    if (route == null || route.isEmpty) return '';
    final uri = Uri.tryParse(route);
    return (uri == null || uri.path.isEmpty) ? route : uri.path;
  }

  static void popUntil(String route, {BuildContext? context}) {
    final state = _resolveState(context);
    final targetPath = _normalizePath(route);
    state?.popUntil(
      (current) => RouteData.fromSettings(current.settings).path == targetPath,
    );
  }

  static Future<void> toLogin({BuildContext? context, Object? arguments}) =>
      replaceAll<void>(AppRoutes.login, context: context, arguments: arguments);

  static Future<void> toUsers({BuildContext? context}) =>
      replaceAll<void>(AppRoutes.users, context: context);

  static Future<void> toSettings({BuildContext? context}) =>
      push<void>(AppRoutes.settings, context: context);
}
''';
  }

  static String router(StateManagement state) {
    if (state == StateManagement.getx) {
      return _getxRouter();
    }
    return _defaultRouter();
  }

  static String _defaultRouter() => '''
import 'package:flutter/material.dart';

import '../../features/demo/presentation/pages/splash_screen.dart';
import '../../features/demo/presentation/pages/login_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/demo/presentation/pages/user_list_screen.dart';
import 'app_navigator.dart';
import 'app_routes.dart';
// arcle:feature_imports

class AppRouter {
  /// Optional global route guard returning `true` when access is allowed.
  /// Leave `null` for unrestricted demo navigation, or wire it to your
  /// repository/session check during app initialization.
  static bool Function()? authGuard;

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final routeData = RouteData.fromSettings(settings);
    final targetPath = routeData.path;

    if (authGuard != null &&
        AppRoutes.isProtected(targetPath) &&
        !authGuard!()) {
      return MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoutes.login),
        builder: (_) => const LoginScreen(),
      );
    }

    switch (targetPath) {
      case AppRoutes.splash:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SplashScreen(),
        );
      case AppRoutes.login:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const LoginScreen(),
        );
      case AppRoutes.users:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const UsersListScreen(),
        );
      case AppRoutes.settings:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SettingsScreen(),
        );
      // arcle:feature_cases
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => NotFoundScreen(routeName: settings.name),
        );
    }
  }
}

/// Friendly fallback page displayed when an unknown named route is requested.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key, this.routeName});

  final String? routeName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Page not found')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.explore_off_outlined, size: 56),
              const SizedBox(height: 16),
              Text(
                'No route matches "\${routeName ?? 'unknown'}"',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => AppNavigator.toLogin(context: context),
                child: const Text('Go Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
''';

  static String _getxRouter() => '''
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../features/demo/presentation/bindings/demo_binding.dart';
import '../../features/demo/presentation/pages/splash_screen.dart';
import '../../features/demo/presentation/pages/login_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/demo/presentation/pages/user_list_screen.dart';
import 'app_navigator.dart';
import 'app_routes.dart';
// arcle:feature_imports

class _AuthGuardMiddleware extends GetMiddleware {
  _AuthGuardMiddleware();

  @override
  RouteSettings? redirect(String? route) {
    final guard = AppRouter.authGuard;
    if (guard == null) return null;
    if (AppRoutes.isProtected(route) && !guard()) {
      return const RouteSettings(name: AppRoutes.login);
    }
    return null;
  }
}

class AppRouter {
  /// Optional global route guard returning `true` when access is allowed.
  /// Leave `null` for unrestricted demo navigation, or wire it to your
  /// repository/session check during app initialization.
  static bool Function()? authGuard;

  static final GetMiddleware guardMiddleware = _AuthGuardMiddleware();

  static final pages = <GetPage>[
    GetPage(
      name: AppRoutes.splash,
      page: () => const SplashScreen(),
      binding: DemoBinding(),
    ),
    GetPage(
      name: AppRoutes.login,
      page: () => const LoginScreen(),
      binding: DemoBinding(),
    ),
    GetPage(
      name: AppRoutes.users,
      page: () => const UsersListScreen(),
      binding: DemoBinding(),
      middlewares: [guardMiddleware],
    ),
    GetPage(
      name: AppRoutes.settings,
      page: () => const SettingsScreen(),
      middlewares: [guardMiddleware],
    ),
    // arcle:feature_pages
  ];

  static final unknownRoute = GetPage<dynamic>(
    name: AppRoutes.notFound,
    page: () => const NotFoundScreen(),
  );
}

/// Friendly fallback page displayed when an unknown named route is requested.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Page not found')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.explore_off_outlined, size: 56),
              const SizedBox(height: 16),
              const Text(
                'The requested route could not be found.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => AppNavigator.toLogin(context: context),
                child: const Text('Go Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
''';
}
