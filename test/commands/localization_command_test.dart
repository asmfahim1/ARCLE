import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/localization_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _BufferConsole extends Console {
  _BufferConsole() : super(enableColor: false, hasTerminal: false);
  final lines = <String>[];
  final errors = <String>[];

  @override
  void line(String message) => lines.add(message);

  @override
  void error(String message) => errors.add(message);
}

void main() {
  group('LocalizationCommand', () {
    test('add and guarded remove work cleanly with --json', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_l10n_cmd_');
      try {
        File(
          '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
        ).writeAsStringSync(
          'name: l10n_app\nversion: 1.0.0+1\ndependencies:\n  flutter:\n    sdk: flutter\nflutter:\n  uses-material-design: true\n',
        );
        File(
          '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
        ).writeAsStringSync('state: getx\nnetwork: dio\n');

        final addConsole = _BufferConsole();
        final addCode = await LocalizationCommand(addConsole).run(
          LocalizationCommand.parser().parse([
            'add',
            '--path',
            tempDir.path,
            '--json',
          ]),
        );
        expect(addCode, ExitCode.success.code);
        final addJson =
            jsonDecode(addConsole.lines.single) as Map<String, dynamic>;
        expect(addJson['ok'], isTrue);
        expect(addJson['created'], isTrue);
        expect(
          File(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}localization${Platform.pathSeparator}getx_localization.dart',
          ).existsSync(),
          isTrue,
        );

        final blockedConsole = _BufferConsole();
        final blockedCode = await LocalizationCommand(blockedConsole).run(
          LocalizationCommand.parser().parse([
            'remove',
            '--path',
            tempDir.path,
            '--no-interactive',
            '--json',
          ]),
        );
        expect(blockedCode, ExitCode.usage.code);

        final remConsole = _BufferConsole();
        final remCode = await LocalizationCommand(remConsole).run(
          LocalizationCommand.parser().parse([
            'remove',
            '--path',
            tempDir.path,
            '--force',
            '--json',
          ]),
        );
        expect(remCode, ExitCode.success.code);
        final remJson =
            jsonDecode(remConsole.lines.single) as Map<String, dynamic>;
        expect(remJson['removed'], isTrue);
        expect(
          Directory(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}localization',
          ).existsSync(),
          isFalse,
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
