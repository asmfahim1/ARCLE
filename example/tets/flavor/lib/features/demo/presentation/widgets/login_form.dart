import 'package:flavor/core/common_widgets/common_button.dart';
import 'package:flavor/core/common_widgets/common_text_field.dart';
import 'package:flavor/core/route_handler/app_navigator.dart';
import 'package:flavor/core/route_handler/app_routes.dart';
import 'package:flavor/core/theme_manager/dimensions.dart';
import 'package:flavor/core/utils/dialogs.dart';
import 'package:flavor/features/demo/presentation/controller/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Login form widget for GetX state management.
class LoginForm extends StatelessWidget {
  const LoginForm({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<AuthController>();
    return Obx(
      () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('login_hint'.tr, style: Theme.of(context).textTheme.bodyMedium),
          SizedBox(height: Dimensions.height(16)),
          CommonTextField(
            labelText: 'email'.tr,
            keyboardType: TextInputType.emailAddress,
            onChanged: controller.setEmail,
          ),
          SizedBox(height: Dimensions.height(12)),
          CommonTextField(
            labelText: 'password'.tr,
            obscureText: true,
            onChanged: controller.setPassword,
          ),
          SizedBox(height: Dimensions.height(20)),
          CommonButton(
            label: 'login'.tr,
            isLoading: controller.status.value == AuthStatus.loading,
            onPressed: () => controller.login(
              controller.email.value,
              controller.password.value,
              onSuccess: () =>
                  AppNavigator.replace<void>(AppRoutes.users, context: context),
              onFailure: AppDialogs.showError,
            ),
          ),
        ],
      ),
    );
  }
}
