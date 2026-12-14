class DemoRiverpodTemplates {
  static String riverpodProviders() => '''
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/providers.dart';
import '../../domain/repositories/demo_repository.dart';
import '../../domain/usecases/check_auth_usecase.dart';
import '../../domain/usecases/get_users_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';
import '../../data/repositories/demo_repository_impl.dart';
import '../../data/sources/demo_remote_data_source.dart';

/// Remote data source provider for demo feature.
final demoRemoteDataSourceProvider = Provider<DemoRemoteDataSource>((ref) {
  return DemoRemoteDataSource(ref.watch(apiServiceProvider));
});

/// Repository provider for demo feature.
final demoRepositoryProvider = Provider<DemoRepository>((ref) {
  return DemoRepositoryImpl(
    ref.watch(demoRemoteDataSourceProvider),
    ref.watch(sessionManagerProvider),
  );
});

/// Login use case provider.
final loginUseCaseProvider = Provider<LoginUseCase>((ref) {
  return LoginUseCase(ref.watch(demoRepositoryProvider));
});

/// Logout use case provider.
final logoutUseCaseProvider = Provider<LogoutUseCase>((ref) {
  return LogoutUseCase(ref.watch(demoRepositoryProvider));
});

/// Get users use case provider.
final getUsersUseCaseProvider = Provider<GetUsersUseCase>((ref) {
  return GetUsersUseCase(ref.watch(demoRepositoryProvider));
});

/// Check authentication status use case provider.
final checkAuthUseCaseProvider = Provider<CheckAuthUseCase>((ref) {
  return CheckAuthUseCase(ref.watch(demoRepositoryProvider));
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
import '../state/auth_state.dart';
import '../providers/demo_providers.dart';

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

  static String riverpodUsersNotifier() => '''
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/user_entity.dart';
import '../../domain/usecases/get_users_usecase.dart';
import '../providers/demo_providers.dart';

/// State class for users list.
class UsersState {
  const UsersState({
    this.loading = false,
    this.users = const [],
    this.message,
  });

  final bool loading;
  final List<UserEntity> users;
  final String? message;

  bool get hasError => message != null;
  bool get isEmpty => users.isEmpty && !loading && !hasError;

  UsersState copyWith({
    bool? loading,
    List<UserEntity>? users,
    String? message,
    bool clearMessage = false,
  }) {
    return UsersState(
      loading: loading ?? this.loading,
      users: users ?? this.users,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

/// Users notifier for managing user list (Riverpod 3+).
class UsersNotifier extends Notifier<UsersState> {
  @override
  UsersState build() => const UsersState();

  GetUsersUseCase get _getUsersUseCase => ref.read(getUsersUseCaseProvider);

  /// Load users from the API.
  Future<void> load() async {
    state = state.copyWith(loading: true, clearMessage: true);
    final result = await _getUsersUseCase();
    result.fold(
      (failure) => state = state.copyWith(
        loading: false,
        message: failure.message,
      ),
      (users) => state = state.copyWith(
        loading: false,
        users: users,
      ),
    );
  }

  /// Refresh users (alias for load with visual feedback).
  Future<void> refresh() async => load();

  /// Clear the users list.
  void clear() {
    state = const UsersState();
  }
}

/// Users provider using NotifierProvider.
final usersProvider = NotifierProvider<UsersNotifier, UsersState>(
  UsersNotifier.new,
);
''';

  static String riverpodLoginScreen() => '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../../../../core/localization/app_strings.dart';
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

  static String riverpodUsersScreen() => '''
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/common_widgets/common_loader.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/localization/app_strings.dart';
import '../notifiers/auth_notifier.dart';
import '../notifiers/users_notifier.dart';
import '../widgets/user_card.dart';

/// Users list screen for Riverpod state management.
/// 
/// Uses ConsumerWidget to automatically rebuild when state changes.
class UsersListScreen extends ConsumerStatefulWidget {
  const UsersListScreen({super.key});

  @override
  ConsumerState<UsersListScreen> createState() => _UsersListScreenState();
}

class _UsersListScreenState extends ConsumerState<UsersListScreen> {
  @override
  void initState() {
    super.initState();
    // Load users when screen initializes
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(ref.read(usersProvider.notifier).load()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final usersState = ref.watch(usersProvider);
    final usersNotifier = ref.read(usersProvider.notifier);
    final authNotifier = ref.read(authProvider.notifier);

    return Scaffold(
      appBar: CommonAppBar(
        title: context.tr('user_list'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: usersNotifier.load,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await authNotifier.logout();
              if (context.mounted) {
                unawaited(
                  Navigator.pushReplacementNamed(context, AppRoutes.login),
                );
              }
            },
          ),
        ],
      ),
      body: _buildBody(context, usersState, usersNotifier),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showSessionInfo(context),
        child: const Icon(Icons.info_outline),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    UsersState usersState,
    UsersNotifier usersNotifier,
  ) {
    if (usersState.loading && usersState.users.isEmpty) {
      return const CommonLoader();
    }

    if (usersState.hasError && usersState.users.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(usersState.message ?? 'Error'),
            const SizedBox(height: 12),
            CommonButton(
              label: context.tr('retry'),
              onPressed: usersNotifier.load,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: usersNotifier.refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: usersState.users.length,
        itemBuilder: (_, index) => UserCard(user: usersState.users[index]),
      ),
    );
  }

  Future<void> _showSessionInfo(BuildContext context) async {
    final session = ref.read(sessionManagerProvider);
    final token = await session.getToken() ?? 'No token';

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(context.tr('session_info')),
        content: SelectableText('Token: \$token'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('close')),
          ),
        ],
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
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isLoggedIn = ref.read(authProvider.notifier).checkAuthStatus();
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
