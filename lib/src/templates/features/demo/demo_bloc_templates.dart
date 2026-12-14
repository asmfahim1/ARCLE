class DemoBlocTemplates {
  static String authEvent() => '''
  import 'package:equatable/equatable.dart';
  import 'package:flutter/foundation.dart';
  
  abstract class AuthEvent extends Equatable {
    const AuthEvent();
  
    @override
    List<Object?> get props => [];
  }
  
  class EmailChanged extends AuthEvent {
    const EmailChanged(this.email);
  
    final String email;
  
    @override
    List<Object?> get props => [email];
  }
  
  class PasswordChanged extends AuthEvent {
    const PasswordChanged(this.password);
  
    final String password;
  
    @override
    List<Object?> get props => [password];
  }
  
  class LoginSubmitted extends AuthEvent {
    const LoginSubmitted(
      this.email,
      this.password, {
      this.onSuccess,
      this.onFailure,
    });
  
    final String email;
    final String password;
    final VoidCallback? onSuccess;
    final ValueChanged<String>? onFailure;

  @override
  List<Object?> get props => [email, password];
}

class LogoutRequested extends AuthEvent {
  const LogoutRequested();
}

class CheckAuthStatus extends AuthEvent {
  const CheckAuthStatus();
}
''';

  static String blocAuthState() => '''
import 'package:equatable/equatable.dart';

enum AuthStatus {
  initial,
  loading,
  success,
  failure,
  authenticated,
  unauthenticated,
}

class AuthState extends Equatable {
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
  List<Object?> get props => [email, password, status, message];
}
''';

  static String authBloc() => '''
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/check_auth_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';
import 'auth_event.dart';
import 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc(
    this._loginUseCase,
    this._logoutUseCase, [
    this._checkAuthUseCase,
  ]) : super(const AuthState()) {
    on<EmailChanged>(_onEmailChanged);
    on<PasswordChanged>(_onPasswordChanged);
    on<CheckAuthStatus>(_onCheckAuthStatus);
    on<LoginSubmitted>(_onLogin);
    on<LogoutRequested>(_onLogout);
  }

  final LoginUseCase _loginUseCase;
  final LogoutUseCase _logoutUseCase;
  final CheckAuthUseCase? _checkAuthUseCase;

  void _onEmailChanged(
    EmailChanged event,
    Emitter<AuthState> emit,
  ) {
    emit(state.copyWith(email: event.email));
  }

  void _onPasswordChanged(
    PasswordChanged event,
    Emitter<AuthState> emit,
  ) {
    emit(state.copyWith(password: event.password));
  }

  void _onCheckAuthStatus(
    CheckAuthStatus event,
    Emitter<AuthState> emit,
  ) {
    final authenticated = _checkAuthUseCase?.call() ?? false;
    emit(
      state.copyWith(
        status: authenticated
            ? AuthStatus.authenticated
            : AuthStatus.unauthenticated,
      ),
    );
  }

  Future<void> _onLogin(
    LoginSubmitted event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(status: AuthStatus.loading, clearMessage: true));
    final result = await _loginUseCase(
      email: event.email,
      password: event.password,
    );
    result.fold(
      (failure) {
        emit(state.copyWith(
          status: AuthStatus.failure,
          message: failure.message,
        ));
        event.onFailure?.call(failure.message);
      },
      (_) {
        emit(state.copyWith(status: AuthStatus.success));
        event.onSuccess?.call();
      },
    );
  }

  Future<void> _onLogout(
    LogoutRequested event,
    Emitter<AuthState> emit,
  ) async {
    await _logoutUseCase();
    emit(state.copyWith(status: AuthStatus.initial));
  }
}
''';

  static String usersEvent() => '''
import 'package:equatable/equatable.dart';

abstract class UsersEvent extends Equatable {
  const UsersEvent();

  @override
  List<Object?> get props => [];
}

class LoadUsers extends UsersEvent {
  const LoadUsers();
}

class RefreshUsers extends UsersEvent {
  const RefreshUsers();
}
''';

  static String usersState() => '''
import 'package:equatable/equatable.dart';
import '../../domain/entities/user_entity.dart';

enum UsersStatus { initial, loading, refreshing, success, failure }

class UsersState extends Equatable {
  const UsersState({
    this.status = UsersStatus.initial,
    this.users = const [],
    this.message,
  });

  final UsersStatus status;
  final List<UserEntity> users;
  final String? message;

  UsersState copyWith({
    UsersStatus? status,
    List<UserEntity>? users,
    String? message,
    bool clearMessage = false,
  }) {
    return UsersState(
      status: status ?? this.status,
      users: users ?? this.users,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [status, users, message];
}
''';

  static String usersBloc() => '''
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/get_users_usecase.dart';
import 'users_event.dart';
import 'users_state.dart';

class UsersBloc extends Bloc<UsersEvent, UsersState> {
  UsersBloc(this._getUsersUseCase) : super(const UsersState()) {
    on<LoadUsers>(_onLoad);
    on<RefreshUsers>(_onRefresh);
  }

  final GetUsersUseCase _getUsersUseCase;

  Future<void> _onLoad(LoadUsers event, Emitter<UsersState> emit) async {
    emit(state.copyWith(status: UsersStatus.loading, clearMessage: true));
    final result = await _getUsersUseCase();
    result.fold(
      (failure) => emit(state.copyWith(
        status: UsersStatus.failure,
        message: failure.message,
      )),
      (users) => emit(state.copyWith(
        status: UsersStatus.success,
        users: users,
      )),
    );
  }

  Future<void> _onRefresh(
    RefreshUsers event,
    Emitter<UsersState> emit,
  ) async {
    emit(state.copyWith(status: UsersStatus.refreshing, clearMessage: true));
    final result = await _getUsersUseCase();
    result.fold(
      (failure) => emit(state.copyWith(
        status: UsersStatus.failure,
        message: failure.message,
      )),
      (users) => emit(state.copyWith(
        status: UsersStatus.success,
        users: users,
      )),
    );
  }
}
''';

  static String blocLoginScreen() => '''
import 'package:flutter/material.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../../../../core/localization/app_strings.dart';
import '../widgets/login_form.dart';

/// Login screen for BLoC state management.
/// 
/// This screen is a StatelessWidget that consumes the AuthBloc
/// provided by MultiProvider at the app level.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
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

  static String blocUsersScreen() => '''
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/common_widgets/common_loader.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../../../../core/localization/app_strings.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/users_bloc.dart';
import '../bloc/users_event.dart';
import '../bloc/users_state.dart';
import '../widgets/user_card.dart';

/// Users list screen for BLoC state management.
/// 
/// This screen is a StatelessWidget that consumes the UsersBloc
/// provided by MultiProvider at the app level.
class UsersListScreen extends StatelessWidget {
  const UsersListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CommonAppBar(
        title: context.tr('user_list'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () =>
                context.read<UsersBloc>().add(const RefreshUsers()),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              context.read<AuthBloc>().add(const LogoutRequested());
              Navigator.pushReplacementNamed(context, AppRoutes.login);
            },
          ),
        ],
      ),
      body: BlocBuilder<UsersBloc, UsersState>(
        builder: (context, state) {
          switch (state.status) {
            case UsersStatus.loading:
            case UsersStatus.refreshing:
              return const CommonLoader();
            case UsersStatus.failure:
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(state.message ?? 'Error'),
                    SizedBox(height: Dimensions.height(12)),
                    CommonButton(
                      label: context.tr('retry'),
                      onPressed: () =>
                          context.read<UsersBloc>().add(const LoadUsers()),
                    ),
                  ],
                ),
              );
            case UsersStatus.success:
              return ListView.builder(
                padding: Dimensions.allPadding(16),
                itemCount: state.users.length,
                itemBuilder: (_, index) => UserCard(user: state.users[index]),
              );
            case UsersStatus.initial:
              return const SizedBox.shrink();
          }
        },
      ),
    );
  }
}
''';

  static String blocSplashScreen() => '''
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/route_handler/app_navigator.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';

/// Splash screen for BLoC state management.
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
      if (mounted) {
        context.read<AuthBloc>().add(const CheckAuthStatus());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (previous, current) =>
          previous.status != current.status &&
          (current.status == AuthStatus.authenticated ||
              current.status == AuthStatus.unauthenticated),
      listener: (context, state) {
        final target = state.status == AuthStatus.authenticated
            ? AppRoutes.users
            : AppRoutes.login;
        unawaited(AppNavigator.replace<void>(target, context: context));
      },
      child: Scaffold(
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
                    Icons.auto_awesome,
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
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Preparing your workspace...',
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
      ),
    );
  }
}
''';
}
