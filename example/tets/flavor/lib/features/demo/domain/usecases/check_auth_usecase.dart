import 'package:flavor/features/demo/domain/repositories/demo_repository.dart';

class CheckAuthUseCase {
  CheckAuthUseCase(this._repo);

  final DemoRepository _repo;

  bool call() => _repo.hasActiveSession;
}
