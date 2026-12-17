## 3.2.1

### Fixed
- **BLoC `AppSettingsCubit` Injectable Registration & Shared Singleton Provider**:
  - Annotated `AppSettingsCubit` (`lib/features/settings/presentation/app_settings_cubit.dart` via `SettingsTemplates.blocCubit`) with `@lazySingleton` and `package:injectable/injectable.dart` so `dart run build_runner build` retains its `GetIt` registration in `lib/core/di/injection.config.dart` instead of dropping it after `arcle create` / `arcle auto-gen-di` (preventing `Bad state: GetIt: Object/factory with type AppSettingsCubit is not registered inside GetIt` in `App`).
  - Updated `AppBlocProviders.providers` (`lib/core/di/bloc_providers.dart` via `BlocProvidersTemplates.appBlocProviders`) to expose `BlocProvider<AppSettingsCubit>.value(value: getIt<AppSettingsCubit>())` instead of instantiating a second `AppSettingsCubit`, ensuring `App`, `MultiBlocProvider`, and `SettingsScreen` share the same singleton instance (and removed the unused `secure_storage_service.dart` import).
  - *Existing `3.2.0` BLoC projects:* add `@lazySingleton` + `import 'package:injectable/injectable.dart';` to `AppSettingsCubit`, switch `AppBlocProviders` to `BlocProvider<AppSettingsCubit>.value(value: getIt<AppSettingsCubit>())`, and re-run `dart run build_runner build --delete-conflicting-outputs` (or `arcle auto-gen-di`).

## 3.2.0

### Added
- **Unified Encrypted Storage & Offline Feature Caching**: Replaced `shared_preferences` and `PrefManager` completely with `flutter_secure_storage` via `SecureStorageService` (in-memory cache hydration via `init()`, `StorageKeys`, and encrypted cache-aside `*_local_source.dart` + tests in generated features).
- **Native Dart 3 `Result<T>` & `AppNavigator`**: Replaced `dartz` with a zero-dependency Dart 3 `sealed class Result<T>` (`Success<T>` / `Failure<T>`) supporting exhaustive `switch` + `.fold(...)`; added native-SDK `AppNavigator` (`push`, `replace`, `replaceAll`, `pop`, `RouteData` query/arg parsing, `AppRoutes.isProtected` route guard hooks, `NotFoundScreen`, and automatic `onSessionExpired` login redirection).
- **Runtime Diagnostics & Offline Font Toggle**: Added `ErrorReporter` (`DebugErrorReporter`) wired into `FlutterError.onError` / `PlatformDispatcher.instance.onError` in `bootstrap.dart`, plus `--dart-define=ALLOW_RUNTIME_FONTS=false` toggle for `GoogleFonts`.
- **Opt-In Native Android Flavors & Manifest Core Upgrades**: Added `arcle create --native-flavors` (Android `productFlavors` `stag` with `.stag` suffix & `prod`), auto `--flavor` detection across `arcle build` and `arcle verify --check-16kb`, plus `.arcle/manifest.json` checksum tracking for safe `arcle upgrade --upgrade-core` updates.
- **Full Feature & Core Test Pyramid**: `arcle feature` now generates `mocktail` unit and widget tests under `test/features/<snake>/` (`model`, `remote_source`, `local_source`, `repository_impl`, `usecase`, `card`, BLoC/Controller/Notifier, and `screen`). `arcle create` now adds `mocktail: ^1.0.4`, `test/flutter_test_config.dart`, `test/core/network/api_client_test.dart`, and `test/core/services/session_manager_test.dart`.
- **Reversible Feature Scaffolding (`arcle delete feature <name>`)**: Removes generated feature source/test trees and cleanly prunes routes, BLoC/Riverpod DI providers, endpoints, and localization keys (with `--dry-run`, `--force`, and `--json`).
- **CLI Automation Flags**: Added uniform `--json`, `--quiet`, optional `--dry-run`, and global `--no-interactive` across all CLI commands (`create`, `feature`, `delete`, `add`, `localization`, `agent`, `ai`, `configure-ai`, `ci`, `history`, `doctor`, `verify`, `review`, `organize`, `build`, `upgrade`), `arcle --version --json`, `arcle --help --json`, structured JSON errors for unknown commands/failures, and flag-order-independent alias normalization.
- **iOS IPA Builds & AAB/ZIP64 16 KB Inspection**: Added `arcle build ipa` (macOS + `--export-options-plist`) and upgraded `arcle verify --check-16kb` to inspect `.aab` bundles via `--artifact`, parse ZIP64 central directories, and stream entries via `RandomAccessFile`.

