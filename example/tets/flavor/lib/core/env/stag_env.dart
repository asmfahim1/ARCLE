import 'package:flavor/core/env/env.dart';

class StagEnv implements Env {
  @override
  String get name => 'stag';

  @override
  String get apiBaseUrl => const String.fromEnvironment(
    'STAG_API_BASE_URL',
    defaultValue: 'https://jsonplaceholder.typicode.com',
  );
}
