<p align="center">
  <img src="https://raw.githubusercontent.com/asmfahim1/ARCLE/master/lib/docs/arcle_banner.jpg" alt="ARCLE Banner" width="100%" />
</p>

[//]: # (<p align="center">)

[//]: # (  <img src="lib/docs/Gemini_Generated_Image_e3rno6e3rno6e3rn.jfif" alt="ARCLE Logo" width="160" />)

[//]: # (</p>)

<h1 align="center">ARCLE CLI</h1>

<p align="center">
  <strong>Agentic Flutter Development Platform</strong><br>
  Scaffold Clean Architecture projects with BLoC, GetX, or Riverpod, choose Dio or Http networking, and configure AI agent support for Claude Code, Codex, and Gemini.
</p>

<!-- BADGES -->
<p align="center">
  <a href="https://pub.dev/packages/arcle"><img src="https://img.shields.io/pub/v/arcle?color=blue&logo=dart" alt="Pub Version" /></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-0175C2?style=flat&logo=dart&logoColor=white" alt="Dart" /></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-02569B?style=flat&logo=flutter&logoColor=white" alt="Flutter" /></a>
  <a href="https://github.com/asmfahim1/ARCLE/blob/master/LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue" alt="License" /></a>
</p>

---

<!-- ## Why ARCLE

ARCLE removes repetitive setup work for scalable Flutter apps.

- Create a project with Clean Architecture structure
- Choose BLoC, GetX, or Riverpod with a numbered prompt
- Choose Dio or Http networking with unified response and error handling
- Generate full feature modules
- Keep DI and route wiring consistent
- API client ready with Dio or Http
- Session management & token handling
- Multi-language support
- Environment configuration (local, staging, production)
- **Working demo feature** with login & API integration
- **Auto-generated documentation**
- Production-ready code structure
- Build APKs from the CLI
- **AI agent context** — add Claude Code, Codex, or Gemini config via `arcle configure-ai` (opt-in)
- **Pre-commit code review** — `arcle review` catches analyze errors, format issues, and missing tests before you commit -->

---

<table border="0">
  <tr>
    <td width="65%" valign="top">
      <h2>Why ARCLE</h2>
      <p><b>ARCLE</b> removes repetitive setup work for scalable Flutter apps.</p>
      <ul>
        <li><b>Clean Architecture:</b> Create a project with Clean Architecture structure</li>
        <li><b>State Management:</b> Choose BLoC, GetX, or Riverpod with a numbered prompt</li>
        <li><b>Networking:</b> Choose Dio or Http networking with unified response and error handling</li>
        <li><b>Feature Modules:</b> Generate full feature modules</li>
        <li><b>Consistent Architecture:</b> Keep DI and route wiring consistent</li>
        <li><b>API Ready:</b> API client ready with Dio or Http</li>
        <li><b>Security & Session:</b> Session management & token handling</li>
        <li><b>Localization:</b> Multi-language support</li>
        <li><b>Environments:</b> Environment configuration (local, staging, production)</li>
        <li><b>Auth &amp; Users Modules:</b> <b>Built-in auth &amp; sample users features</b> with login flow &amp; API integration (remove <code>users</code> anytime with <code>arcle delete feature users</code>)</li>
        <li><b>Documentation:</b> <b>Auto-generated documentation</b></li>
        <li><b>Quality Standard:</b> Production-ready code structure</li>
        <li><b>CLI Tools:</b> Build APKs from the CLI</li>
        <li><b>AI Agent Context:</b> <b>AI agent context</b> — add Claude Code, Codex, or Gemini config via <code>arcle configure-ai</code> (opt-in)</li>
        <li><b>Code Quality:</b> <b>Pre-commit code review</b> — <code>arcle review</code> catches analyze errors, format issues, and missing tests before you commit</li>
      </ul>
    </td>
    <td width="35%" align="center" valign="middle">
      <img src="https://raw.githubusercontent.com/asmfahim1/ARCLE/master/lib/docs/arcle_animation.gif" alt="ARCLE Logo" width="350" height="200" />
    </td>
  </tr>
</table>

---


## What's New In v3.2.1

- 🛠️ **BLoC `AppSettingsCubit` DI Registration Fix** — Added `@lazySingleton` (`package:injectable/injectable.dart`) to `AppSettingsCubit` so `build_runner` registers it in `injection.config.dart`, and updated `AppBlocProviders` to reuse `BlocProvider<AppSettingsCubit>.value(value: getIt<AppSettingsCubit>())` across `App` and `SettingsScreen`.

## What's New In v3.2.0

- 🔐 **Unified Encrypted Persistence (`flutter_secure_storage` Everywhere)** — Removed `shared_preferences` and `PrefManager`; unified tokens, session state, route persistence, settings, and feature cache-aside data sources (`*_local_source.dart`) under `SecureStorageService` with startup cache hydration.
- 🧩 **Pure Dart 3 `sealed class Result<T>` (No `dartz`) & Native `AppNavigator`** — Replaced `dartz` / `Either` with native Dart 3 `Success<T>` / `Failure<T>` supporting exhaustive switching and `.fold(...)`; added native-SDK `AppNavigator` with URI query/argument parsing, `AppRoutes.isProtected` route guard hooks, `NotFoundScreen`, and automatic `onSessionExpired` login redirection without extra router dependencies.
- 🩺 **Clean Presentation & Crash Diagnostics** — Routed BLoC/GetX/Riverpod `SplashScreen` session checks strictly through `AuthBloc` / `AuthController` / `AuthNotifier` + `CheckAuthUseCase` after a 2-second display duration (`displayDuration = Duration(seconds: 2)`), added zero-dependency `ErrorReporter` wired into `FlutterError.onError` / `PlatformDispatcher.instance.onError`, and added opt-in `ALLOW_RUNTIME_FONTS` flag for offline/CI runs.
- 🧪 **Full Feature & Core Test Pyramid** — `arcle feature` now emits paired `mocktail` unit and widget tests (`model`, `remote_source`, `local_source`, `repository_impl`, `usecase`, `card`, BLoC/Controller/Notifier, and `screen`), while `arcle create` scaffolds core `api_client_test.dart`, `session_manager_test.dart`, and offline `test/flutter_test_config.dart`. `arcle review` excludes non-logic structural files (`entity`, `repository` interfaces, `event`, `state`, `di`, `route_handler`) from false missing-test warnings.
- 🔒 **Production Env, Auth Refresh, Retry & Android R8 Hardening** — `ProdEnv` now fails fast if `PROD_API_BASE_URL` is unset (no fallback to `jsonplaceholder.typicode.com`), non-secret `.env` templates omit `*_API_KEY` placeholders, `SessionManager` uses `flutter_secure_storage` and exposes an `onSessionExpired` stream, `DioClient` and `ApiHttpClient` support single-flight 401 refresh + idempotent backoff/jitter retries + optional TLS certificate pinning, and Android scaffolds enable `isMinifyEnabled = true`, `isShrinkResources = true`, and `android:allowBackup="false"`.
- 🤖 **CLI Automation Flags & Manifest-Tracked Core Upgrades** — Added `--json`, `--quiet`, `--dry-run`, opt-in `--native-flavors` (Android `productFlavors` `stag`/`prod` + auto `--flavor` detection in `arcle build`), and `.arcle/manifest.json` tracking with `arcle upgrade --upgrade-core` to safely update unmodified `lib/core` files.
- 🗑️ **Modular `auth` + `users` Split & Reversible Features (`arcle delete feature <name>`)** — Separated built-in `lib/features/auth/` (`SplashScreen`, `LoginScreen`, `AuthRepository`) from the sample `lib/features/users/` directory (`UsersListScreen`, `UsersRepository`) with `AppRoutes.authenticatedRoute` fallback, and cleanly removes generated or sample feature source/test folders, routes, BLoC/Riverpod DI entries, endpoints, and localization keys (with `--dry-run` preview and `--force`).
- 📱 **iOS IPA Builds & AAB/ZIP64 16 KB Checks** — Added `arcle build ipa` (macOS + `--export-options-plist`) alongside `apk` and `appbundle` without mutating `pubspec.yaml` or `env_factory.dart` (unless `--persist-version` is set), upgraded `arcle verify --check-16kb` to inspect `.aab` (`--artifact`) and handle ZIP64 headers via bounded `RandomAccessFile` reads, and fixed `arcle gen-doc --format word` to export valid binary OOXML `.docx` archives.
- ⚡ **Riverpod 3, BLoC & GetX Stabilization** — Migrated Riverpod features to `Notifier` / `NotifierProvider`, fixed `providers.dart` export directive ordering, nullable `copyWith` clearing, automatic post-generation `dart format`, and `curly_braces_in_flow_control_structures` lints, achieving 0 analyzer issues across all `{bloc, getx, riverpod}` × `{dio, http}` combinations.


## 📦 Installation

### Option 1: Activate globally (Recommended)

```bash
dart pub global activate arcle
```

Then use the `arcle` command directly from anywhere in your terminal.

**Make sure your pub cache bin folder is in your PATH:**

- **Linux/macOS**: `$HOME/.pub-cache/bin`
- **Windows**: `%APPDATA%\Pub\Cache\bin`

Add to your PATH if not already present:
- **Linux/macOS**: Add to `~/.bashrc` or `~/.zshrc`: `export PATH="$PATH:$HOME/.pub-cache/bin"`
- **Windows**: Use System Properties → Environment Variables → Add `%APPDATA%\Pub\Cache\bin`

### Option 2: Run without activating

```bash
dart pub global run arcle:arcle --help
```

## 🚀 Quick Start

```bash
# Create a new project — numbered prompts pick state management and network
arcle create my_app

# Or skip the menus with explicit flags (great for CI/CD)
arcle create my_app --state bloc --network dio
arcle create my_app --state getx --network http
arcle create my_app --state riverpod --network dio

# Optional alias
arcle new my_app

# Add AI agent context after project creation (opt-in)
arcle configure-ai               # interactive wizard — Claude / Codex / Gemini / All
arcle agent-init                 # alias

# Pre-commit quality gate
arcle review                     # full review + coverage + AI report
arcle -r                         # shortcut

# Organize imports
arcle organize imports           # convert to package imports and sort imports
arcle organize imports --check   # preview import changes

# Add a feature
arcle feature auth
arcle feat auth                  # alias

# Build APK
arcle build apk --debug
arcle build apk --release
arcle build apk                    # choose debug/staging, release/production, or both interactively

# Validate project health
arcle doctor
arcle doctor --fix

# Structural verification
arcle verify

# Localization & feature management
arcle add locale en              # Add English (sets up infra on first run)
arcle add locale bn              # Add Bengali
arcle delete locale bn           # Remove Bengali locale
arcle delete feature orders      # Remove feature + tests, routes, DI, endpoints, l10n
arcle del    feature orders -f   # Non-interactive feature removal

# CI/CD pipeline generation
arcle ci add github              # Add a GitHub Actions workflow (.github/workflows/ci.yml)
arcle ci add gitlab              # Add a GitLab CI pipeline (.gitlab-ci.yml)
arcle ci add github --test --coverage --build apk   # Full pipeline: analyze, format, test+coverage, build
arcle ci list                    # Show which pipelines are configured
arcle ci remove github           # Remove a pipeline
```

## 📝 Commands

| Command                            | Description                                                                                        | Alias                     |
|------------------------------------|----------------------------------------------------------------------------------------------------|---------------------------|
| `arcle create <name>`              | Create a new Flutter project (`--state`, `--network`, `--native-flavors`)                          | `arcle new`               |
| `arcle init`                       | Scaffold Clean Architecture in an existing project                                                 | `arcle setup`             |
| `arcle upgrade`                    | Upgrade SDK constraints, `.ai/`, scripts, or core files (`--upgrade-core`)                         |                           |
| `arcle feature <name>`             | Generate feature layers, unit/widget `mocktail` tests, and feature docs                          | `arcle feat`              |
| `arcle configure-ai`               | Add AI agent context files, plus root `docs/PLAN.md`/`docs/HISTORY.md`, to a project               | `arcle agent-init`        |
| `arcle ai <subcommand>`            | Manage shared `.ai/` configuration (`init`, `sync`, `validate`, `doctor`)                          |                           |
| `arcle agent <subcommand>`         | Manage AI agent adapters (`add`, `remove`, `switch`, `list`, `validate`)                           |                           |
| `arcle history add`                | Log AI/human work to root and feature `docs/HISTORY.md`                                            |                           |
| `arcle review`                     | Pre-commit quality gate (analyze, format, missing tests)                                           | `arcle audit`, `arcle -r` |
| `arcle organize imports`           | Convert relative imports to package imports and organize them                                      |                           |
| `arcle doctor`                     | Validate ARCLE project health and safe repairs (`--json` supported)                                | `arcle health`            |
| `arcle verify`                     | Run verification checks (`--full`, `--check-16kb --artifact`, `--json`) -> `docs/verify_report.md` | `arcle ver`               |
| `arcle auto-gen-di`                | Regenerate DI and refresh dependencies (BLoC)                                                      | `arcle autodi`            |
| `arcle gen-di`                     | Regenerate DI files only (BLoC)                                                                    | `arcle di`                |
| `arcle build apk` / `appbundle` / `ipa` | Build Android APK, App Bundle, or macOS iOS IPA with `.env` & FLAVOR injection                | `arcle b`                 |
| `arcle gen-doc`                    | Generate project documentation                                                                     | `arcle docs`              |
| `arcle add locale <code>`          | Add a locale (e.g. `en`, `my`, `fr`)                                                               | `arcle add loc <code>`    |
| `arcle localization <add\|remove>` | Bulk add or remove localization configuration                                                      | `arcle l10n`              |
| `arcle delete feature <name>`      | Remove a feature module, tests, routes, DI bindings, endpoints, and l10n entries                   | `arcle del feat <name>`   |
| `arcle delete locale <code>`       | Remove a locale (`--dry-run`, `--force`)                                                           | `arcle del locale <code>` |
| `arcle ci add <github\|gitlab>`    | Add a CI/CD pipeline                                                                               |                           |
| `arcle ci list`                    | List configured CI/CD pipelines                                                                    |                           |
| `arcle ci remove <github\|gitlab>` | Remove a CI/CD pipeline                                                                            |                           |

All commands support global automation flags: `--json`, `--quiet`, `--no-interactive`, `--version` (`-v`), and `--help` (`-h`).

### `arcle review` flags

| Flag                   | Default | Description                                    |
|------------------------|---------|------------------------------------------------|
| `--skip-analyze`       | off     | Skip `dart analyze`                            |
| `--skip-format`        | off     | Skip `dart format` check                       |
| `--skip-missing-tests` | off     | Skip missing-tests scan                        |
| `--test`               | **on**  | Compatibility flag; tests run by default       |
| `--coverage`           | **on**  | Compatibility flag; coverage runs by default   |
| `--ai`                 | **on**  | Compatibility flag; AI review runs by default  |
| `--skip-test`          | off     | Skip tests and coverage                        |
| `--skip-ai`            | off     | Skip AI-assisted review                        |
| `--staged`             | off     | Diff only staged changes (`git diff --staged`) |
| `--path`               | cwd     | Target project directory                       |

## State Management

ARCLE includes templates and generators for three state management solutions:

### BLoC (Business Logic Component)
- Event-driven architecture with predictable state management
- Automatic DI generation using `GetIt` and `Injectable` (`arcle feature` and `arcle delete feature` keep `injection.config.dart` in sync automatically, with `--skip-codegen` for batch edits; `arcle auto-gen-di` remains available for manual full refreshes)
- Best for: Complex apps with multiple features and events

### GetX
- Lightweight, reactive state management with bindings
- No `build_runner` needed
- Best for: Quick prototyping and small to medium apps

### Riverpod
- Type-safe provider-based state management
- No context needed, functional approach
- Best for: Apps requiring strong typing and immutability

## 🤖 AI Agent Configuration

`arcle create` generates only the Flutter Clean Architecture structure. To add AI agent context files run this from your project root after creation:

```bash
arcle configure-ai   # interactive wizard — pick Claude / Codex / Gemini / All / Skip
```

This writes:
- `.ai/` — shared context files (`settings.yaml`, `project-context.md`, `architecture-rules.md`, `coding-rules.md`, `security-rules.md`, `permissions.yaml`)
- `.claude/` — Claude Code integration (`CLAUDE.md`, `settings.json`)
- `.codex/` — OpenAI Codex integration (`CODEX.md`, `settings.json`)
- `.gemini/` — Google Gemini integration (`GEMINI.md`, `settings.json`)
- `scripts/` — setup and doctor scripts for your team

State management is read from `arcle.yaml` automatically. Use `--force` to overwrite existing config.

## 📚 Documentation & Work Tracking

`arcle create` / `arcle init` / `arcle configure-ai` all seed a root `docs/` folder, and every `arcle feature <name>` adds its own `docs/` folder too:

```
my_awesome_app/
├── docs/
│   ├── PLAN.md                 ← whole-project plan
│   └── HISTORY.md               ← whole-project work log (newest entries on top)
└── lib/features/login/
    └── docs/
        ├── login_plan.md        ← this feature's plan
        └── login_history.md      ← this feature's work log
```

Feature docs are named after the feature (`<name>_plan.md` / `<name>_history.md`) so it's always clear which feature a file belongs to, even when several files are open side by side.

When an AI agent is configured via `arcle configure-ai`, its instruction file (`CLAUDE.md`, `.codex/CODEX.md`, or `GEMINI.md`) tells it to log work as it goes:

```bash
arcle history add --summary "Fixed login crash" --agent claude
arcle history add --feature login --summary "Implemented login API" --agent claude
```

The first form appends a row to root `docs/HISTORY.md`; adding `--feature <name>` also appends to that feature's `lib/features/<name>/docs/<name>_history.md`, so you get the full project history at the root and per-feature history inside each feature module.

## ✅ Requirements

- **Dart SDK**: `>=3.10.0 <4.0.0`
- **Flutter**: 3.38.10 or higher
- **Operating System**: macOS, Linux, or Windows
- **Terminal**: bash, sh, zsh, PowerShell, or Windows Terminal

## Platform Notes

- **Android:** ARCLE automatically configures Gradle build files with SDK versions (minSdk 21, compileSdk 35) and desugaring support for modern Java features. APK building is fully supported via `arcle build apk`.
- **iOS:** ARCLE automatically configures the iOS deployment target (13.0+) in Podfile and generates essential permission descriptions in Info.plist for camera, photos, microphone, location, calendar, and contacts access.
- Generated notification and permission services include platform guards so unsupported platforms fail safely instead of crashing.
- **iOS Release Builds:** Remember to configure Apple signing in Xcode, set your Team ID, and manage provisioning profiles before building for distribution.
- Web is safe for shared app code, but local notifications and runtime permissions are intentionally treated as unsupported by default.

## 🔒 Secure Build System & Environment Management

ARCLE integrates an enterprise-grade, zero-dependency environment configuration and release build pipeline:

### 1. Zero-Dependency Compile-Time Environment (`.env`)
- Scaffolded Flutter projects include a single root `.env` (gitignored) and `.env.example` (tracked in git).
- **No plaintext assets**: ARCLE injects variables directly at compile time via `--dart-define-from-file=.env`. The `.env` file is **never bundled** into the APK assets (unlike packages like `flutter_dotenv`), eliminating trivial asset extraction attacks (`unzip app.apk`).
- `ProdEnv`, `StagEnv`, and `LocalEnv` classes read `PROD_API_BASE_URL`, `STAG_API_BASE_URL`, and `LOCAL_API_BASE_URL` using compile-time `const String.fromEnvironment(...)`.
- `FLAVOR` can be switched dynamically at build time or resolved through `EnvFactory.current()`.

### 2. Automated Release Security (`arcle build apk --release`)
When you build a release APK using ARCLE, the CLI automatically:
- **Injects Environment**: Passes `--dart-define-from-file=.env` and `--dart-define=FLAVOR=$env`.
- **Pre-Build Verification**: Validates that `.env` exists; in interactive mode, prompts to copy from `.env.example` if missing.
- **Dart Symbol Obfuscation**: Injects `--obfuscate` to scramble class names, method names, and architectural identifiers inside the native AOT binary (`libapp.so`).
- **Symbol Stripping**: Injects `--split-debug-info=build/app/outputs/symbols` to extract debug symbol tables, drastically reducing APK binary size while retaining crash dump symbolication capability.
- **Android ProGuard / R8 Rules**: Scaffolds `android/app/proguard-rules.pro` and links it in `app/build.gradle` to protect Java/Kotlin Flutter embedding wrappers during Android minification.
- **Version & Artifact Renaming**: Passes `--build-name`/`--build-number` cleanly without mutating `pubspec.yaml` (unless `--persist-version` is set) and renames the built `.apk` / `.aab` artifact with app name, flavor, and version.

### 3. What Developers Miss When Using Default / Android Studio Builds
If developers build via `flutter build apk` (without flags) or Android Studio's **Build -> Flutter -> Build APK**:
| Security Feature | Android Studio / Default CLI | `arcle build apk --release` |
| :--- | :---: | :---: |
| **`.env` Injection** | ❌ Ignored (values fall back to defaults) | ✅ **Automatic (`--dart-define-from-file=.env`)** |
| **Dart Machine Code Obfuscation** | ❌ Disabled (`libapp.so` symbols exposed) | ✅ **Automatic (`--obfuscate`)** |
| **Debug Symbol Stripping** | ❌ Disabled (bloated APK) | ✅ **Automatic (`--split-debug-info=...`)** |
| **Flavor Selection** | ❌ Manual define flag required | ✅ **Automatic via `--env prod\|stag\|local`** |
| **Missing `.env` Guard** | ❌ Silent failure | ✅ **Pre-build check with guided copy** |
| **ProGuard Rules Scaffolding** | ⚠️ Must be manually written | ✅ **Automatic `proguard-rules.pro`** |

### 4. How to Build Securely Outside ARCLE (CI / IDE)
If you need to build in CI or an IDE without the ARCLE CLI:
```bash
flutter build apk --release \
  --dart-define-from-file=.env \
  --dart-define=FLAVOR=prod \
  --obfuscate \
  --split-debug-info=build/app/outputs/symbols
```
In Android Studio: add `--dart-define-from-file=.env` to **Run/Debug Configurations -> Additional run args**.  
In VS Code: add `"--dart-define-from-file=.env"` to `args` in `.vscode/launch.json`.

## Build Behavior

- `arcle build apk|appbundle|ipa --version-name ... --version-code ...` passes Flutter `--build-name` and `--build-number` without mutating `pubspec.yaml` unless `--persist-version` is explicitly specified
- `arcle build apk|appbundle|ipa --env prod|stag|local` passes `--dart-define=FLAVOR=...` at build time without rewriting `lib/core/env/env_factory.dart`
- `arcle build ipa` requires macOS with Xcode installed and optionally accepts `--export-options-plist`
- Release builds automatically inject `.env` (`--dart-define-from-file=.env`), `--obfuscate`, and `--split-debug-info`

## 🧪 Troubleshooting

### Command Not Found: arcle

```bash
dart pub global activate arcle

# Linux/macOS — add to ~/.bashrc or ~/.zshrc
export PATH="$PATH:$HOME/.pub-cache/bin"

# Windows — add to System Environment Variables
%APPDATA%\Pub\Cache\bin
```

### Flutter SDK Not Found

```bash
flutter --version
which flutter   # or 'where flutter' on Windows
```

### Build Failures

```bash
flutter channel stable
flutter upgrade
```

## 🏗️ Project Structure

```
my_awesome_app/
├── .env                                # Local secrets & API keys (gitignored)
├── .env.example                        # Template environment keys (committed to git)
├── lib/
│   ├── main.dart                       # App entry point
│   ├── bootstrap.dart                  # Bootstrap configuration
│   ├── app/
│   │   └── app.dart                    # App widget setup
│   ├── core/                           # Shared infrastructure
│   │   ├── network/                    # ApiClient (Dio/Http), BaseResponse, ApiFailure, Result
│   │   ├── services/                   # Session, Secure Storage, ErrorReporter, Notifications, Permissions
│   │   ├── theme_manager/              # AppTheme, AppColors, Dimensions
│   │   ├── di/                         # Dependency injection setup
│   │   ├── env/                        # Environment configurations (Prod, Stag, Local)
│   │   ├── localization/               # Localization & translation loader
│   │   ├── route_handler/              # Routing & navigation
│   │   ├── utils/                      # Constants, dialogs, helpers
│   │   └── common_widgets/             # Reusable UI widgets (CommonRetryWidget, etc.)
│   └── features/
│       ├── auth/                       # Core auth feature (splash, login, session)
│       │   ├── data/
│       │   ├── domain/
│       │   └── presentation/
│       ├── users/                      # Sample users feature (removable via delete feature users)
│       └── settings/                   # Settings feature (included!)
├── assets/
│   ├── images/
│   ├── icons/
│   └── langs/
│       ├── en.json
│       └── bn.json
├── test/
└── pubspec.yaml
```

## 📋 Feature Structure by State Management

```
BLoC:
lib/features/feature_name/presentation/
├── pages/   bloc/  widgets/
│            ├── feature_name_bloc.dart
│            ├── feature_name_event.dart
│            └── feature_name_state.dart

GetX:
lib/features/feature_name/presentation/
├── pages/   controller/  bindings/  widgets/

Riverpod:
lib/features/feature_name/presentation/
├── pages/   providers/  state/  widgets/
```

## 🌟 Features

- 📦 Full project scaffolding with Clean Architecture
- 🎯 Interactive state management selection (numbered prompt, works on all terminals)
- 🧩 Feature generation (data/domain/presentation layers)
- 🔄 Automatic DI wiring (BLoC/GetIt/Injectable)
- 📱 Build APK, App Bundle, and iOS IPA (debug and release modes)
- 📚 Documentation generation
- 🎨 Pre-configured theming system
- 🌐 Dual network client setup with Dio or Http and unified error handling
- 🌍 Per-locale management with `arcle add locale` and `arcle delete locale`
- 🔍 Deep project analysis with `arcle verify --full`
- 🤖 Optional AI agent context (Claude Code, Codex, Gemini) via `arcle configure-ai`
- 🧠 Universal responsive `Dimensions` class via `dart:ui` PlatformDispatcher
- ✅ Pre-commit quality gate with `arcle review`

## 🎓 Toolchain

- Dart SDK: `>=3.10.0 <4.0.0`
- Flutter: 3.38.10+ (stable channel recommended)

See `TOOLCHAIN.md` for release-specific versions and environment setup details.

## 🗺️ Roadmap

- ☐ Add support for more state management options (Provider, Redux)
- ✅ Generate unit tests automatically *(added in v3.2.0 via `arcle create` & `arcle feature`)*
- ☐ Add GraphQL support
- ✅ Generate widget tests *(added in v3.2.0 via `arcle create` & `arcle feature`)*
- ☐ Add Firebase integration option
- ☐ Support for custom templates

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Commit your changes
4. Push to your branch
5. Open a pull request

## 📄 License

MIT License. See [LICENSE](https://github.com/asmfahim1/ARCLE/blob/master/LICENSE).

## 🙏 Acknowledgments

- Flutter team for the amazing framework
- BLoC, GetX, Riverpod library maintainers
- Clean Architecture community
- All contributors

## ⭐ Star History

If ARCLE helps you, consider giving it a star! ⭐

**Happy Coding! 🚀**
