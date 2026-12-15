import '../../../state_management.dart';

class DemoSharedTemplates {
  static String readme() => '''
# Demo Feature

This demo shows how to structure a feature using Clean Architecture:

- **data**: Remote data sources and repository implementations
- **domain**: Entities, repository contracts, and use cases
- **presentation**: UI screens, widgets, and state management
  - **pages**: Screen widgets (StatelessWidget)
  - **widgets**: Reusable UI components
  - **bloc/controller/notifiers**: State management classes
''';

  // ==========================================================================
  // Shared Widget Templates
  // ==========================================================================

  static String userCard() => '''
import 'package:flutter/material.dart';
import '../../domain/entities/user_entity.dart';

/// A reusable card widget for displaying user information.
class UserCard extends StatelessWidget {
  const UserCard({super.key, required this.user});

  final UserEntity user;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Text(
            user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(user.name),
        subtitle: Text(user.email),
      ),
    );
  }
}
''';

  static String loginFormWidget(StateManagement state) {
    switch (state) {
      case StateManagement.bloc:
        return '''
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/common_widgets/common_text_field.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/route_handler/app_navigator.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/utils/dialogs.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';

/// Login form widget for BLoC state management.
class LoginForm extends StatelessWidget {
  const LoginForm({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('login_hint'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            SizedBox(height: Dimensions.height(16)),
            CommonTextField(
              labelText: context.tr('email'),
              keyboardType: TextInputType.emailAddress,
              onChanged: (value) =>
                  context.read<AuthBloc>().add(EmailChanged(value.trim())),
            ),
            SizedBox(height: Dimensions.height(12)),
            CommonTextField(
              labelText: context.tr('password'),
              obscureText: true,
              onChanged: (value) =>
                  context.read<AuthBloc>().add(PasswordChanged(value.trim())),
            ),
            SizedBox(height: Dimensions.height(20)),
            CommonButton(
              label: context.tr('login'),
              isLoading: state.status == AuthStatus.loading,
              onPressed: () => context
                  .read<AuthBloc>()
                  .add(
                    LoginSubmitted(
                      state.email,
                      state.password,
                      onSuccess: () => AppNavigator.replace<void>(
                        AppRoutes.users,
                        context: context,
                      ),
                      onFailure: AppDialogs.showError,
                    ),
                  ),
            ),
          ],
        );
      },
    );
  }
}
''';
      case StateManagement.getx:
        return '''
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/common_widgets/common_text_field.dart';
import '../../../../core/route_handler/app_navigator.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/utils/dialogs.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../controller/auth_controller.dart';

/// Login form widget for GetX state management.
class LoginForm extends StatelessWidget {
  const LoginForm({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<AuthController>();
    return Obx(() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'login_hint'.tr,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            SizedBox(height: Dimensions.height(16)),
            CommonTextField(
              labelText: 'email'.tr,
              keyboardType: TextInputType.emailAddress,
              onChanged: controller.setEmail,
            ),
            SizedBox(height: Dimensions.height(12)),
            CommonTextField(
              labelText: 'password'.tr,
              obscureText: true,
              onChanged: controller.setPassword,
            ),
            SizedBox(height: Dimensions.height(20)),
            CommonButton(
              label: 'login'.tr,
              isLoading: controller.status.value == AuthStatus.loading,
              onPressed: () => controller.login(
                controller.email.value,
                controller.password.value,
                onSuccess: () => AppNavigator.replace<void>(
                  AppRoutes.users,
                  context: context,
                ),
                onFailure: AppDialogs.showError,
              ),
            ),
          ],
        ));
  }
}
''';
      case StateManagement.riverpod:
        return '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/common_widgets/common_text_field.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/route_handler/app_navigator.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/utils/dialogs.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../notifiers/auth_notifier.dart';
import '../state/auth_state.dart';

/// Login form widget for Riverpod state management.
class LoginForm extends ConsumerWidget {
  const LoginForm({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final notifier = ref.read(authProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr('login_hint'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        SizedBox(height: Dimensions.height(16)),
        CommonTextField(
          labelText: context.tr('email'),
          keyboardType: TextInputType.emailAddress,
          onChanged: (value) => notifier.updateEmail(value.trim()),
        ),
        SizedBox(height: Dimensions.height(12)),
        CommonTextField(
          labelText: context.tr('password'),
          obscureText: true,
          onChanged: (value) => notifier.updatePassword(value.trim()),
        ),
        SizedBox(height: Dimensions.height(20)),
        CommonButton(
          label: context.tr('login'),
          isLoading: auth.status == AuthStatus.loading,
          onPressed: () => notifier.login(
            onSuccess: () => AppNavigator.replace<void>(
              AppRoutes.users,
              context: context,
            ),
            onFailure: AppDialogs.showError,
          ),
        ),
      ],
    );
  }
}
''';
    }
  }

  static String userEntity() => '''
class UserEntity {
  const UserEntity({
    required this.id,
    required this.name,
    required this.email,
  });

  final int id;
  final String name;
  final String email;
}
''';

  static String demoRepository() => '''
import '../../../../core/network/result.dart';
import '../entities/user_entity.dart';

abstract class DemoRepository {
  /// Auth
  bool get hasActiveSession;
  Future<Result<String>> login(String email, String password);
  Future<Result<void>> logout();

  /// Users
  Future<Result<List<UserEntity>>> getUsers();
}
''';

  static String loginUsecase(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    return '''
$injectableImport
import '../../../../core/network/result.dart';
import '../repositories/demo_repository.dart';

${injectableAnno}class LoginUseCase {
  LoginUseCase(this._repo);

  final DemoRepository _repo;

  Future<Result<String>> call({
    required String email,
    required String password,
  }) {
    return _repo.login(email, password);
  }
}
''';
  }

  static String getUsersUsecase(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    return '''
$injectableImport
import '../../../../core/network/result.dart';
import '../entities/user_entity.dart';
import '../repositories/demo_repository.dart';

${injectableAnno}class GetUsersUseCase {
  GetUsersUseCase(this._repo);

  final DemoRepository _repo;

  Future<Result<List<UserEntity>>> call() {
    return _repo.getUsers();
  }
}
''';
  }

  static String logoutUsecase(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    return '''
$injectableImport
import '../../../../core/network/result.dart';
import '../repositories/demo_repository.dart';

${injectableAnno}class LogoutUseCase {
  LogoutUseCase(this._repo);
  final DemoRepository _repo;

  Future<Result<void>> call() {
    return _repo.logout();
  }
}
''';
  }

  static String checkAuthUsecase(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    return '''
$injectableImport
import '../repositories/demo_repository.dart';

${injectableAnno}class CheckAuthUseCase {
  CheckAuthUseCase(this._repo);

  final DemoRepository _repo;

  bool call() => _repo.hasActiveSession;
}
''';
  }

  static String loginRequest() => '''
class LoginRequest {
  LoginRequest({required this.email, required this.password});

  final String email;
  final String password;

  Map<String, dynamic> toJson() => {
        'email': email,
        'password': password,
      };
}
''';

  static String userModel() => '''
import '../../domain/entities/user_entity.dart';

class UserModel extends UserEntity {
  const UserModel({
    required super.id,
    required super.name,
    required super.email,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      email: _asString(json['email']),
    );
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static String _asString(dynamic value) {
    if (value is String) return value;
    if (value is num || value is bool) return value.toString();
    return '';
  }
}
''';

  static String remoteDataSource(StateManagement state, NetworkClient network) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    final clientImport = network.isHttp
        ? "import '../../../../core/network/http_client.dart';\n"
        : "import 'package:dio/dio.dart';\n";
    final responseType = network.isHttp ? 'ApiResponse' : 'Response<dynamic>';

    return '''
import 'dart:async';
$clientImport$injectableImport
import '../../../../core/network/api_service.dart';
import '../models/login_request.dart';

$injectableAnno
class DemoRemoteDataSource {
  DemoRemoteDataSource(this._apiService);

  final ApiService _apiService;

  /// Demo login. Replace with your real API later.
  Future<$responseType> login(LoginRequest request) async {
    return _apiService.post('/auth/login', data: request.toJson());
  }

  /// Fetch users from JSONPlaceholder.
  Future<$responseType> fetchUsers() async {
    return _apiService.get('/users');
  }
}
''';
  }

  static String demoRepositoryImpl(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@LazySingleton(as: DemoRepository)\n'
        : '';
    return '''
$injectableImport
import '../../../../core/network/api_failure.dart';
import '../../../../core/network/base_response.dart';
import '../../../../core/services/session_manager.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/demo_repository.dart';
import '../models/login_request.dart';
import '../models/user_model.dart';
import '../sources/demo_remote_data_source.dart';

$injectableAnno
class DemoRepositoryImpl implements DemoRepository {
  DemoRepositoryImpl(this._remote, this._sessionManager);

  final DemoRemoteDataSource _remote;
  final SessionManager _sessionManager;

  @override
  bool get hasActiveSession => _sessionManager.isAuthenticated;

  @override
  Future<Result<String>> login(String email, String password) async {
    if (email.isEmpty || password.isEmpty) {
      return const Failure(ValidationFailure('Please enter email and password'));
    }
    final result = await ResponseHandler.handle<Map<String, dynamic>>(
      request: () => _remote.login(
        LoginRequest(email: email, password: password),
      ),
      fromJson: (json) => json,
    );
    return result.fold(
      (failure) => Failure(failure),
      (data) async {
        final token = data['token']?.toString() ?? '';
        await _sessionManager.saveSession(accessToken: token);
        return Success(token);
      },
    );
  }

  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return ResponseHandler.handleList(
      request: () => _remote.fetchUsers(),
      fromJson: (json) => UserModel.fromJson(json),
    );
  }

  @override
  Future<Result<void>> logout() async {
    try {
      await _sessionManager.clearToken();
      return const Success(null);
    } catch (e, stack) {
      return Failure(AppFailure.fromException(e, stack));
    }
  }
}
''';
  }
}
