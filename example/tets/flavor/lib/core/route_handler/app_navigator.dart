import 'package:flavor/core/route_handler/app_routes.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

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
    final settings =
        ModalRoute.of(context)?.settings ??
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
