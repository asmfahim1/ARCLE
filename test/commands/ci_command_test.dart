import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/ci_command.dart';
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
  group('CiCommand', () {
    test(
      'add, list, and non-interactive guarded remove work with --json',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_ci_cmd_');
        try {
          final addConsole = _BufferConsole();
          final addCode = await CiCommand(addConsole).run(
            CiCommand.parser().parse([
              'add',
              'github',
              '--path',
              tempDir.path,
              '--coverage',
              '--build',
              'apk',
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
              '${tempDir.path}${Platform.pathSeparator}.github${Platform.pathSeparator}workflows${Platform.pathSeparator}ci.yml',
            ).existsSync(),
            isTrue,
          );

          final listConsole = _BufferConsole();
          final listCode = await CiCommand(listConsole).run(
            CiCommand.parser().parse([
              'list',
              '--path',
              tempDir.path,
              '--json',
            ]),
          );
          expect(listCode, ExitCode.success.code);
          final listJson =
              jsonDecode(listConsole.lines.single) as Map<String, dynamic>;
          expect(listJson['ok'], isTrue);

          // Non-interactive remove without --force fails cleanly.
          final blockedConsole = _BufferConsole();
          final blockedCode = await CiCommand(blockedConsole).run(
            CiCommand.parser().parse([
              'remove',
              'github',
              '--path',
              tempDir.path,
              '--no-interactive',
              '--json',
            ]),
          );
          expect(blockedCode, ExitCode.usage.code);

          final remConsole = _BufferConsole();
          final remCode = await CiCommand(remConsole).run(
            CiCommand.parser().parse([
              'remove',
              'github',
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
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
