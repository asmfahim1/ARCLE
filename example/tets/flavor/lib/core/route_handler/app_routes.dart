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
  static const Set<String> publicRoutes = {splash, login, notFound};

  /// Returns `true` when [route] requires an authenticated session.
  static bool isProtected(String? route) {
    if (route == null || route.isEmpty) return false;
    final parsed = Uri.tryParse(route);
    final path = (parsed == null || parsed.path.isEmpty) ? route : parsed.path;
    return !publicRoutes.contains(path);
  }
}