### Architecture, Security & Networking
- **Pure Clean Architecture Presentation**: Split built-in `auth` (`SplashScreen`, `LoginScreen`, `AuthRepository`, `LoginUseCase`, `LogoutUseCase`, `CheckAuthUseCase`) and standalone `users` (`UsersListScreen`, `UsersRepository`, `GetUsersUseCase`, removable via `arcle delete feature users`) feature modules with `AppRoutes.authenticatedRoute` fallback; routed BLoC, GetX, and Riverpod `SplashScreen` auth bootstrap strictly through `CheckAuthUseCase` + `AuthBloc` (`CheckAuthStatus`), `AuthController`, and `AuthNotifier` after a 2-second display delay (`displayDuration`, no animation controller) without leaking `SessionManager` or `get_it` into UI widgets; pre-registered auth and users bindings in BLoC `injection.config.dart` fallback.
- **Fail-Fast Production Env**: `ProdEnv` now throws `StateError` if `PROD_API_BASE_URL` is omitted instead of falling back to `jsonplaceholder.typicode.com`; `.env` and `.env.example` omit legacy `*_API_KEY` placeholders.
- **Encrypted Tokens, Expiry Stream & Resilience**: Backed `SessionManager` tokens and session metadata with `SecureStorageService` (`flutter_secure_storage`) and added `onSessionExpired` broadcast notifications; wired `DioClient` (`QueuedInterceptorsWrapper`) and `ApiHttpClient` with single-flight 401 refresh callbacks, idempotent backoff/jitter retry (`429`/`502`/`503`/`504`/timeouts), and optional leaf TLS certificate pinning; enforced `AppLogger` strict `kDebugMode` + sensitive-key redaction and safe remote paths.
- **Android Release Hardening**: Enabled `isMinifyEnabled = true` / `minifyEnabled true`, `isShrinkResources = true` / `shrinkResources true` in release Gradle configs, and set `android:allowBackup="false"` in `AndroidManifest.xml` when unset.

### Fixed & Refactored
- **Riverpod 3, BLoC & GetX Compatibility**: Migrated Riverpod feature scaffolding from legacy `StateNotifier` to Riverpod 3 `Notifier` / `NotifierProvider`, moved `// arcle:feature_exports` above provider declarations in `providers.dart`, fixed nullable `copyWith` clearing, GetX `CommonButton` callbacks, BLoC `SettingsBody` ancestor provider lookup, `CommonDropdown` `initialValue`, automatic post-generation `dart format`, `curly_braces_in_flow_control_structures` lints, and achieved 0 analyzer issues across all `{bloc, getx, riverpod}` × `{dio, http}` combinations.
- **CLI Commands, DI Lifecycle & Quality Gates**: Extracted `PlatformConfigPatcher` from `ProjectGenerator`, `Apk16KbAnalyzer` from `VerifyCommand`, and modular `auth/` + `users/` feature templates; hardened `PubspecEditor` for CRLF and nested inline dependency maps; synchronized BLoC `injection.config.dart` automatically across `arcle feature` (opt-out `--skip-codegen`) and `arcle delete feature`; updated `EndpointInjector.remove` for typed constant cleanup (`usersList`/`usersDetail`); added formatting parity and missing `flutter_secure_storage` reconciliation to `arcle upgrade --upgrade-core`; fixed `arcle delete locale` `--dry-run`/`--json` guards, `arcle agent remove custom` validation, non-git missing-test fallback in `arcle review`, `*_local_source.dart` / flavor `.aab` / split APK / 32-bit ELF note handling in `arcle verify`, GetX `AppRouter.authGuard` parity, `AppNavigator.popUntil` query-param matching, `SecureStorageService.init()` keystore recovery, deduplicated `onSessionExpired` events, safe repository cache preservation, URL query secret redaction, and `+` email / symbol validation.

## 3.1.0

### Core Utilities & Networking
- **AppLogger.apiCall HTTP Method Logging**:
  - Added optional `method` parameter (`String?`) to `AppLogger.apiCall` in `lib/core/utils/logger.dart`.
  - Automatically prints HTTP method (e.g. `GET`, `POST`, `PUT`, `DELETE`, `PATCH`) in debug console logs before the URL and endpoint.
  - Updated `DioClient` interceptors (`onResponse`, `onError`) and `ApiHttpClient` (`send`, `upload`) templates to pass the request method.

### SDK Migration & Toolchain
- **Flutter 3.38.10 & Dart 3.10.9 Baseline**:
  - Raised minimum Dart SDK constraint in `pubspec.yaml` from `>=3.7.0 <4.0.0` to `>=3.10.0 <4.0.0`.
  - Updated `ProjectGenerator` to automatically scaffold new Flutter projects with `sdk: ">=3.10.0 <4.0.0"`.
  - Updated `UpgradeCommand` (`arcle upgrade`) to bump legacy project SDK constraints to `>=3.10.0 <4.0.0` and refreshed console banners to `v3.1.0`.
  - Upgraded Android core library desugaring dependency from `com.android.tools:desugar_jdk_libs:2.0.4` to `2.1.4` across both Groovy and Kotlin DSL build configurations.
  - Aligned `TOOLCHAIN.md` and `README.md` to reflect Flutter `3.38.10+ (stable)` and Dart SDK `3.10.9+`.
  - Updated ARCLE direct dependencies (`io: ^1.1.0`).

