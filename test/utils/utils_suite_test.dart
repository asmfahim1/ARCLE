import 'dart:io';

import 'package:arcle/src/utils/dart_import_normalizer.dart';
import 'package:arcle/src/utils/docx_builder.dart';
import 'package:arcle/src/utils/history_writer.dart';
import 'package:arcle/src/utils/identifier_validator.dart';
import 'package:arcle/src/utils/pubspec_editor.dart';
import 'package:arcle/src/utils/report_writer.dart';
import 'package:arcle/src/utils/string_helpers.dart';
import 'package:test/test.dart';

void main() {
  group('IdentifierValidator', () {
    test('validates package names and blocks traversal and keywords', () {
      expect(IdentifierValidator.validatePackageName('my_app'), isNull);
      expect(IdentifierValidator.validatePackageName('../escape'), isNotNull);
      expect(IdentifierValidator.validatePackageName('a/b'), isNotNull);
      expect(IdentifierValidator.validatePackageName('class'), isNotNull);
      expect(IdentifierValidator.validatePackageName('123bad'), isNotNull);
      expect(IdentifierValidator.validatePackageName('MyApp'), isNotNull);
    });

    test('validates feature names and checks isWithinBase', () {
      expect(
        IdentifierValidator.validateFeatureName('user_profile', 'user_profile'),
        isNull,
      );
      expect(
        IdentifierValidator.validateFeatureName('../bad', 'bad'),
        isNotNull,
      );
      expect(
        IdentifierValidator.validateFeatureName('return', 'return'),
        isNotNull,
      );

      final base = Directory(Directory.systemTemp.path);
      final child = Directory('${base.path}${Platform.pathSeparator}child');
      final sibling = Directory(
        '${base.parent.path}${Platform.pathSeparator}outside_dir',
      );
      expect(IdentifierValidator.isWithinBase(base, child), isTrue);
      expect(IdentifierValidator.isWithinBase(base, base), isTrue);
      expect(IdentifierValidator.isWithinBase(base, sibling), isFalse);
    });
  });

  group('PubspecEditor', () {
    test(
      'adds deps, sdk deps, dev deps, updates sdk/version and assets idempotently',
      () {
        const initial = '''
name: 'sample_app' # comment
version: 1.0.0+1
environment:
  sdk: ^3.8.0
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  flutter_test:
    sdk: flutter
flutter:
  uses-material-design: true
  # To add assets to your application, add an assets section, like this:
  # assets:
  #   - images/a_dot_burr.jpeg
''';
        expect(PubspecEditor.readValue(initial, 'name'), 'sample_app');

        var updated = PubspecEditor.addDependency(initial, 'dio', '^5.7.0');
        updated = PubspecEditor.addDependency(
          updated,
          'intl',
          '>=0.19.0 <0.21.0',
        );
        updated = PubspecEditor.addSdkDependency(
          updated,
          'flutter_localizations',
        );
        updated = PubspecEditor.addDevDependency(
          updated,
          'build_runner',
          '^2.15.1',
        );
        updated = PubspecEditor.updateSdkConstraint(updated, '>=3.10.0 <4.0.0');
        updated = PubspecEditor.replaceVersion(updated, '1.2.3+4');
        updated = PubspecEditor.ensureAssets(updated, const [
          'assets/images/',
          'assets/langs/',
        ]);

        expect(updated, contains('dio: ^5.7.0'));
        expect(updated, contains('intl: ">=0.19.0 <0.21.0"'));
        expect(updated, contains('flutter_localizations:\n    sdk: flutter'));
        expect(updated, contains('build_runner: ^2.15.1'));
        expect(updated, contains('sdk: ">=3.10.0 <4.0.0"'));
        expect(updated, contains('version: 1.2.3+4'));
        expect(updated, contains('assets/images/'));
        expect(updated, contains('assets/langs/'));

        // Idempotent on second run
        final second = PubspecEditor.ensureAssets(
          PubspecEditor.addDependency(updated, 'dio', '^5.7.0'),
          const ['assets/images/', 'assets/langs/'],
        );
        expect(second, equals(updated));

        final removed = PubspecEditor.removeAsset(updated, 'assets/langs/');
        expect(removed, isNot(contains('assets/langs/')));
      },
    );

    test('preserves CRLF endings and expands inline dependency maps', () {
      const crlfInput =
          'name: crlf_app # trailing note\r\n'
          'version: 1.0.0\r\n'
          'dependencies: {}\r\n'
          'dev_dependencies: { test: ^1.25.0 }\r\n';
      expect(PubspecEditor.readValue(crlfInput, 'name'), 'crlf_app');

      var edited = PubspecEditor.addDependency(crlfInput, 'dio', '^5.7.0');
      edited = PubspecEditor.addDevDependency(edited, 'mocktail', '^1.0.4');

      expect(edited, contains('\r\n'));
      expect(edited, isNot(contains('dependencies: {}')));
      expect(edited, contains('dependencies:\r\n  dio: ^5.7.0'));
      expect(
        edited,
        contains('dev_dependencies:\r\n  mocktail: ^1.0.4\r\n  test: ^1.25.0'),
      );
    });

    test(
      'preserves nested inline maps with internal commas during expansion',
      () {
        const nested =
            'name: nested_app\n'
            'dependencies: { my_pkg: { git: https://x/y.git, ref: main }, http: ^1.2.2 }\n';
        final updated = PubspecEditor.addDependency(nested, 'get_it', '^9.0.0');
        expect(
          updated,
          contains('  my_pkg: { git: https://x/y.git, ref: main }'),
        );
        expect(updated, contains('  get_it: ^9.0.0'));
        expect(updated, contains('  http: ^1.2.2'));
      },
    );
  });

  group('DartImportNormalizer', () {
    test(
      'normalizes multi-line show/hide/conditional imports and marker lines',
      () {
        const source = '''
import '../../core/app.dart';
import 'package:flutter/material.dart'
    show
        BuildContext,
        Widget;
import 'dart:async';

class Demo {}
''';
        final normalized = DartImportNormalizer.normalizeContent(
          source,
          relativeFilePath: 'lib/features/demo/demo_screen.dart',
          packageName: 'my_app',
        );
        expect(
          normalized,
          contains(
            "import 'dart:async';\n\nimport 'package:flutter/material.dart'",
          ),
        );
        expect(normalized, contains("import 'package:my_app/core/app.dart';"));
        expect(normalized, contains('Widget;'));

        const withMarker = '''
import 'package:flutter/material.dart';
import '../../features/auth/auth_screen.dart';
// arcle:feature_imports

class AppRouter {}
''';
        final tempDir = Directory.systemTemp.createTempSync('arcle_norm_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('name: my_app\n');
          final markerNormalized =
              DartImportNormalizer.normalizeContentWithMarker(
                withMarker,
                projectDir: tempDir,
                relativeFilePath: 'lib/core/route_handler/app_router.dart',
              );
          expect(
            markerNormalized,
            contains(
              "import 'package:my_app/features/auth/auth_screen.dart';\n// arcle:feature_imports",
            ),
          );
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });

  group('DocxBuilder, HistoryWriter, ReportWriter & StringHelpers', () {
    test('DocxBuilder escapes XML and produces valid PK zip bytes', () {
      expect(
        DocxBuilder.xmlEscape('<a & "b">'),
        '&lt;a &amp; &quot;b&quot;&gt;',
      );
      final bytes = DocxBuilder.buildDocxBytes(
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>Hello</w:t></w:r></w:p></w:body></w:document>',
      );
      expect(bytes.take(4).toList(), equals([0x50, 0x4b, 0x03, 0x04]));
      expect(bytes.length, greaterThan(100));
    });

    test('HistoryWriter escapes pipes and newlines in markdown rows', () {
      final tempDir = Directory.systemTemp.createTempSync('arcle_hist_');
      try {
        HistoryWriter.appendRoot(
          tempDir,
          summary: 'Fix | bug\nin header',
          agent: 'gemini',
          feature: 'auth|core',
          at: DateTime(2026, 12, 13),
        );
        final content = File(
          '${tempDir.path}${Platform.pathSeparator}docs${Platform.pathSeparator}HISTORY.md',
        ).readAsStringSync();
        expect(content, contains('Fix \\| bug in header'));
        expect(content, contains('auth\\|core'));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('ReportWriter names reports consistently by command', () {
      expect(ReportWriter.filenameFor('verify'), 'verify_report.md');
      expect(ReportWriter.filenameFor('review'), 'review_report.md');
    });

    test('StringHelpers.toCamelCase handles empty strings safely', () {
      expect(StringHelpers.camelCase(''), '');
      expect(StringHelpers.camelCase('user_profile'), 'userProfile');
    });
  });
}
