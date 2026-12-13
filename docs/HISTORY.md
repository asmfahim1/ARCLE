# Project History

## 2026-12-13 17:31 +06:00 — [Release] Version 3.1.1 Production Reliability, Riverpod 3, Security & CLI Quality Fixes
- Agent: gemini
- Start: 2026-12-13T16:32:21+06:00
- End: 2026-12-13T17:31:26+06:00
- Elapsed: 59 minutes (wall-clock)
- Result: Completed ARCLE CLI v3.1.1 remediation release (`pubspec.yaml`, `lib/src/utils/version.dart`, `test/utils/version_test.dart`, `README.md`, `CHANGELOG.md`, `PLATFORM_CONFIGURATION_GUIDE.md`). Hardened generated security and networking (`SessionManager` backed by `flutter_secure_storage`, single-flight token refresh via `QueuedInterceptorsWrapper` in `DioClient` and synchronized refresh future in `ApiHttpClient`, strict `kDebugMode`-only `AppLogger` with sensitive-key/Bearer redaction, removal of token query-string leakage in `FeatureTemplates`). Fixed Riverpod 3 migration (`Notifier`/`NotifierProvider`), `providers.dart` `// arcle:feature_exports` directive placement, `copyWith` nullable clear flags, BLoC/GetX/Riverpod UI callbacks, and post-generation `dart format` + `curly_braces_in_flow_control_structures` lints across generated code. Fixed CLI reliability and security bugs across `VerifyCommand`, `OrganizeCommand`, `BuildCommand` (`appbundle` + non-mutating `--build-name`/`--build-number`/`--dart-define=FLAVOR` + `--persist-version`), `DocsGenerator`/`DocxBuilder` (real OOXML `.docx` ZIP), `PubspecEditor` (compound constraint quoting), `IdentifierValidator`, `DartImportNormalizer`, `tests_templates.dart` (`test/flutter_test_config.dart`), CI/AI templates, and expanded unit tests.
- Reusable finding: Compound Dart SDK/package constraints such as `>=0.19.0 <0.21.0` must be quoted in YAML (`PubspecEditor`), `// arcle:feature_exports` must precede provider declarations in `providers.dart`, `build_runner` requires `--force-jit`, `DartImportNormalizer.formatProjectDir` keeps freshly scaffolded and featured projects passing `dart format --output=none --set-exit-if-changed .`, and braced `if` bodies prevent `curly_braces_in_flow_control_structures` after automatic line wrapping (`lib/src/templates/core/theme_templates.dart`, `lib/src/templates/core/utils_templates.dart`, `lib/src/generators/project_generator.dart`, `lib/src/generators/feature_generator.dart`, `lib/src/utils/dart_import_normalizer.dart`, `lib/src/utils/pubspec_editor.dart`, `lib/src/templates/core/di_templates.dart`).
- Verification: PASS `dart format --output=none --set-exit-if-changed .` (114 files, 0 changed); PASS `dart analyze` (0 issues); PASS `dart test` (209/209 passed); PASS 6-matrix live Flutter E2E (`app_bloc_dio`, `app_bloc_http`, `app_getx_dio`, `app_getx_http`, `app_riverpod_dio`, `app_riverpod_http`: all `create=0`, `fmt1=0`, `flutter analyze=0` (No issues found!), `flutter test=0`, `feature orders=0`, `fmt2=0`, post-feature `flutter analyze=0` & `flutter test=0`, `organize imports --check=0`, `verify --check-features --check-assets --check-l10n=0`, `review --skip-ai --skip-test --skip-analyze=0`, `doctor=0`, `gen-doc --format word=0` valid OOXML ZIP); WARN `dart pub publish --dry-run` (exits 1 only on 69 modified git files; 0 structural warnings, 467 KB archive).
- Token usage: Not available

