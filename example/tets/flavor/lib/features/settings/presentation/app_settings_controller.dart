import 'dart:async';

import 'package:flavor/core/localization/app_strings.dart';
import 'package:flavor/core/services/secure_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class AppSettingsController extends GetxController {
  final SecureStorageService _storage = Get.find<SecureStorageService>();
  final themeMode = ThemeMode.light.obs;
  final locale = const Locale('en', 'US').obs;

  @override
  void onInit() {
    super.onInit();
    unawaited(loadFromStorage());
  }

  Future<void> loadFromStorage() async {
    try {
      final savedTheme =
          _storage.getString(StorageKeys.themeMode) ??
          await _storage.readAsync(StorageKeys.themeMode);
      final savedLang =
          _storage.getString(StorageKeys.languageCode) ??
          await _storage.readAsync(StorageKeys.languageCode);

      if (savedTheme != null) {
        themeMode.value = savedTheme == 'dark'
            ? ThemeMode.dark
            : ThemeMode.light;
        Get.changeThemeMode(themeMode.value);
      }

      if (savedLang != null &&
          AppStrings.supportedLocales.any(
            (loc) => loc.languageCode == savedLang,
          )) {
        final newLocale = Locale(savedLang);
        locale.value = newLocale;
        await Get.updateLocale(newLocale);
      }
    } catch (_) {
      // Use defaults if secure storage is unavailable.
    }
  }

  void toggleTheme(bool dark) {
    themeMode.value = dark ? ThemeMode.dark : ThemeMode.light;
    Get.changeThemeMode(themeMode.value);
    unawaited(
      _storage.saveString(StorageKeys.themeMode, dark ? 'dark' : 'light'),
    );
  }

  void changeLocale(Locale value) {
    locale.value = value;
    unawaited(Get.updateLocale(value));
    unawaited(
      _storage.saveString(StorageKeys.languageCode, value.languageCode),
    );
  }
}
