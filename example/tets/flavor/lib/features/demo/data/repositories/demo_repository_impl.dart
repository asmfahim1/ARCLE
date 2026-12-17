import 'package:flavor/core/network/api_failure.dart';
import 'package:flavor/core/network/base_response.dart';
import 'package:flavor/core/network/result.dart';
import 'package:flavor/core/services/session_manager.dart';
import 'package:flavor/features/demo/data/models/login_request.dart';
import 'package:flavor/features/demo/data/models/user_model.dart';
import 'package:flavor/features/demo/data/sources/demo_remote_data_source.dart';
import 'package:flavor/features/demo/domain/entities/user_entity.dart';
import 'package:flavor/features/demo/domain/repositories/demo_repository.dart';

class DemoRepositoryImpl implements DemoRepository {
  DemoRepositoryImpl(this._remote, this._sessionManager);

  final DemoRemoteDataSource _remote;
  final SessionManager _sessionManager;

  @override
  bool get hasActiveSession => _sessionManager.isAuthenticated;

  @override
  Future<Result<String>> login(String email, String password) async {
    if (email.isEmpty || password.isEmpty) {
      return const Failure(
        ValidationFailure('Please enter email and password'),
      );
    }
    final result = await ResponseHandler.handle<Map<String, dynamic>>(
      request: () =>
          _remote.login(LoginRequest(email: email, password: password)),
      fromJson: (json) => json,
    );
    return result.fold((failure) => Failure(failure), (data) async {
      final token = data['token']?.toString() ?? '';
      await _sessionManager.saveSession(accessToken: token);
      return Success(token);
    });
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
