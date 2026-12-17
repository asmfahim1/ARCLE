import 'package:flavor/core/common_widgets/common_button.dart';
import 'package:flavor/core/common_widgets/common_text_field.dart';
import 'package:flavor/core/localization/getx_localization.dart';
import 'package:flavor/core/network/result.dart';
import 'package:flavor/core/services/secure_storage_service.dart';
import 'package:flavor/features/demo/domain/entities/user_entity.dart';
import 'package:flavor/features/demo/domain/repositories/demo_repository.dart';
import 'package:flavor/features/demo/domain/usecases/check_auth_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/login_usecase.dart';
import 'package:flavor/features/demo/domain/usecases/logout_usecase.dart';
import 'package:flavor/features/demo/presentation/controller/auth_controller.dart';
import 'package:flavor/features/demo/presentation/pages/login_screen.dart';
import 'package:flavor/features/settings/presentation/app_settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  setUp(() async {
    Get.testMode = true;
    FlutterSecureStorage.setMockInitialValues({});
    final storage = SecureStorageService();
    await storage.init();
    Get.put(storage, permanent: true);
    final repo = _FakeDemoRepository();
    Get.put(AppSettingsController(), permanent: true);
    Get.put(
      AuthController(
        LoginUseCase(repo),
        LogoutUseCase(repo),
        CheckAuthUseCase(repo),
      ),
      permanent: true,
    );
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('Login screen renders', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        translations: Language(),
        locale: const Locale('en', 'US'),
        home: const LoginScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CommonTextField), findsNWidgets(2));
    expect(find.byType(CommonButton), findsNWidgets(2));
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
