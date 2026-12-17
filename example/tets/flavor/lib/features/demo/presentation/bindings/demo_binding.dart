import 'package:flavor/core/network/api_service.dart';
import 'package:flavor/core/services/session_manager.dart';
import 'package:flavor/features/demo/data/repositories/demo_repository_impl.dart';
import 'package:flavor/features/demo/data/sources/demo_remote_data_source.dart';
import 'package:flavor/features/demo/domain/repositories/demo_repository.dart';
import 'package:flavor/features/demo/domain/usecases/check_auth_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/get_users_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/login_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/logout_usecase.dart';
import 'package:flavor/features/demo/presentation/controller/auth_controller.dart';
import 'package:flavor/features/demo/presentation/controller/users_controller.dart';
import 'package:get/get.dart';

class DemoBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => DemoRemoteDataSource(Get.find<ApiService>()));
    Get.lazyPut<DemoRepository>(
      () => DemoRepositoryImpl(
        Get.find<DemoRemoteDataSource>(),
        Get.find<SessionManager>(),
      ),
    );
    Get.lazyPut(() => LoginUseCase(Get.find<DemoRepository>()));
    Get.lazyPut(() => LogoutUseCase(Get.find<DemoRepository>()));
    Get.lazyPut(() => GetUsersUseCase(Get.find<DemoRepository>()));
    Get.lazyPut(() => CheckAuthUseCase(Get.find<DemoRepository>()));
    Get.lazyPut(
      () => AuthController(
        Get.find<LoginUseCase>(),
        Get.find<LogoutUseCase>(),
        Get.find<CheckAuthUseCase>(),
      ),
    );
    Get.lazyPut(() => UsersController(Get.find<GetUsersUseCase>()));
  }
}
