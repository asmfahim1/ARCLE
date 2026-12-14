import 'package:arcle/src/templates/core/env_templates.dart';
import 'package:test/test.dart';

void main() {
  group('EnvTemplates', () {
    test('envFile generates non-secret multi-environment URLs', () {
      final content = EnvTemplates.envFile();
      expect(content, contains('FLAVOR=stag'));
      expect(content, contains('PROD_API_BASE_URL=https://api.example.com'));
      expect(
        content,
        contains('STAG_API_BASE_URL=https://jsonplaceholder.typicode.com'),
      );
      expect(content, contains('LOCAL_API_BASE_URL=http://10.0.2.2:3000'));
      expect(content, isNot(contains('PROD_API_KEY')));
      expect(content, isNot(contains('STAG_API_KEY')));
      expect(content, isNot(contains('LOCAL_API_KEY')));
    });

    test('envExampleFile generates non-secret template configuration', () {
      final content = EnvTemplates.envExampleFile();
      expect(content, contains('FLAVOR=stag'));
      expect(content, contains('PROD_API_BASE_URL=https://api.example.com'));
      expect(
        content,
        contains('STAG_API_BASE_URL=https://staging.api.example.com'),
      );
      expect(content, contains('LOCAL_API_BASE_URL=http://10.0.2.2:3000'));
      expect(content, isNot(contains('PROD_API_KEY')));
    });

    test('prodEnv fails fast when PROD_API_BASE_URL is missing', () {
      final code = EnvTemplates.envProd();
      expect(
        code,
        contains("String.fromEnvironment(\n    'PROD_API_BASE_URL'"),
      );
      expect(code, contains('throw StateError('));
      expect(code, isNot(contains('jsonplaceholder.typicode.com')));
    });

    test('stagEnv reads STAG_API_BASE_URL from environment', () {
      final code = EnvTemplates.envStag();
      expect(
        code,
        contains("String.fromEnvironment(\n        'STAG_API_BASE_URL'"),
      );
      expect(
        code,
        contains("defaultValue: 'https://jsonplaceholder.typicode.com'"),
      );
    });

    test('localEnv reads LOCAL_API_BASE_URL from environment', () {
      final code = EnvTemplates.envLocal();
      expect(
        code,
        contains("String.fromEnvironment(\n        'LOCAL_API_BASE_URL'"),
      );
      expect(code, contains("defaultValue: 'http://10.0.2.2:3000'"));
    });

    test('envFactory resolves FLAVOR and handles prod, stag, and local', () {
      final code = EnvTemplates.envFactory();
      expect(
        code,
        contains(
          "const flavor = String.fromEnvironment('FLAVOR', defaultValue: 'stag');",
        ),
      );
      expect(code, contains("case 'prod':\n        return ProdEnv();"));
      expect(code, contains("case 'stag':\n        return StagEnv();"));
      expect(code, contains("case 'local':\n        return LocalEnv();"));
    });
  });
}
