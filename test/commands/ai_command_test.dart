import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/ai_command.dart';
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
  group('AiCommand', () {
    test(
      'init, sync, validate, and doctor round-trip cleanly with --json',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_ai_cmd_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
          ).writeAsStringSync('state: bloc\nnetwork: dio\n');

          final initConsole = _BufferConsole();
          final initCode = await AiCommand(initConsole).run(
            AiCommand.parser().parse([
              'init',
              '--path',
              tempDir.path,
              '--json',
            ]),
          );
          expect(initCode, ExitCode.success.code);
          final initJson =
              jsonDecode(initConsole.lines.single) as Map<String, dynamic>;
          expect(initJson['ok'], isTrue);
          expect(initJson['state'], 'BLoC');

          final valConsole = _BufferConsole();
          final valCode = await AiCommand(valConsole).run(
            AiCommand.parser().parse([
              'validate',
              '--path',
              tempDir.path,
              '--json',
            ]),
          );
          expect(valCode, ExitCode.success.code);
          final valJson =
              jsonDecode(valConsole.lines.single) as Map<String, dynamic>;
          expect(valJson['ok'], isTrue);

          // Update arcle.yaml to riverpod and run sync.
          File(
            '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
          ).writeAsStringSync('state: riverpod\nnetwork: dio\n');
          final syncConsole = _BufferConsole();
          final syncCode = await AiCommand(syncConsole).run(
            AiCommand.parser().parse([
              'sync',
              '--path',
              tempDir.path,
              '--json',
            ]),
          );
          expect(syncCode, ExitCode.success.code);
          final settings = File(
            '${tempDir.path}${Platform.pathSeparator}.ai${Platform.pathSeparator}settings.yaml',
          ).readAsStringSync();
          expect(settings, contains('type: riverpod'));

          final docConsole = _BufferConsole();
          final docCode = await AiCommand(docConsole).run(
            AiCommand.parser().parse([
              'doctor',
              '--path',
              tempDir.path,
              '--json',
            ]),
          );
          expect(docCode, ExitCode.success.code);
          final docJson =
              jsonDecode(docConsole.lines.single) as Map<String, dynamic>;
          expect(docJson['ok'], isTrue);
          expect(docJson['issues'], 0);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