### Common Widgets & Design System
- **CommonRetryWidget**:
  - Added new standard common retry widget template (`lib/core/common_widgets/common_retry_widget.dart`) across all scaffolded architectures.
  - Takes `message` (`String`), `buttonName` (`String`), and `onRetry` (`VoidCallback`).
  - Implements responsive UI layout with `Dimensions.allPadding(24)`, `Dimensions.icon(48)`, and `Dimensions.font(14)`.
  - Integrated with `AppColors.error` for semantic failure indication.
  - Dynamically adapts button styling to current theme brightness using `AppColors.primary(context)` (`brandPrimaryLight` / `brandPrimaryDark`).
  - Uses standard responsive vertical spacing via `SizedBox(height: Dimensions.height(12))` and `SizedBox(height: Dimensions.height(16))`.
  - Registered in `buildCommonProjectFiles` for automatic project scaffolding.

### Security & Environment Configuration
- **Compile-Time `.env` Architecture**:
  - Implemented single `.env` (local secrets, gitignored) and `.env.example` (committed template) architecture at the project root.
  - Zero third-party dependencies: uses native compile-time `--dart-define-from-file=.env` injection so `.env` is never bundled into plaintext APK assets.
  - Updated `ProdEnv`, `StagEnv`, and `LocalEnv` classes to read `PROD_API_BASE_URL`, `STAG_API_BASE_URL`, and `LOCAL_API_BASE_URL` with resilient fallbacks.
  - Updated `EnvFactory.current()` to resolve active flavor via `const String.fromEnvironment('FLAVOR', defaultValue: 'stag')`.
  - Added automatic `.gitignore` updating during scaffolding to safeguard `.env` while preserving `!.env.example`.
- **Release Obfuscation & ProGuard Build Automation**:
  - `arcle build apk --release` automatically passes `--dart-define-from-file=.env` if `.env` exists.
  - Pre-build check: detects missing `.env` files and prompts interactive users to initialize one from `.env.example`.
  - Automatically injects `--obfuscate` and `--split-debug-info=build/app/outputs/symbols` on release builds, obfuscating native Dart machine code (`libapp.so`) and stripping debug symbols.
  - Scaffolds Android `android/app/proguard-rules.pro` with standard Flutter wrapper keep rules and configures `proguardFiles` in `build.gradle` / `build.gradle.kts`.

### Navigation & Bootstrap Decoupling
- **Opt-in Route Observation**:
  - Decoupled `AppRouteStorage.restoreInitialRoute()` and `navigatorObservers: [appRouteObserver]` by commenting them out by default in scaffolded projects.
  - Prevents unintended screen restoration on cold start for fresh projects, allowing clean, predictable splash/auth flows.
  - Added clear developer guidelines and inline comments in `lib/bootstrap.dart`, `lib/app/app.dart`, and `lib/core/route_handler/app_route_observer.dart`.

## 3.0.4

### AI Agent Workflow & Screen Architecture

- **Mandatory Screen Componentization Rule (`.ai/coding-rules.md`)**:
  - Enforced thin, declarative `_screen.dart` files across all state management architectures.
  - **Single Responsibility in `build()`**: Screens must only compose named sub-widgets (`SomeSection(...)`, `SomeCard(...)`); private `_buildX()` helpers and heavy nested widget trees are prohibited.
  - **Sub-Widget Extraction**: Screen-specific sub-widgets must be extracted to `presentation/widgets/<name>_widget.dart` (or `_card.dart`).
  - **Resource Extraction**: Screen-specific enums, constants, and static lookup tables must reside under `presentation/resources/`.
  - **UI Logic Separation**: Formatting, mapping, filtering, and non-trivial calculations must be placed in feature controllers or `presentation/utils/`.
  - **Reuse-First for Screens**: Agents must inspect `presentation/widgets/`, `presentation/resources/`, and existing controllers before generating new UI components.
- **Agent Workflow Template Alignment**:
  - Aligned `.claude/CLAUDE.md`, `.codex/CODEX.md`, and `.gemini/GEMINI.md` to highlight the screen componentization requirement under Presentation Layer Clean Architecture standards.

## 3.0.3

### Common Widgets

- **CommonImageContainer Upgrades**:
  - Made `height` and `width` parameters optional nullable (`double?`) across `.network`, `.offline`, and private constructors, allowing natural image aspect sizing.
  - Added text fallback rendering via `fallbackText` (`String?`) and `fallbackTextColor` (`Color?`) with responsive font scaling (`Dimensions.font(boxSize * 0.38)`).
  - Added SVG color tinting via `svgColor` parameter using `ColorFilter.mode(svgColor, BlendMode.srcIn)`.
  - Added optional `border` in `.network` (applied when image URL is empty) and `padding` in `.offline`.
  - Default fit changed to `BoxFit.cover` (or `BoxFit.contain` for SVG) with full container expansion (`width: double.infinity, height: double.infinity`).
- **PaginatedListView Upgrades**:
  - Built-in default empty state with icon (`Icons.inbox_outlined`), responsive spacing, and localized text (`'common_no_data_found'.tr`) when `emptyWidget` is not provided.
  - Added `asSlivers` mode (`bool`, default: `false`) and `_slivers` method using `SliverMainAxisGroup` to embed paginated lists and empty states (`SliverFillRemaining`) directly into parent `CustomScrollView`s.
  - Fixed `SliverPadding` wrapping so list slivers are properly nested inside `SliverPadding`.

### AI Agent Workflow & Instructions

