import 'package:flavor/core/env/env.dart';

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
