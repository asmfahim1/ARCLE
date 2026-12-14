import 'dart:convert';

import 'package:arcle/src/cli.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:arcle/src/utils/version.dart';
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

  @override
  void write(String message) {}

  @override
  void flush() {}

  @override
  String? prompt(String message) => null;
}

void main() {
  group('Cli', () {
    test('--version prints version string and exits cleanly', () async {
      final console = _BufferConsole();
      final code = await Cli(console: console).run(['--version']);
      expect(code, ExitCode.success.code);
      expect(console.lines.join('\n'), contains('ARCLE CLI v$arcleVersion'));
    });

    test('-v prints version string and exits cleanly', () async {
      final console = _BufferConsole();
      final code = await Cli(console: console).run(['-v']);
      expect(code, ExitCode.success.code);
      expect(console.lines.join('\n'), contains('ARCLE CLI v$arcleVersion'));
    });

    test('--help prints usage and lists commands', () async {
      final console = _BufferConsole();
      final code = await Cli(console: console).run(['--help']);
      expect(code, ExitCode.success.code);
      final output = console.lines.join('\n');
      expect(output, contains('create <name>'));
      expect(output, contains('agent'));
      expect(output, contains('ai'));
      expect(output, contains('localization'));
      expect(output, contains('upgrade'));
    });

    test('unknown command returns usage exit code with suggestion', () async {
      final console = _BufferConsole();
      final code = await Cli(console: console).run(['verfy']);
      expect(code, ExitCode.usage.code);
      final allOutput = [...console.errors, ...console.lines].join('\n');
      expect(allOutput, contains('Unknown command: verfy'));
      expect(allOutput, contains('Did you mean:'));
      expect(allOutput, contains('verify'));
    });

    for (final subcommand in [
      ['agent', '--help'],
      ['ai', '--help'],
      ['localization', '--help'],
      ['l10n', '--help'],
      ['upgrade', '--help'],
      ['audit', '--help'],
    ]) {
      test('${subcommand.join(' ')} routes and succeeds', () async {
        final console = _BufferConsole();
        final code = await Cli(console: console).run(subcommand);
        expect(code, ExitCode.success.code);
        expect(console.lines.join('\n'), isNotEmpty);
      });
    }

    test('--version --json prints valid JSON payload', () async {
      final console = _BufferConsole();
      final code = await Cli(console: console).run(['--version', '--json']);
      expect(code, ExitCode.success.code);
      final parsed = jsonDecode(console.lines.single) as Map<String, dynamic>;
      expect(parsed['name'], 'arcle');
      expect(parsed['version'], arcleVersion);
    });

    test('resolves command aliases after leading global flags', () async {
      final console = _BufferConsole();
      final code = await Cli(
        console: console,
      ).run(['--quiet', 'l10n', '--help']);
      expect(code, ExitCode.success.code);
      expect(console.lines.join('\n'), contains('localization'));
    });
  });
}