- **Codex Migration to `.codex/CODEX.md`**:
  - Updated OpenAI Codex instruction file path from `.codex/instructions.md` to `.codex/CODEX.md`.
  - Added `.codex/CODEX.md` to `context_files` in `.codex/settings.json`.
  - Retained `CodexTemplates.instructionsMd` as a legacy forwarding alias for backward compatibility.
- **Unified 10-Step Mandatory Workflow Contract**:
  - Aligned `.claude/CLAUDE.md`, `.codex/CODEX.md`, and `.gemini/GEMINI.md` to enforce the identical 10-step engineering lifecycle: mandatory shared rule loading, context discovery, task planning, UI & design system (`Dimensions`, `AppColors`), Clean Architecture standards, coding & security standards, verification (`PASS`/`FAIL`/`SKIPPED`/`NOT RUN`), work tracking (`arcle history add`), agent switching, and completion reporting.
- **Core Element Investigation & Reuse-First Mandate**:
  - Before designing any UI (screens, forms, cards), all configured AI agents must inspect ARCLE's existing design elements in `lib/core/` (`common_widgets/`, `theme_manager/`, `utils/`, `localization/`, `services/`). If existing core components can fulfill the design (e.g. login form with `CommonDropdown`, `CommonTextField`, `CommonCheckbox`, `CommonButton`, `CommonLoader`), agents must use them first rather than creating custom one-offs from scratch. Agents are strictly prohibited from adding new third-party packages to `pubspec.yaml` without explicit developer permission.
- **Enriched Shared `.ai/` Rules**:
  - `.ai/project-context.md`: Added mandatory workflow lifecycle and multi-agent switching guidance.
  - `.ai/architecture-rules.md`: Added core architectural contracts including focused use cases, model vs. entity separation, independent controller lifecycles, and pure Dart domain.
  - `.ai/coding-rules.md`: Detailed UI design system standards (`Dimensions`, `AppColors`, common widgets, Figma/visual comparison) and verification discipline.
- **Enhanced Configuration Validation & Diagnostics**:
  - `arcle ai validate` and `arcle agent validate` now verify that configured agents possess their primary instruction files, verify that instruction files reference mandatory `.ai/` shared rules, and detect stale legacy `.codex/instructions.md` files.
  - `arcle ai doctor` checks agent instruction files and documentation health.

## 3.0.2

### Documentation & Assets

- **Pub.dev Image Loading Fix**: Replaced local relative image paths in `README.md` (`lib/docs/arcle_banner.svg` and `lib/docs/arcle_animation.gif`) with absolute raw GitHub repository URLs (`https://raw.githubusercontent.com/asmfahim1/ARCLE/master/lib/docs/...`) so that the banner and animated logo render properly on pub.dev.

## 3.0.1

### Core & Common Widgets — Centralized `AppColors` Integration

- **Dynamic Theming for Common Widgets**: Connected all core common widgets in `lib/core/common_widgets/` directly to `AppColors` (`lib/core/theme_manager/app_colors.dart`), eliminating hardcoded static colors and ensuring seamless dynamic adaptation for both Light and Dark modes:
  - `CommonLoader`: Defaults indicator color dynamically to `AppColors.primary(context)` across both light and dark themes. Added pure Flutter shimmer loader (`CommonLoader.shimmer`, `CommonLoader.circularShimmer`, and `CommonShimmer`) with zero external package dependencies, supporting customizable dimensions, shapes (rectangle, rounded, circle), duration, border, margin, padding, and dynamic light/dark mode base and highlight palettes.
  - `CommonButton`: Resolves background, text, loader, and disabled states (`disabledBackgroundColor`, `disabledForegroundColor`) using `AppColors.primary(context)` and `AppColors.disabled`.
  - `CommonTextField`: Fully styles input decoration (fill, borders, focused border, cursor, hint, label, text) using `AppColors.surface(context)`, `AppColors.border(context)`, `AppColors.primary(context)`, and `AppColors.textPrimary(context)`. Added optional custom color parameters.
  - `CommonDropdown`: Connected dropdown menu background (`dropdownColor`), item text, hint text, borders, and prefix/suffix icons to `AppColors`.
  - `CommonCheckbox`: Connected active fill, check mark (`checkColor`), outline border, and label text to `AppColors` with dark/light mode awareness.
  - `CommonSnackbar`: Added semantic helpers `CommonSnackbar.warning()` and `CommonSnackbar.info()` alongside `CommonSnackbar.error()` and `CommonSnackbar.success()`, routing directly through `AppColors` semantic tokens (`error`, `success`, `warning`, `info`). Default snackbar background now resolves to `AppColors.primary(context)`.
  - `CommonAppBar`: Automatically adapts app bar background, title text, and back-button icon color via `AppColors.surface(context)` and `AppColors.textPrimary(context)`.
  - `CommonBottomSheet`: Connected container background and title styling to `AppColors.surface(context)` and `AppColors.textPrimary(context)`.
  - `CommonDialog`: Connected dialog background, title, message text, icon, and default action button to `AppColors.surface(context)`, `AppColors.textPrimary(context)`, and `AppColors.primary(context)`.
  - `CommonImageContainer`: Connected background container color, network progress indicator, and fallback borders to `AppColors`.
  - `PaginatedListView`: Connected pagination loading indicator to `AppColors.primary(context)`.
  - `SvgIcon`: Added optional `color` parameter with `ColorFilter.mode` tinting support.
