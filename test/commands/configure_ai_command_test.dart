import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/configure_ai_command.dart';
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
  group('ConfigureAiCommand', () {
    test('fails cleanly with JSON when pubspec.yaml is missing', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_cfgai_empty_');
      try {
        final console = _BufferConsole();
        final code = await ConfigureAiCommand(console).run(
          ConfigureAiCommand.parser().parse(['--path', tempDir.path, '--json']),
        );
        expect(code, ExitCode.usage.code);
        final json = jsonDecode(console.lines.single) as Map<String, dynamic>;
        expect(json['ok'], isFalse);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('configures targeted agent files non-interactively with --json', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_cfgai_');
      try {
        File(
          '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
        ).writeAsStringSync('name: agentic_app\nversion: 1.0.0+1\n');
        File(
          '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
        ).writeAsStringSync('state: bloc\nnetwork: dio\n');

        final console = _BufferConsole();
        final code = await ConfigureAiCommand(console).run(
          ConfigureAiCommand.parser().parse([
            '--path',
            tempDir.path,
            '--agent',
            'claude',
            '--no-interactive',
            '--json',
          ]),
        );
        expect(code, ExitCode.success.code);
        final payload =
            jsonDecode(console.lines.single) as Map<String, dynamic>;
        expect(payload['ok'], isTrue);
        expect(payload['agent'], 'claude');
        expect(
          File(
            '${tempDir.path}${Platform.pathSeparator}.claude${Platform.pathSeparator}CLAUDE.md',
          ).existsSync(),
          isTrue,
        );
        expect(
          File(
            '${tempDir.path}${Platform.pathSeparator}.ai${Platform.pathSeparator}settings.yaml',
          ).existsSync(),
          isTrue,
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
