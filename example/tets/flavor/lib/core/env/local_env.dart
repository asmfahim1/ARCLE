import 'package:flavor/core/env/env.dart';

class LocalEnv implements Env {
  @override
  String get name => 'local';

  @override
  String get apiBaseUrl => const String.fromEnvironment(
    'LOCAL_API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );
}
