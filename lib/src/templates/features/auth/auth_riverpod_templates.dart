class AuthRiverpodTemplates {
  static String riverpodProviders() => '''
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/providers.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/sources/auth_remote_data_source.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/check_auth_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';

/// Remote data source provider for auth feature.
final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(ref.watch(apiServiceProvider));
});

/// Repository provider for auth feature.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    ref.watch(authRemoteDataSourceProvider),
    ref.watch(sessionManagerProvider),
  );
});

/// Login use case provider.
final loginUseCaseProvider = Provider<LoginUseCase>((ref) {
  return LoginUseCase(ref.watch(authRepositoryProvider));
});

/// Logout use case provider.
final logoutUseCaseProvider = Provider<LogoutUseCase>((ref) {
  return LogoutUseCase(ref.watch(authRepositoryProvider));
});

/// Check authentication status use case provider.
final checkAuthUseCaseProvider = Provider<CheckAuthUseCase>((ref) {
  return CheckAuthUseCase(ref.watch(authRepositoryProvider));
});
''';

  static String riverpodAuthState() => '''
import 'package:flutter/foundation.dart';

enum AuthStatus {
  initial,
  loading,
  success,
  failure,
  authenticated,
  unauthenticated,
}

/// Immutable auth state for Riverpod state management.
@immutable
class AuthState {
  const AuthState({
    this.email = '',
    this.password = '',
    this.status = AuthStatus.initial,
    this.message,
  });

  final String email;
  final String password;
  final AuthStatus status;
  final String? message;

  bool get isLoading => status == AuthStatus.loading;
  bool get isSuccess => status == AuthStatus.success;
  bool get isFailure => status == AuthStatus.failure;

  AuthState copyWith({
    String? email,
    String? password,
    AuthStatus? status,
    String? message,
    bool clearMessage = false,
  }) {
    return AuthState(
      email: email ?? this.email,
      password: password ?? this.password,
      status: status ?? this.status,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthState &&
        other.email == email &&
        other.password == password &&
        other.status == status &&
        other.message == message;
  }

  @override
  int get hashCode => Object.hash(email, password, status, message);
}
''';

  static String riverpodAuthNotifier() => '''
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/usecases/check_auth_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';
import '../providers/auth_providers.dart';
import '../state/auth_state.dart';

/// Auth notifier for handling authentication logic (Riverpod 3+).
class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  LoginUseCase get _loginUseCase => ref.read(loginUseCaseProvider);
  LogoutUseCase get _logoutUseCase => ref.read(logoutUseCaseProvider);
  CheckAuthUseCase get _checkAuthUseCase => ref.read(checkAuthUseCaseProvider);

  bool checkAuthStatus() {
    final authenticated = _checkAuthUseCase();
    state = state.copyWith(
      status: authenticated
          ? AuthStatus.authenticated
          : AuthStatus.unauthenticated,
    );
    return authenticated;
  }

  void updateEmail(String value) {
    state = state.copyWith(email: value);
  }

  void updatePassword(String value) {
    state = state.copyWith(password: value);
  }

  /// Attempt to login with email and password.
  Future<void> login({
    VoidCallback? onSuccess,
    ValueChanged<String>? onFailure,
  }) async {
    if (state.status == AuthStatus.loading) return;
    state = state.copyWith(status: AuthStatus.loading, clearMessage: true);
    final result = await _loginUseCase(
      email: state.email,
      password: state.password,
    );
    result.fold(
      (failure) {
        state = state.copyWith(
          status: AuthStatus.failure,
          message: failure.message,
        );
        onFailure?.call(failure.message);
      },
      (_) {
        state = state.copyWith(status: AuthStatus.success);
        onSuccess?.call();
      },
    );
  }

  /// Logout and reset state.
  Future<void> logout() async {
    await _logoutUseCase();
    state = state.copyWith(status: AuthStatus.initial, clearMessage: true);
  }

  /// Reset state to initial (useful after handling errors).
  void reset() {
    state = const AuthState();
  }
}

/// Auth provider using NotifierProvider.
final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
''';

  static String riverpodLoginScreen() => '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../widgets/login_form.dart';

/// Login screen for Riverpod state management.
///
/// Uses ConsumerWidget to automatically rebuild when state changes.
class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: CommonAppBar(
        title: context.tr('login_title'),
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
              label: context.tr('settings'),
              onPressed: () => Navigator.pushNamed(context, AppRoutes.settings),
            ),
          ],
        ),
      ),
    );
  }
}
''';

  static String riverpodSplashScreen() => '''
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/route_handler/app_navigator.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../notifiers/auth_notifier.dart';

/// Splash screen for Riverpod state management.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({
    super.key,
    this.displayDuration = const Duration(seconds: 2),
  });

  final Duration displayDuration;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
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
    final isLoggedIn = ref.read(authProvider.notifier).checkAuthStatus();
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
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.waving_hand_rounded,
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
                'Finalizing setup...',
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