## 2026-11-20 23:38 +06:00 — [Release] 3.1.0 Pub.dev Publication & Documentation Audit Gate
- Agent: gemini
- Start: 2026-11-20T22:59:11+06:00
- End: 2026-11-20T23:38:30+06:00
- Elapsed: 39 minutes (wall-clock)
- Result: Conducted comprehensive dry test and documentation audit for ARCLE 3.1.0 release, followed by successful publication to pub.dev (https://pub.dev/packages/arcle/versions/3.1.0). Added `docs/` to `.pubignore`, resolving pub package validation warning regarding singular directory layout (`doc` vs `docs`) and optimizing published archive size from 6 MB down to 182 KB. Updated `PLATFORM_CONFIGURATION_GUIDE.md` to reflect Android core library desugaring dependency `2.1.4` (upgraded from `2.0.4`) and documented Android ProGuard / R8 rules (`android/app/proguard-rules.pro`). Updated `README.md` "What's New In v3.1.0" to include compile-time `.env` architecture, automated release security (`--obfuscate`, `--split-debug-info`), and HTTP method logging. Modernized CLI usage comments in `example/example.dart`.
- Reusable finding: Pub packager considers top-level `docs/` non-standard (convention is singular `doc/`). Adding `docs/` to `.pubignore` removes the warning cleanly, prevents packaging of internal developer plans and untracked artifacts, and keeps the published tarball lean (182 KB) while preserving raw GitHub URLs for assets in `README.md`.
- Verification: PASS `dart format` (104 files); PASS `dart analyze lib test` (0 errors, 0 warnings); PASS `dart test` (182/182 tests passed); PASS `dart pub publish --dry-run` (0 warnings); PASS `dart pub publish --force` (Successfully uploaded https://pub.dev/packages/arcle version 3.1.0).
- Token usage: Not available

## 2026-11-19 15:57 +06:00 — [Major Update] Version 3.1.0: Flutter 3.38.10 Migration, CommonRetryWidget, Secure Compile-Time Environment (.env), Release Obfuscation & Route Observer Decoupling
- Agent: gemini
- Start: 2026-11-19T15:47:21+06:00
- End: 2026-11-19T15:57:00+06:00
- Elapsed: 10 minutes (wall-clock)
- Result: Delivered ARCLE major release 3.1.0 targeting Flutter 3.38.10 / Dart 3.10.9 (sdk: '>=3.10.0 <4.0.0'). Added `CommonRetryWidget` in `lib/core/common_widgets/common_retry_widget.dart` using theme-adaptive brand color, semantic `AppColors.error`, and responsive dimensions. Implemented pure compile-time `.env` and `.env.example` architecture via `--dart-define-from-file=.env` (zero asset bundling). Updated `BuildCommand` to pre-check `.env`, inject compile-time defines, enable native Dart obfuscation (`--obfuscate`), strip debug symbols (`--split-debug-info`), and link Android ProGuard rules (`android/app/proguard-rules.pro`). Decoupled `AppRouteStorage.restoreInitialRoute()` and `navigatorObservers` by default to ensure clean cold launches for new projects. Updated all documentation (`README.md`, `CHANGELOG.md`, `TOOLCHAIN.md`, `docs/HISTORY.md`, `lib/docs/env_setup_plan.md`, `lib/docs/update_plan.md`).
- Reusable finding: Native Flutter `--dart-define-from-file=.env` injects environment constants into compiled AOT binary (`libapp.so`) without bundling `.env` into plaintext APK assets (`flutter_assets/.env`), defeating trivial `unzip app.apk` extraction attacks without adding third-party runtime package overhead. Dart code in `libapp.so` requires Flutter's native `--obfuscate --split-debug-info` flags, while ProGuard protects the Android Java/Kotlin host layer. Commenting out both route restoration in `bootstrap.dart` and `navigatorObservers` in `app.dart` simultaneously prevents `unused_import` lint warnings while keeping the opt-in path fully documented.
- Verification: PASS `dart format`; PASS `dart analyze lib test` (0 errors, 0 warnings); PASS `dart test` (182/182 tests passed); PASS `dart pub publish --dry-run` (package archive validated).
- Token usage: Not available

## 2026-11-18 15:02 +06:00 — [Feature] Add HTTP method logging to AppLogger.apiCall
- Agent: gemini
- Start: 2026-11-18T14:52:08+06:00
- End: 2026-11-18T15:02:00+06:00
- Elapsed: 10 minutes (wall-clock)
- Result: Added `String? method` parameter to `AppLogger.apiCall` in `lib/src/templates/core/utils_templates.dart` and printed `${color}** Method **${reset} ${method.toUpperCase()}`. Updated Dio interceptors and ApiHttpClient call sites in `lib/src/templates/core/api_templates.dart` to pass the HTTP request method. Added unit test coverage in `test/templates/network_templates_test.dart`.
- Reusable finding: `AppLogger.apiCall` is invoked in Dio interceptors (`onResponse`, `onError`) and `ApiHttpClient` (`send`, `upload`). Adding an optional `method` parameter allows backward compatibility while enabling structured HTTP method inspection across all network clients.
- Verification: PASS `dart format`; PASS `dart analyze lib test`; PASS `dart test` (172/172 tests passed).
- Token usage: Not available
