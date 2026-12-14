# ARCLE CLI Toolchain

Versions enforced or required by this release. Update the values here **and** in the linked source file whenever you bump a version.

---

## Flutter & Dart

| Component | Version | Constraint |
|-----------|---------|-----------|
| Flutter   | 3.38.10+ (stable) | `>=3.38.10` |
| Dart SDK  | 3.10.9+ | `>=3.10.0 <4.0.0` |

Source of truth: `pubspec.yaml` → `environment.sdk`

---

## Android SDK

| Setting | Value | Source |
|---------|-------|--------|
| `compileSdk` | 35 | `lib/src/generators/platform_config_patcher.dart` → `_ensureAndroidSdkVersions*` |
| `targetSdk`  | 35 | same file |
| `minSdk`     | 21 | same file |
| Core desugaring library | `com.android.tools:desugar_jdk_libs:2.1.4` | same file → `_ensureCoreLibraryDesugaring*` |
| `coreLibraryDesugaringEnabled` | `true` | same file |
| Android ProGuard Rules | `android/app/proguard-rules.pro` | same file → `_ensureProguardRules` |

**How to bump Android SDK values:**
1. Update the `replacement:` strings in `_ensureAndroidSdkVersionsGroovy` and `_ensureAndroidSdkVersionsKotlin` in `platform_config_patcher.dart`.
2. Update the desugaring library version in `_ensureCoreLibraryDesugaringDependency` and `_ensureCoreLibraryDesugaringDependencyKotlin`.
3. Update the table above.

---

## iOS

| Setting | Value | Source |
|---------|-------|--------|
| Deployment target | 13.0 | `lib/src/generators/platform_config_patcher.dart` → `updateIOSPodfile` |

---

## Kotlin / AGP / Gradle

ARCLE does not pin these — it reads them from the Flutter-created project and patches them in place. Detected at runtime from:
- `android/settings.gradle` / `android/settings.gradle.kts` → AGP version (`com.android.application`)
- `android/settings.gradle` / `android/settings.gradle.kts` → Kotlin version (`org.jetbrains.kotlin.android`)
- `android/gradle/wrapper/gradle-wrapper.properties` → Gradle wrapper version

Source: `platform_config_patcher.dart` → `_AndroidBuildVersions`, `_resolveAndroidBuildVersions`, `_updateAppBuildGradle*`.

---

## Update checklist (per release)

- [ ] Bump `pubspec.yaml` version
- [ ] Update `CHANGELOG.md` with what changed
- [ ] If Flutter/Dart minimum raised: update `pubspec.yaml` `environment.sdk` **and** the table above
- [ ] If Android `compileSdk`/`targetSdk`/`minSdk` changed: update `platform_config_patcher.dart` constants **and** the Android table above
- [ ] If desugaring library version bumped: update both Groovy and Kotlin branches in `platform_config_patcher.dart` **and** the table above
- [ ] Run `dart analyze` — must be clean
- [ ] Run `dart pub publish --dry-run` — must pass
