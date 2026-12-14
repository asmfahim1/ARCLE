class EnvTemplates {
  static String envBase() => '''
abstract class Env {
  String get name;
  String get apiBaseUrl;
}
''';

  static String envProd() => '''
import 'env.dart';

class ProdEnv implements Env {
  static const String _rawApiBaseUrl = String.fromEnvironment(
    'PROD_API_BASE_URL',
  );

  @override
  String get name => 'prod';

  @override
  String get apiBaseUrl {
    if (_rawApiBaseUrl.isEmpty) {
      throw StateError(
        'PROD_API_BASE_URL must be provided via --dart-define-from-file=.env '
        'or --dart-define=PROD_API_BASE_URL=... for FLAVOR=prod builds.',
      );
    }
    return _rawApiBaseUrl;
  }
}
''';

  static String envStag() => '''
import 'env.dart';

class StagEnv implements Env {
  @override
  String get name => 'stag';

  @override
  String get apiBaseUrl => const String.fromEnvironment(
        'STAG_API_BASE_URL',
        defaultValue: 'https://jsonplaceholder.typicode.com',
      );
}
''';

  static String envLocal() => '''
import 'env.dart';

class LocalEnv implements Env {
  @override
  String get name => 'local';

  @override
  String get apiBaseUrl => const String.fromEnvironment(
        'LOCAL_API_BASE_URL',
        defaultValue: 'http://10.0.2.2:3000',
      );
}
''';

  static String envFactory() => '''
import 'env.dart';
import 'local_env.dart';
import 'prod_env.dart';
import 'stag_env.dart';

class EnvFactory {
  // Swap this at build time or by flavor via --dart-define=FLAVOR=prod|stag|local
  static Env current() {
    const flavor = String.fromEnvironment('FLAVOR', defaultValue: 'stag');

    switch (flavor) {
      case 'prod':
        return ProdEnv();
      case 'stag':
        return StagEnv();
      case 'local':
        return LocalEnv();
      default:
        return StagEnv();
    }
  }

  // Compatibility helper for older templates.
  static Env getEnv() => current();
}
''';

  static String envFile() => '''
# ─────────────────────────────────────────────────────────────────────────────
# ARCLE Application Environment Configuration
# DO NOT COMMIT THIS FILE TO VERSION CONTROL
# Security Note: Values passed via --dart-define-from-file=.env are bundled
# into client binaries at compile time; never store privileged backend secrets
# in client builds.
# ─────────────────────────────────────────────────────────────────────────────

# Active Flavor: prod | stag | local
FLAVOR=stag

# ── Production Environment ──────────────────────────────────────────────────
PROD_API_BASE_URL=https://api.example.com

# ── Staging Environment ─────────────────────────────────────────────────────
STAG_API_BASE_URL=https://jsonplaceholder.typicode.com

# ── Local Development Environment ───────────────────────────────────────────
LOCAL_API_BASE_URL=http://10.0.2.2:3000
''';

  static String envExampleFile() => '''
# ─────────────────────────────────────────────────────────────────────────────
# ARCLE Environment Template
# Copy this file to .env and fill in your non-secret client configuration.
# Security Note: --dart-define-from-file embeds constants in app binaries.
# Keep privileged credentials and API secrets on your backend server.
# ─────────────────────────────────────────────────────────────────────────────

FLAVOR=stag

# Production Environment
PROD_API_BASE_URL=https://api.example.com

# Staging Environment
STAG_API_BASE_URL=https://staging.api.example.com

# Local Environment
LOCAL_API_BASE_URL=http://10.0.2.2:3000
''';
}
