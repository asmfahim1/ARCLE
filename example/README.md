# ARCLE CLI - Usage Examples

ARCLE is a Flutter CLI that scaffolds Clean Architecture projects with BLoC, GetX, or Riverpod.

## Installation

```bash
dart pub global activate arcle
```

Ensure the pub cache bin is in your PATH:

- **Linux/macOS**: `export PATH="$PATH:$HOME/.pub-cache/bin"`
- **Windows**: Add `%APPDATA%\Pub\Cache\bin` to System Environment Variables

---

## Quick Start

### 1. Create a New Project

```bash
# Create a new project
# Interactive (prompts for state management and network client)
arcle create my_app

# Explicit state and network
arcle create my_app --state bloc --network dio
arcle create my_app --state getx --network http
arcle create my_app --state riverpod --network dio

# Opt-in native Android flavors (stag, prod)
arcle create my_app --state bloc --native-flavors

# Short alias
arcle new my_app
```

### 2. Scaffold an Existing Project

```bash
arcle init
arcle init --state bloc
arcle setup            # alias
```

### 3. Generate a Feature

```bash
arcle feature payments
arcle feature payments --state bloc
arcle feat payments    # alias
```

Creates data/domain/presentation layers, wires routes, DI, endpoints, and localization keys automatically.

### 4. Localization

Locales are managed individually — you can add and remove any ISO 639-1 locale code.

#### Add a locale

```bash
arcle add locale en              # English — bootstraps dart infra on first run
arcle add locale bn              # Bengali — appends to existing infra
arcle add locale my              # Myanmar/Burmese
arcle add locale fr              # French
arcle add loc --de               # German (flag short form)
arcle add loc --ja --state getx  # Japanese with explicit state
```

First call creates:
- `lib/core/localization/app_strings.dart` — `AppLocalizations` delegate (BLoC/Riverpod) or `.tr` extension (GetX)
- `lib/core/localization/getx_localization.dart` — GetX `Language` class (GetX only)

Every call creates `assets/langs/<code>.json` and updates `pubspec.yaml`.  
Known locales (`en`, `bn`) get curated translations; all others get an English-value placeholder so the app stays runnable while you translate.

#### Remove a locale

```bash
arcle delete locale bn           # remove Bengali locale (prompts for confirmation)
arcle del locale en --force      # remove English, skip prompt
arcle del loc --my               # flag short form
```

Deletes `assets/langs/<code>.json`, removes the locale from `supportedLocales` / `isSupported` in `app_strings.dart`, and removes the GetX section when applicable.  
When the last JSON file is removed the `assets/langs/` entry is also cleaned from `pubspec.yaml`.

### 5. Build Artifacts

```bash
arcle build apk --debug
arcle build apk --release
arcle build appbundle --release
arcle build ipa --release --export-options-plist ios/ExportOptions.plist

# Short aliases
arcle bd     # debug
arcle br     # release

# Non-mutating version/env flags (add --persist-version to write pubspec.yaml)
arcle build apk --release --env prod --version-name 2.0.0 --version-code 20
```

### 6. Verify, Review, Upgrade & Feature Rollback

```bash
# Basic: analyze + test
arcle verify
arcle ver                          # alias

# Optional checks & 16 KB inspection (APK or AAB)
arcle verify --skip-analyze
arcle verify --skip-test
arcle verify --check-16kb
arcle verify --check-16kb --artifact build/app/outputs/bundle/release/app-release.aab

# Structural & full analysis
arcle verify --check-features      # each feature has all required layer files
arcle verify --check-assets        # every pubspec.yaml asset path exists on disk
arcle verify --check-l10n          # every feature has its translation key
arcle verify --full                # run all of the above at once

# Pre-commit review, feature removal & core upgrade
arcle review
arcle delete feature users       # removes sample users feature, tests, routes, DI, endpoints & l10n
arcle upgrade --upgrade-core       # updates unmodified manifest-tracked lib/core files
```

### 7. Project Health

```bash
arcle doctor                       # validate project structure and dependencies
arcle doctor --fix                 # apply safe ARCLE-managed repairs
arcle health                       # alias
```

### 8. Dependency Injection (BLoC)

```bash
arcle auto-gen-di     # regenerate DI + run build_runner
arcle autodi          # alias

arcle gen-di          # regenerate DI files only
arcle di              # alias
```

### 9. Documentation

```bash
arcle gen-doc
arcle docs            # alias
```

---

## Supported State Management

| State       | Pattern                        | DI               | Code Gen     |
|-------------|--------------------------------|------------------|--------------|
| **BLoC**    | Event-driven, predictable      | GetIt + Injectable | build_runner |
| **GetX**    | Reactive, controller-based     | Built-in GetX    | None         |
| **Riverpod**| Type-safe, provider-based      | Built-in         | None         |

---

## Generated Project Structure

```
my_app/
├── lib/
│   ├── core/
│   │   ├── di/                    # DI setup
│   │   ├── localization/          # AppLocalizations / GetX Language
│   │   ├── network/               # DioClient / ApiHttpClient, Result<T>, ApiFailure
│   │   ├── route_handler/         # AppNavigator, AppRoutes & AppRouter
│   │   ├── services/              # SecureStorageService, SessionManager, ErrorReporter
│   │   ├── env/                   # Environment configs (Prod, Stag, Local)
│   │   └── utils/                 # Constants, colors, validators, etc.
│   └── features/
│       ├── auth/                  # Core auth module (splash, login, session)
│       ├── users/                 # Sample users directory (removable via delete feature users)
│       ├── settings/              # Theme & language settings
│       └── feature_name/
│           ├── data/
│           ├── domain/
│           └── presentation/
├── assets/
│   ├── images/
│   ├── icons/
│   └── langs/
│       ├── en.json
│       └── bn.json
└── pubspec.yaml
```

---

## Learn More

- **GitHub**: https://github.com/asmfahim1/ARCLE
- **pub.dev**: https://pub.dev/packages/arcle
- **Issues**: https://github.com/asmfahim1/ARCLE/issues
