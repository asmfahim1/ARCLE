class DemoGetxTemplates {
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

  static String getxUsersController() => '''
import 'package:get/get.dart';

import '../../domain/entities/user_entity.dart';
import '../../domain/usecases/get_users_usecase.dart';

class UsersController extends GetxController {
  UsersController(this._getUsersUseCase);

  final GetUsersUseCase _getUsersUseCase;

  final users = <UserEntity>[].obs;
  final loading = false.obs;
  final error = RxnString();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    loading.value = true;
    error.value = null;
    final result = await _getUsersUseCase();
    result.fold(
      (failure) => error.value = failure.message,
      (list) => users.assignAll(list),
    );
    loading.value = false;
  }
}
''';

  static String getxBinding() => '''
import 'package:get/get.dart';

import '../../../../core/network/api_service.dart';
import '../../../../core/services/session_manager.dart';
import '../../data/repositories/demo_repository_impl.dart';
import '../../data/sources/demo_remote_data_source.dart';
import '../../domain/repositories/demo_repository.dart';
import '../../domain/usecases/check_auth_usecase.dart';
import '../../domain/usecases/get_users_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';
import '../controller/auth_controller.dart';
import '../controller/users_controller.dart';

class DemoBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => DemoRemoteDataSource(Get.find<ApiService>()));
    Get.lazyPut<DemoRepository>(
      () => DemoRepositoryImpl(
        Get.find<DemoRemoteDataSource>(),
        Get.find<SessionManager>(),
      ),
    );
    Get.lazyPut(() => LoginUseCase(Get.find<DemoRepository>()));
    Get.lazyPut(() => LogoutUseCase(Get.find<DemoRepository>()));
    Get.lazyPut(() => GetUsersUseCase(Get.find<DemoRepository>()));
    Get.lazyPut(() => CheckAuthUseCase(Get.find<DemoRepository>()));
    Get.lazyPut(
      () => AuthController(
        Get.find<LoginUseCase>(),
        Get.find<LogoutUseCase>(),
        Get.find<CheckAuthUseCase>(),
      ),
    );
    Get.lazyPut(() => UsersController(Get.find<GetUsersUseCase>()));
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

  static String getxUsersScreen() => '''
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/common_widgets/common_loader.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/utils/dialogs.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../../../../core/services/session_manager.dart';
import '../controller/auth_controller.dart';
import '../controller/users_controller.dart';
import '../widgets/user_card.dart';

/// Users list screen for GetX state management.
/// 
/// Uses GetX for navigation, dialogs, bottom sheets, and reactive state.
class UsersListScreen extends StatelessWidget {
  const UsersListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final usersController = Get.find<UsersController>();
    final authController = Get.find<AuthController>();
    
    return Scaffold(
      appBar: CommonAppBar(
        title: 'user_list'.tr,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: usersController.load,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => _showLogoutConfirmation(authController),
          ),
        ],
      ),
      body: Obx(() {
        if (usersController.loading.value) {
          return const CommonLoader();
        }
        
        if (usersController.error.value != null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 64,
                  color: Get.theme.colorScheme.error,
                ),
                SizedBox(height: Dimensions.height(16)),
                Text(usersController.error.value ?? 'Error'),
                SizedBox(height: Dimensions.height(12)),
                CommonButton(
                  label: 'retry'.tr,
                  onPressed: usersController.load,
                ),
              ],
            ),
          );
        }
        
        return ListView.builder(
          padding: Dimensions.allPadding(16),
          itemCount: usersController.users.length,
          itemBuilder: (_, index) => UserCard(user: usersController.users[index]),
        );
      }),
      floatingActionButton: FloatingActionButton(
        onPressed: _showSessionInfo,
        child: const Icon(Icons.info_outline),
      ),
    );
  }

  /// Shows logout confirmation using GetX dialog.
  Future<void> _showLogoutConfirmation(AuthController authController) async {
    final confirmed = await AppDialogs.showConfirm(
      title: 'logout'.tr,
      message: 'logout_confirm'.tr,
      confirmText: 'logout'.tr,
      cancelText: 'cancel'.tr,
    );
    if (!confirmed) return;
    await authController.logout();
    await Get.offAllNamed<void>(AppRoutes.login);
  }

  /// Shows session info using GetX bottom sheet.
  Future<void> _showSessionInfo() async {
    final session = Get.find<SessionManager>();
    final token = await session.getToken() ?? 'No token';

    await Get.bottomSheet<void>(
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Get.theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Get.theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'session_info'.tr,
              style: Get.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Text(
              'Token:',
              style: Get.textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Get.theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                token,
                style: Get.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Get.back<void>(),
                child: Text('close'.tr),
              ),
            ),
          ],
        ),
      ),
      isScrollControlled: true,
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
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isLoggedIn = Get.find<AuthController>().checkAuthStatus();
      final target = isLoggedIn ? AppRoutes.users : AppRoutes.login;
      unawaited(AppNavigator.replace<void>(target, context: context));
    });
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
