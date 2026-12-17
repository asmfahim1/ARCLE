import 'dart:async';

import 'package:flavor/core/route_handler/app_routes.dart';
import 'package:flavor/core/services/secure_storage_service.dart';
import 'package:flutter/material.dart';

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
