import 'package:flavor/core/network/result.dart';
import 'package:flavor/features/demo/domain/repositories/demo_repository.dart';

class LogoutUseCase {
  LogoutUseCase(this._repo);
  final DemoRepository _repo;

  Future<Result<void>> call() {
    return _repo.logout();
  }
}
