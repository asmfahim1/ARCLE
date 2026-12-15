import 'dart:io';

import 'package:arcle/src/commands/agent_command.dart';
import 'package:arcle/src/commands/configure_ai_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _QuietConsole extends Console {
  _QuietConsole() : super(enableColor: false, hasTerminal: false);
  @override
  void line(String message) {}
  @override
  void error(String message) {}
}

void main() {
  group('ConfigureAiCommand', () {
    test('parser supports help flag', () {
      final parser = ConfigureAiCommand.parser();
      expect(parser.commands.containsKey('configure-ai'), isFalse);
      final results = parser.parse(['--help']);
      expect(results['help'], isTrue);
    });

    test('parser supports force and path options', () {
      final parser = ConfigureAiCommand.parser();
      final results = parser.parse(['--force', '--path', './test_project']);
      expect(results['force'], isTrue);
      expect(results['path'], './test_project');
    });
  });

  group('AgentCommand', () {
    test('parser supports all subcommands', () {
      final parser = AgentCommand.parser();
      expect(parser.commands.containsKey('add'), isTrue);
      expect(parser.commands.containsKey('remove'), isTrue);
      expect(parser.commands.containsKey('switch'), isTrue);
      expect(parser.commands.containsKey('list'), isTrue);
      expect(parser.commands.containsKey('validate'), isTrue);
    });

    test('add subcommand parses supported agents', () {
      final parser = AgentCommand.parser();
      final results = parser.parse(['add', 'codex']);
      expect(results.command?.name, 'add');
      expect(results.command?.rest.first, 'codex');
    });

    test(
      'add generates rich CLAUDE.md and validate catches missing .ai refs',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_agent_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('name: demo_app\n');
          File(
            '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
          ).writeAsStringSync('state: riverpod\n');

          final addCmd = AgentCommand.parser().parse([
            'add',
            'claude',
            '--path',
            tempDir.path,
          ]);
          final addCode = await AgentCommand(_QuietConsole()).run(addCmd);
          expect(addCode, ExitCode.success.code);

          final claudeMd = File(
            '${tempDir.path}${Platform.pathSeparator}.claude${Platform.pathSeparator}CLAUDE.md',
          ).readAsStringSync();
          expect(claudeMd, contains('demo_app'));
          expect(claudeMd, contains('Riverpod'));
          expect(claudeMd, contains('Clean Architecture Standards'));

          // Without .ai/ folder, validate must fail with software exit code.
          final valCmd = AgentCommand.parser().parse([
            'validate',
            '--path',
            tempDir.path,
          ]);
          final valCode = await AgentCommand(_QuietConsole()).run(valCmd);
          expect(valCode, ExitCode.software.code);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      'remove validates agent names and removes .custom-agent cleanly',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_agent_rem_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('name: demo_app\n');

          await AgentCommand(_QuietConsole()).run(
            AgentCommand.parser().parse([
              'add',
              'custom',
              '--path',
              tempDir.path,
            ]),
          );
          final customDir = Directory(
            '${tempDir.path}${Platform.pathSeparator}.custom-agent',
          );
          expect(customDir.existsSync(), isTrue);

          final badCode = await AgentCommand(_QuietConsole()).run(
            AgentCommand.parser().parse([
              'remove',
              '../outside',
              '--path',
              tempDir.path,
            ]),
          );
          expect(badCode, ExitCode.usage.code);

          final okCode = await AgentCommand(_QuietConsole()).run(
            AgentCommand.parser().parse([
              'remove',
              'custom',
              '--path',
              tempDir.path,
            ]),
          );
          expect(okCode, ExitCode.success.code);
          expect(customDir.existsSync(), isFalse);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
