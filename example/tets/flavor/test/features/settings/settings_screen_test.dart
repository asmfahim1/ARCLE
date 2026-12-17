import 'package:flavor/core/localization/getx_localization.dart';
import 'package:flavor/core/services/secure_storage_service.dart';
import 'package:flavor/features/settings/presentation/app_settings_controller.dart';
import 'package:flavor/features/settings/presentation/settings_screen.dart';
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
    Get.put(AppSettingsController(), permanent: true);
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('Settings screen renders', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        translations: Language(),
        locale: const Locale('en', 'US'),
        home: const SettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });
}
