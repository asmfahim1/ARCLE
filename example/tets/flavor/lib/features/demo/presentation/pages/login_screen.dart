import 'package:flavor/core/common_widgets/common_app_bar.dart';
import 'package:flavor/core/common_widgets/common_button.dart';
import 'package:flavor/core/route_handler/app_routes.dart';
import 'package:flavor/core/theme_manager/dimensions.dart';
import 'package:flavor/features/demo/presentation/widgets/login_form.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Login screen for GetX state management.
///
/// Uses GetX for navigation, dialogs, snackbars, and reactive state.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CommonAppBar(title: 'login_title'.tr, showBackButton: false),
      body: SingleChildScrollView(
        padding: Dimensions.allPadding(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LoginForm(),
            SizedBox(height: Dimensions.height(12)),
            CommonButton(
              label: 'settings'.tr,
              onPressed: () => Get.toNamed<void>(AppRoutes.settings),
            ),
          ],
        ),
      ),
    );
  }
}
