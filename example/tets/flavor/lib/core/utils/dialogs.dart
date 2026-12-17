import 'package:flutter/material.dart';
import 'package:get/get.dart';

class AppDialogs {
  static void showLoader() {
    Get.dialog<void>(
      const Center(child: CircularProgressIndicator()),
      barrierDismissible: false,
    );
  }

  static void hideLoader() {
    if (Get.isDialogOpen == true) {
      Get.back<void>();
    }
  }

  /// Show error alert dialog
  static Future<void> showError(
    String message, {
    String title = 'Error',
    VoidCallback? onDismiss,
  }) async {
    await Get.dialog<void>(
      AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Get.back<void>();
              onDismiss?.call();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// Show error dialog with retry action
  static Future<void> showRetry({
    required String title,
    required String message,
    required VoidCallback onRetry,
    String retryText = 'Retry',
    String cancelText = 'Cancel',
  }) async {
    await Get.dialog<void>(
      AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Get.back<void>(),
            child: Text(cancelText),
          ),
          FilledButton(
            onPressed: () {
              Get.back<void>();
              onRetry();
            },
            child: Text(retryText),
          ),
        ],
      ),
    );
  }

  /// Show success snackbar for 2 seconds
  static void showSuccess(String message) {
    Get.snackbar(
      'Success',
      message,
      backgroundColor: Colors.green,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }

  static Future<bool> showConfirm({
    required String title,
    required String message,
    String confirmText = 'OK',
    String cancelText = 'Cancel',
  }) async {
    final result = await Get.dialog<bool>(
      AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text(cancelText),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text(confirmText),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}
