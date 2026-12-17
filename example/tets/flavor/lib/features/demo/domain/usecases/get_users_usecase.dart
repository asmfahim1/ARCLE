import 'package:flavor/core/network/result.dart';
import 'package:flavor/features/demo/domain/entities/user_entity.dart';
import 'package:flavor/features/demo/domain/repositories/demo_repository.dart';

class GetUsersUseCase {
  GetUsersUseCase(this._repo);

  final DemoRepository _repo;

  Future<Result<List<UserEntity>>> call() {
    return _repo.getUsers();
  }
}
