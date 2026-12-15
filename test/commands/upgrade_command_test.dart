import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/upgrade_command.dart';
import 'package:arcle/src/generators/project_generator.dart';
import 'package:arcle/src/state_management.dart';
import 'package:arcle/src/ui/cli_ui.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:arcle/src/utils/template_manifest.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _QuietConsole extends Console {
  _QuietConsole() : super(enableColor: false, hasTerminal: false);
  final lines = <String>[];
  @override
  void line(String message) => lines.add(message);
  @override
  void error(String message) => lines.add(message);
}

void main() {
  group('UpgradeCommand', () {
    test('parser supports --upgrade-core flag', () {
      expect(UpgradeCommand.parser().parse([])['upgrade-core'], isFalse);
      expect(
        UpgradeCommand.parser().parse(['--upgrade-core'])['upgrade-core'],
        isTrue,
      );
    });

    test(
      '--upgrade-core updates unmodified manifest files and preserves local edits',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_up_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('''
name: upgrade_app
version: 1.0.0+1
environment:
  sdk: ">=3.10.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
''');
          final generator = ProjectGenerator(
            ui: CliUi(_QuietConsole()),
            state: StateManagement.riverpod,
            stateVersion: null,
            force: true,
            projectName: 'upgrade_app',
          );
          await generator.scaffold(tempDir);

          final resultFile = File(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}network${Platform.pathSeparator}result.dart',
          );
          final storageFile = File(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}services${Platform.pathSeparator}secure_storage_service.dart',
          );
          final errorReporterFile = File(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}services${Platform.pathSeparator}error_reporter.dart',
          );

          // Delete one managed file so upgrade recreates it, mark result.dart
          // outdated in manifest so it upgrades safely, and customize
          // secure_storage_service.dart so it is skipped without --force.
          errorReporterFile.deleteSync();
          const oldResult = '// legacy result placeholder\n';
          resultFile.writeAsStringSync(oldResult);
          final manifestFile = File(
            '${tempDir.path}${Platform.pathSeparator}.arcle${Platform.pathSeparator}manifest.json',
          );
          final manifest =
              jsonDecode(manifestFile.readAsStringSync())
                  as Map<String, dynamic>;
          final fileHashes = Map<String, dynamic>.from(
            manifest['files'] as Map,
          );
          fileHashes['lib/core/network/result.dart'] =
              CoreTemplateManifest.digest(oldResult);
          manifest['files'] = fileHashes;
          manifestFile.writeAsStringSync(jsonEncode(manifest));

          storageFile.writeAsStringSync(
            '${storageFile.readAsStringSync()}\n// local customization\n',
          );

          final console = _QuietConsole();
          final cmd = UpgradeCommand.parser().parse([
            '--path',
            tempDir.path,
            '--state',
            'riverpod',
            '--upgrade-core',
            '--no-interactive',
            '--json',
          ]);
          final code = await UpgradeCommand(console).run(cmd);
          expect(code, ExitCode.success.code);

          final payload =
              jsonDecode(console.lines.single) as Map<String, dynamic>;
          final core = payload['coreUpgrade'] as Map<String, dynamic>;
          expect(
            core['created'],
            contains('lib/core/services/error_reporter.dart'),
          );
          expect(core['updated'], contains('lib/core/network/result.dart'));
          expect(
            core['skippedModified'],
            contains('lib/core/services/secure_storage_service.dart'),
          );
          expect(errorReporterFile.existsSync(), isTrue);
          expect(
            resultFile.readAsStringSync(),
            contains('sealed class Result<T>'),
          );
          expect(
            storageFile.readAsStringSync(),
            contains('// local customization'),
          );
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      '--upgrade-core adds missing flutter_secure_storage on legacy apps and stays idempotent',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_up_leg_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('''
name: legacy_up_app
version: 1.0.0+1
environment:
  sdk: ">=3.10.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
  shared_preferences: ^2.3.2
''');
          final c1 = _QuietConsole();
          final cmd1 = UpgradeCommand.parser().parse([
            '--path',
            tempDir.path,
            '--state',
            'riverpod',
            '--upgrade-core',
            '--no-interactive',
            '--json',
          ]);
          final code1 = await UpgradeCommand(c1).run(cmd1);
          expect(code1, ExitCode.success.code);
          final json1 = jsonDecode(c1.lines.single) as Map<String, dynamic>;
          final core1 = json1['coreUpgrade'] as Map<String, dynamic>;
          expect(core1['pubspecUpdated'], isTrue);
          expect(
            File(
              '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
            ).readAsStringSync(),
            contains('flutter_secure_storage: ^10.0.0'),
          );

          // Second immediate --upgrade-core should report zero updated/created files.
          final c2 = _QuietConsole();
          final code2 = await UpgradeCommand(c2).run(
            UpgradeCommand.parser().parse([
              '--path',
              tempDir.path,
              '--state',
              'riverpod',
              '--upgrade-core',
              '--no-interactive',
              '--json',
            ]),
          );
          expect(code2, ExitCode.success.code);
          final json2 = jsonDecode(c2.lines.single) as Map<String, dynamic>;
          final core2 = json2['coreUpgrade'] as Map<String, dynamic>;
          expect(core2['created'], isEmpty);
          expect(core2['updated'], isEmpty);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
