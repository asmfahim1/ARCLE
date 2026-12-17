import 'package:flavor/core/route_handler/app_navigator.dart';
import 'package:flavor/core/route_handler/app_routes.dart';
import 'package:flavor/features/demo/presentation/bindings/demo_binding.dart';
import 'package:flavor/features/demo/presentation/pages/login_screen.dart';
import 'package:flavor/features/demo/presentation/pages/splash_screen.dart';
import 'package:flavor/features/demo/presentation/pages/user_list_screen.dart';
import 'package:flavor/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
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