- **Adaptive Helpers in `AppColors`**: Added context-aware theme helper methods to `AppColors`:
  - `AppColors.isDark(context)`
  - `AppColors.primary(context)`
  - `AppColors.accent(context)`
  - `AppColors.background(context)`
  - `AppColors.surface(context)`
  - `AppColors.border(context)`
  - `AppColors.textPrimary(context)`
  - `AppColors.textSecondary(context)`
  Developers can now change brand or theme palette colors in a single file (`app_colors.dart`) and have all common widgets and app screens automatically adjust.

## 3.0.0

### Network Ecosystem (Dio & Http)

- **Interactive Network Selection**: During project creation (`arcle create` / `arcle init`), developers are prompted to select their preferred network ecosystem across all state management choices (BLoC, GetX, Riverpod):
  - `1. Dio (recommended)`
  - `2. Http` (powered by `http: ^1.6.0`)
- Added `--network` / `-n` flag (`dio` or `http`) to `arcle create` and `arcle init` for non-interactive / CI automation.
- Full `package:http` 1.6.0 client integration (`ApiHttpClient`):
  - GET, POST, PUT, PATCH, DELETE operations.
  - Native request cancellation via `AbortableRequest` and `AbortableMultipartRequest`.
  - Multipart file upload support.
  - File download with real-time download progress tracking.
  - Unified `ApiResponse` wrapper matching status code and response payloads.
- State-aware dependency injection configuration for both `DioClient` and `ApiHttpClient` (BLoC get_it, GetX bindings, Riverpod providers).

### Unified Error & Response Handling

- Actively wired `BaseResponse` and `ResponseHandler` into project generation for both Dio and Http networking pipelines.
- Error messages are surfaced through `AppDialogs` (`lib/core/utils/dialogs.dart`) directly from `AppFailure`:
  - Error messages and retry prompts display clean dialogs (`AppDialogs.showError` and `AppDialogs.showRetry`).
  - Success actions display a 2-second snackbar notification (`AppDialogs.showSuccess`).
  - Technical error messages and raw traces are intercepted and mapped into user-friendly messages via `AppFailure`.

### Application Branding & Versioning

- ARCLE version banner: The CLI intro banner now displays `ARCLE Version : 3.0.0` instead of `ARCLE-FLUTTER CLEAN ARCHITECTURE`.
- Project naming in constants: Generated `lib/core/utils/constants.dart` now includes `static const String appName = '<project_name>';` in `AppConstants`.
- `MaterialApp` widget now consumes `title: AppConstants.appName` with `import 'package:<project_name>/core/utils/constants.dart';` across BLoC, GetX, and Riverpod templates.

### Breaking Changes — Clean Architecture & Core Restructure

This release replaces the unpublished 2.4.0 line entirely because it changes generated project structure and import paths; anyone who already generated a project against the unpublished 2.4.0 templates needs to regenerate or manually migrate.

