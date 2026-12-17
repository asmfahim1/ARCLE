class AuthGetxTemplates {
  static String getxAuthController() => '''
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../../domain/usecases/check_auth_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';

enum AuthStatus {
  initial,
  loading,
  success,
  failure,
  authenticated,
  unauthenticated,
}

class AuthController extends GetxController {
  AuthController(
    this._loginUseCase,
    this._logoutUseCase, [
    this._checkAuthUseCase,
  ]);

  final LoginUseCase _loginUseCase;
  final LogoutUseCase _logoutUseCase;
  final CheckAuthUseCase? _checkAuthUseCase;

  final email = ''.obs;
  final password = ''.obs;
  final status = AuthStatus.initial.obs;
  final error = RxnString();

  bool checkAuthStatus() {
    final authenticated = _checkAuthUseCase?.call() ?? false;
    status.value = authenticated
        ? AuthStatus.authenticated
        : AuthStatus.unauthenticated;
    return authenticated;
  }

  void setEmail(String value) => email.value = value;

  void setPassword(String value) => password.value = value;

  Future<void> login(
    String email,
    String password, {
    VoidCallback? onSuccess,
    ValueChanged<String>? onFailure,
  }) async {
    if (status.value == AuthStatus.loading) return;
    status.value = AuthStatus.loading;
    error.value = null;
    final result = await _loginUseCase(
      email: email,
      password: password,
    );
    result.fold(
      (failure) {
        status.value = AuthStatus.failure;
        error.value = failure.message;
        onFailure?.call(failure.message);
      },
      (_) {
        status.value = AuthStatus.success;
        onSuccess?.call();
      },
    );
  }

  Future<void> logout() async {
    await _logoutUseCase();
    status.value = AuthStatus.initial;
  }

  void reset() {
    status.value = AuthStatus.initial;
    error.value = null;
  }
}
''';

  static String getxBinding() => '''
import 'package:get/get.dart';

import '../../../../core/network/api_service.dart';
import '../../../../core/services/session_manager.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/sources/auth_remote_data_source.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/check_auth_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';
import '../controller/auth_controller.dart';

class AuthBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => AuthRemoteDataSource(Get.find<ApiService>()), fenix: true);
    Get.lazyPut<AuthRepository>(
      () => AuthRepositoryImpl(
        Get.find<AuthRemoteDataSource>(),
        Get.find<SessionManager>(),
      ),
      fenix: true,
    );
    Get.lazyPut(() => LoginUseCase(Get.find<AuthRepository>()), fenix: true);
    Get.lazyPut(() => LogoutUseCase(Get.find<AuthRepository>()), fenix: true);
    Get.lazyPut(() => CheckAuthUseCase(Get.find<AuthRepository>()), fenix: true);
    Get.lazyPut(
      () => AuthController(
        Get.find<LoginUseCase>(),
        Get.find<LogoutUseCase>(),
        Get.find<CheckAuthUseCase>(),
      ),
      fenix: true,
    );
  }
}
''';

  static String getxLoginScreen() => '''
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../widgets/login_form.dart';

/// Login screen for GetX state management.
///
/// Uses GetX for navigation, dialogs, snackbars, and reactive state.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CommonAppBar(
        title: 'login_title'.tr,
        showBackButton: false,
      ),
      body: SingleChildScrollView(
        padding: Dimensions.allPadding(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LoginForm(),
            SizedBox(height: Dimensions.height(12)),
            CommonButton(
              label: 'settings'.tr,
              onPressed: () => Get.toNamed<void>(AppRoutes.settings),
            ),
          ],
        ),
      ),
    );
  }
}
''';

  static String getxSplashScreen() => '''
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../core/route_handler/app_navigator.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../controller/auth_controller.dart';

/// Splash screen for GetX state management.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.displayDuration = const Duration(seconds: 2),
  });

  final Duration displayDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.displayDuration <= Duration.zero) {
        _checkAuthAndNavigate();
        return;
      }
      _splashTimer = Timer(widget.displayDuration, _checkAuthAndNavigate);
    });
  }

  void _checkAuthAndNavigate() {
    if (!mounted) return;
    final isLoggedIn = Get.find<AuthController>().checkAuthStatus();
    final target =
        isLoggedIn ? AppRoutes.authenticatedRoute : AppRoutes.login;
    unawaited(AppNavigator.replace<void>(target, context: context));
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: primaryColor,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  Icons.blur_on,
                  size: 48,
                  color: primaryColor,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Welcome to Arcle',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Loading your session...',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 24),
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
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
