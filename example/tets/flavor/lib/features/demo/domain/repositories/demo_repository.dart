import 'package:flavor/core/network/result.dart';
import 'package:flavor/features/demo/domain/entities/user_entity.dart';

abstract class DemoRepository {
  /// Auth
  bool get hasActiveSession;
  Future<Result<String>> login(String email, String password);
  Future<Result<void>> logout();

  /// Users
  Future<Result<List<UserEntity>>> getUsers();
}
