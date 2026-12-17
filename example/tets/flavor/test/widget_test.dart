import 'package:flavor/app/app.dart';
import 'package:flavor/core/network/result.dart';
import 'package:flavor/core/services/error_reporter.dart';
import 'package:flavor/core/services/secure_storage_service.dart';
import 'package:flavor/core/services/session_manager.dart';
import 'package:flavor/features/demo/domain/entities/user_entity.dart';
import 'package:flavor/features/demo/domain/repositories/demo_repository.dart';
import 'package:flavor/features/demo/domain/usecases/check_auth_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/login_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/logout_usecase.dart';
import 'package:flavor/features/demo/presentation/controller/auth_controller.dart';
import 'package:flavor/features/settings/presentation/app_settings_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  testWidgets('App builds', (tester) async {
    Get.testMode = true;
    FlutterSecureStorage.setMockInitialValues({});
    addTearDown(Get.reset);

    final storage = SecureStorageService();
    await storage.init();
    final sessionManager = SessionManager(storage);
    addTearDown(sessionManager.dispose);

    Get.put(storage, permanent: true);
    Get.put(sessionManager, permanent: true);
    Get.put<ErrorReporter>(const DebugErrorReporter(), permanent: true);
    Get.put(AppSettingsController(), permanent: true);
    final repo = _FakeDemoRepository();
    Get.put(
      AuthController(
        LoginUseCase(repo),
        LogoutUseCase(repo),
        CheckAuthUseCase(repo),
      ),
      permanent: true,
    );

    await tester.pumpWidget(const App());
    await tester.pump();
    expect(find.byType(App), findsOneWidget);
  });
}

class _FakeDemoRepository implements DemoRepository {
  @override
  bool get hasActiveSession => false;

  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return const Success(<UserEntity>[]);
  }

  @override
  Future<Result<String>> login(String email, String password) async {
    return const Success('token');
  }

  @override
  Future<Result<void>> logout() async {
    return const Success(null);
  }
}
