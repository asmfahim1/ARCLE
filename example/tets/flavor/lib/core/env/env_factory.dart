import 'package:flavor/core/env/env.dart';
import 'package:flavor/core/env/local_env.dart';
import 'package:flavor/core/env/prod_env.dart';
import 'package:flavor/core/env/stag_env.dart';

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
