import 'package:flavor/features/demo/domain/usecases/check_auth_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/login_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/logout_usecase.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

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
    final result = await _loginUseCase(email: email, password: password);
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