- **Data sources no longer parse response bodies.** Previously, `${Feature}RemoteSource`/`${Feature}RemoteDataSource` classes (in `arcle feature <name>` output) called `Model.fromJson(...)` directly on the raw API response, which put domain-shape knowledge in the transport layer and bypassed `BaseResponse` entirely. Data sources now only call the API and wrap the raw response in `BaseResponse` (`Future<BaseResponse<dynamic>> fetchData()`); the repository impl class is the only place that calls `Model.fromJson` on `BaseResponse.data` and maps to an entity. This matches the clean-architecture rule that transport and domain-model parsing are separate responsibilities.
- **`BaseResponse` and `ResponseHandler` merged into one file** (`lib/core/network/base_response.dart`). `ResponseHandler` previously reimplemented its own ad-hoc envelope detection (checking `data`/`result`/`payload` keys, manual `success` checks) instead of using `BaseResponse.fromJson`, so two independent, partially-overlapping response-shape parsers existed in the same project. `ResponseHandler` now builds a `BaseResponse` first and derives success/failure/data from it — response-shape normalization lives in exactly one place.
- **Removed the unused `ErrorHandler` class and `core/error_handler/` folder.** It was generated into every project but never referenced anywhere outside its own definition file; presentation code already calls `AppDialogs` directly off the `AppFailure` returned by `result.fold(...)`.
- **`core/` folder consolidation** — new projects now generate:
  - `core/network/` — `api_service.dart`, `http_client.dart`/`dio_client.dart`, `base_response.dart` (incl. merged `ResponseHandler`), `api_failure.dart`, `result.dart` (replaces `core/api_client/`, `core/response_handler/`, and `core/utils/result.dart`)
  - `core/services/` — `session_manager.dart`, `pref_manager.dart`, `notification_service.dart`, `permission_service.dart` (replaces `core/session_manager/`, `core/notifications/`, `core/permissions/`)
  - `core/theme_manager/` — `app_theme.dart`, `app_colors.dart`, `dimensions.dart` (renamed from `core/theme_handler/`, now also owns colors and spacing since they're one "how things look" concern)
  - `core/di/`, `core/env/`, `core/localization/`, `core/route_handler/`, `core/common_widgets/`, `core/utils/` are unchanged.

## 2.3.2

### Documentation & Work Tracking

- `arcle create`, `arcle init`, and `arcle configure-ai` now seed a root `docs/PLAN.md` and `docs/HISTORY.md` for whole-project planning and a chronological work log.
- `arcle feature <name>` now generates `lib/features/<name>/docs/<name>_plan.md` and `lib/features/<name>/docs/<name>_history.md` — keeping each feature's docs grouped in a `docs/` folder while still naming the files after the feature, so it stays obvious which feature a file belongs to.
- Added `arcle history add --summary "<text>" [--feature <name>] [--agent claude|codex|gemini|human]` to append work-tracking rows to root `docs/HISTORY.md` and, when `--feature` is given, to that feature's `docs/HISTORY.md` too.
- `arcle configure-ai` now writes the work-tracking rule into `CLAUDE.md`, `.codex/instructions.md`, and `GEMINI.md`, instructing agents to run `arcle history add` after finishing a unit of work, and allow-lists `arcle history add` in the generated Claude Code `settings.json`.
- Generating a feature now automatically logs a "Feature scaffolded" entry to root `docs/HISTORY.md` so project history stays accurate even without AI involvement.

## 2.3.1

### Theme System Improvements

- Generated `AppTheme` now covers `checkboxTheme`, `radioTheme`, `switchTheme`, `textButtonTheme`, `dialogTheme`, `bottomSheetTheme`, `floatingActionButtonTheme`, `progressIndicatorTheme`, `tabBarTheme`, `tooltipTheme`, and `textSelectionTheme` for both light and dark modes, all driven from `AppColors`.
- Button styles now define `disabledBackgroundColor`/`disabledForegroundColor` so disabled states are theme-driven instead of hardcoded per widget.
- `CommonButton`, `CommonTextField`, `CommonDropdown`, `CommonCheckbox`, `CommonSnackbar`, `CommonAppBar`, and `CommonBottomSheet` no longer hardcode fallback colors (`Colors.blue`/`grey`/`white`/`red`/`green`) — they now inherit from `AppTheme`/`AppColors` by default while still accepting optional per-call overrides.
- `CommonDropdown` is now built on `DropdownButtonFormField`, so it automatically shares the same `inputDecorationTheme` styling as `CommonTextField` instead of rendering unstyled.
- Result: editing `lib/core/utils/app_colors.dart` now cascades consistently through every common widget, in both light and dark mode, without further per-widget edits.

### CLI Cleanup

- Removed a large block of dead, unreferenced template code from `core_templates.dart`, including a duplicate/outdated `AppTheme` implementation that used deprecated `MaterialStatePropertyAll` APIs and was never wired into project generation.

## 2.3.0

### Improvements

- Feature generation now creates only `<feature>_plan.md` and `<feature>_history.md` inside each feature module.
- `arcle build apk` now supports debug/staging, release/production, or both builds with interactive version selection and environment-aware APK names.
- Added `arcle organize imports` to convert project-relative imports to full `package:` imports, remove duplicates, and sort imports. Use `--check` to preview changes.
- `arcle review` now runs the complete review workflow by default: analyze, format, missing-test scan, tests with coverage, and AI review when configured.
- `arcle verify` now runs all verification checks by default, including feature structure, assets, localization, code generation, and 16 KB APK validation.
- Added automatic command reports at `docs/report.md`; the `docs` directory is created when necessary, with separate review and verify report content.
- API logging now prints one focused request record containing only the full URL, endpoint, request body, and response body with highlighted labels.
- Updated generated Dio API signatures to use explicit generic types such as `Response<dynamic>`, preventing `strict-raw-types` warnings.

### CLI Cleanup

- Removed the `arcle br` and `arcle bd` APK shortcut commands in favor of the interactive `arcle build apk` workflow.
- Simplified README and CLI help examples so the main review and verification commands are easier to remember.

## 2.2.0

### New Features

- **New `arcle ci` command** — generate CI/CD pipelines for GitHub Actions (`arcle ci add github`) or GitLab CI (`arcle ci add gitlab`). Runs `dart analyze` + `dart format` on every push, with opt-in `flutter test` / `--coverage`, and optional `--build apk|appbundle` artifact upload. Also supports `arcle ci list` and `arcle ci remove <provider>`.

### Fixes

- **Wired up `arcle add locale` and `arcle delete locale`** — these commands existed in the codebase and were documented in the README but were never registered with the CLI's argument parser, so running them returned "Unknown command." They now work as documented, including the `arcle del locale` alias.

### Release

- Formal release consolidating the 2.1.5 changeset — `CardThemeData` theme fix and updated Codex/Gemini AI templates — with a full README and toolchain documentation pass.

## 2.1.5

### Fixes

- **Updated generated theme templates for current Flutter APIs** — replaced `CardTheme` with `CardThemeData` in the light and dark `AppTheme` templates so newly generated projects use the correct material theme type.
- **Refreshed AI agent config templates** — updated Codex and Gemini settings templates to use the newer model object shape; Codex now defaults to `gpt-5.6` and Gemini to `gemini-3.5-flash`.

## 2.1.4

### Improvements

- **Expanded `AppColors`** — replaced the minimal 5-constant class with a full design-system palette: brand (light + dark), accent (light + dark), backgrounds, surfaces, borders, text (primary/secondary for each mode), semantic (error, success, warning, info), and neutral utilities (divider, disabled, overlay). `AppColors._()` private constructor prevents instantiation.
- **Reworked `AppTheme`** — `AppTheme._()` private constructor; `light()` / `dark()` renamed to `lightTheme` / `darkTheme` getters; all hardcoded `Color(...)` values replaced with `AppColors.*` references; added full component theme coverage: `cardTheme`, `elevatedButtonTheme`, `outlinedButtonTheme`, `inputDecorationTheme`, `bottomNavigationBarTheme`, `navigationBarTheme`, `drawerTheme`, `dividerTheme`, `chipTheme`, `snackBarTheme`; imports `app_colors.dart`.
- **New `PaginatedListView<T>` widget** — generated to `lib/core/common_widgets/paginated_list_view.dart`; pure stateless widget that handles scroll-threshold triggering, separated/normal list modes, loading indicator, empty state, and end-of-list widget. All state (items, isLoading, hasReachedMax) is owned by the caller's state management layer.

## 2.1.3

### Changes

- **Removed arrow-key TUI menu** — state management selection reverts to the simple numbered prompt (`1. BLoC / 2. GetX / 3. Riverpod`). The ANSI raw-mode approach caused `StdinException` on Windows terminals and added unnecessary complexity. The `--state` flag continues to work as before for non-interactive use.
- `interactive_menu.dart` removed. `configure-ai` agent selection also uses a numbered prompt.

## 2.1.2

### Documentation

- Updated README to reflect v2.1.x commands — removed unreachable commands, added `arcle configure-ai` and `arcle review` sections, updated "What's New" from 2.0.0 to 2.1.x.

## 2.1.1

### Bug Fixes

- **Fixed crash on Windows when launching the arrow-key state selection menu** — `StdinException: Error setting terminal echo mode` was thrown on certain Windows terminals (cmd.exe, some PowerShell hosts) that report `stdin.hasTerminal = true` but do not support raw mode. Raw-mode setup now happens before any rendering; `StdinException` is caught in `select()` and silently falls back to the numbered list (`1. BLoC / 2. Riverpod / 3. GetX`).

## 2.1.0

### Improvements

- **Decoupled AI scaffolding from `arcle create`** — default project creation now generates only the Flutter Clean Architecture structure. AI agent config (`.ai/`, `.claude/`, `.codex/`, `.gemini/`, `scripts/`) is no longer generated automatically.
- **New command: `arcle configure-ai`** (alias: `arcle agent-init`) — interactive one-question wizard to scaffold AI agent context files for an existing project. Detects state management from `arcle.yaml`; prompts if not found. Supports Claude Code, OpenAI Codex, Google Gemini, or all three.
- **Arrow-key TUI menu for state management selection** — replaced the text-based prompt (typing `bloc`/`getx`/`riverpod`) with an ANSI arrow-key navigable menu. Falls back to a numbered list automatically in CI/CD and non-TTY environments. The `--state` flag still bypasses the menu for scripted use.
- **New command: `arcle review`** (aliases: `arcle audit`, `arcle -r`) — pre-commit quality gate that runs:
  - `dart analyze` — static analysis
  - `dart format --output=none --set-exit-if-changed` — format check
  - Missing-tests scan — checks only files changed in the current git diff; warns on any `lib/` file with no `test/` counterpart
  - `flutter test` (opt-in via `--test`)
  - `flutter test --coverage` with percentage report (opt-in via `--coverage`)
  - AI-assisted diff review via configured agent binary (opt-in via `--ai`)

## 2.0.0

**ARCLE Agentic Flutter Development Platform**

### New Commands

- `arcle agent add <claude|codex|gemini|custom>` — scaffold agent-specific config files (`.claude/`, `.codex/`, `.gemini/`, `.custom-agent/`)
- `arcle agent remove <agent>` — remove an agent configuration directory
- `arcle agent switch <agent>` — set `active_agent` in `.ai/settings.yaml`
- `arcle agent list` — list all configured AI agents in the project
- `arcle agent validate` — validate that all required `.ai/` files exist
- `arcle ai init [--state]` — generate `.ai/` project context & rules directory
- `arcle ai sync` — sync `.ai/settings.yaml` state from `arcle.yaml`
- `arcle ai validate` — check all required `.ai/` config files
- `arcle ai doctor` — diagnose AI configuration health
- `arcle upgrade [--force]` — upgrade an existing ARCLE project to v2.0.0 (SDK, analysis, dimensions, `.ai/`, scripts)

### Project Scaffolding

- New projects now include `.ai/` directory with 6 AI agent context files: `settings.yaml`, `project-context.md`, `architecture-rules.md`, `coding-rules.md`, `security-rules.md`, `permissions.yaml`
- New projects now include Claude Code integration (`.claude/CLAUDE.md`, `.claude/settings.json`)
- New projects now include OpenAI Codex integration (`.codex/instructions.md`, `.codex/settings.json`)
- New projects now include Gemini integration (`.gemini/GEMINI.md`, `.gemini/settings.json`)
- New projects now include `scripts/setup.sh`, `scripts/setup.ps1`, `scripts/doctor.sh`, `scripts/doctor.ps1`

### Breaking Changes

- Replaced `DimensionsTemplates.dimensions(state)` with universal `DimensionsTemplates.dimensions()` — new implementation uses `dart:ui` PlatformDispatcher directly (works for all state management, no GetX dependency)
- Updated `analysis_options.yaml` template: replaced `prefer_relative_imports` with `always_use_package_imports`, added `avoid_unnecessary_containers`, `prefer_single_quotes`, `unnecessary_const`, `unnecessary_new`
- Minimum Dart SDK raised from `^3.5.4` to `>=3.7.0 <4.0.0`

### Improvements

- Generated project `pubspec.yaml` SDK constraint is now automatically set to `>=3.7.0 <4.0.0`
- `buildCommonProjectFiles` now accepts `projectName` parameter for proper AI context generation

## 1.0.4

- Reworked localization management around dedicated top-level commands:
  - `arcle add locale <code>` adds a single locale to the project; on first use it creates the localization infrastructure, and on later calls it appends the locale to the existing setup.
  - `arcle delete locale <code>` removes a single locale's JSON file, updates `supportedLocales` / `isSupported` in `app_strings.dart`, removes the GetX locale section when applicable, and cleans the `assets/langs/` pubspec entry when the last locale is removed.
- Added localization command aliases: `arcle add loc <code>`, `arcle delete loc <code>`, `arcle del locale <code>`, and `arcle del loc --<code>`.
- Added `--<code>` flag shorthand for locale commands such as `arcle add loc --my` and `arcle del loc --my`.
- `add locale` now supports any ISO 639-1 locale code, with built-in country-code mappings for 60+ languages; unknown locales receive English-value placeholder JSON so the app stays runnable while translations are filled in.
- Updated localization injection so feature keys are added to every JSON file under `assets/langs/` and every `// arcle:keys_*` marker in `getx_localization.dart`.
- Added `arcle verify --check-features` to scan every module under `lib/features/` and report missing data, domain, or presentation layer files for the project's state management.
- Added `arcle verify --check-assets` to verify that every asset path declared in `pubspec.yaml` exists on disk.
- Added `arcle verify --check-l10n` to verify that each feature has its `{feature}_title` translation key present in `assets/langs/en.json` (BLoC/Riverpod) or `lib/core/localization/getx_localization.dart` (GetX).
- Added `arcle verify --full` to run `--check-features`, `--check-assets`, and `--check-l10n` in a single pass.

## 1.0.3

**Platform Configuration Improvements:**
- **[CRITICAL FIX]** Added automatic iOS Podfile configuration with minimum deployment target of iOS 13.0.
- **[CRITICAL FIX]** Added automatic iOS Info.plist generation with essential permission descriptions (camera, photos, microphone, location, contacts, calendar).
- **[CRITICAL FIX]** Added post-install hooks to Podfile to ensure consistent iOS build settings across all targets.
- **[CRITICAL FIX]** Fixed iOS builds that would previously fail due to missing Info.plist permission descriptions.
- Added automatic iOS deployment target enforcement to prevent compatibility issues.
- Updated iOS configuration to match Android's rigorous platform setup standard.
- Both Android and iOS are now configured equally during project creation for production-ready apps.
- Created comprehensive `PLATFORM_CONFIGURATION_GUIDE.md` with setup details, checklists, and troubleshooting.

**Build & DI Improvements:**
- Added persistent build version updates in `arcle build apk` with `--version-name` and `--version-code`, which rewrite the target project's `pubspec.yaml`.
- Added persistent environment updates in `arcle build apk --env prod|stag|local`, which rewrite the target project's `lib/core/env/env_factory.dart`.
- Added static 16 KB Android APK compatibility checks with `arcle verify --check-16kb`.
- Added separated `gen-di` and `auto-gen-di` commands with clear documentation on when/why to use each.
- Added comprehensive DI_COMMANDS_GUIDE.md explaining command differences and use cases.

**Developer Experience:**
- Added optional short command aliases such as `new`, `feat`, `health`, `autodi`, `di`, `docs`, `ver`, `b`, `br`, and `bd` while keeping all existing commands unchanged.
- Platform configuration status now shown during project creation (Android & iOS setup feedback).

## 1.0.2

- Added `doctor` command for ARCLE project health checks.
- Added `doctor --fix` for safe ARCLE-owned repairs.
- Added `verify` command to run analyze, test, and BLoC codegen verification.
- Added generated `core/utils/date_formatter.dart` with UTC/local conversion and UX-friendly date helpers.
- Added automatic `intl` dependency injection to generated projects.
- Updated generated notification service to be platform-safe across Android, iOS, macOS, and unsupported platforms.
- Updated generated permission service to use platform-aware permission handling and safe fallbacks.
- Updated README with platform notes for Android, iOS, macOS, and web behavior.
- Removed generated `lib/features/README.md` from new projects across all state management options.

## 1.0.1

- Fixed pubspec description length.
- Added usage example.
