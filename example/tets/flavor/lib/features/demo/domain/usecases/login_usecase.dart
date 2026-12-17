import 'package:flavor/core/network/result.dart';
import 'package:flavor/features/demo/domain/repositories/demo_repository.dart';

class LoginUseCase {
  LoginUseCase(this._repo);

  final DemoRepository _repo;

  Future<Result<String>> call({
    required String email,
    required String password,
  }) {
    return _repo.login(email, password);
  }
}
