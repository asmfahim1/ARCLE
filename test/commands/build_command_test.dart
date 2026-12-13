import 'dart:io';

import 'package:arcle/src/commands/build_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:arcle/src/utils/process_runner.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _BufferConsole extends Console {
  _BufferConsole() : super(enableColor: false, hasTerminal: false);
  @override
  void line(String message) {}
  @override
  void error(String message) {}
}

class _FakeProcessRunner implements ProcessRunner {
  final recorded = <List<String>>[];

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) async {
    recorded.add([executable, ...arguments]);
    return ProcessResult(0, 0, '', '');
  }

  @override
  Future<ProcessResult> runWithStdin(
    String executable,
    List<String> arguments, {
    required String stdinInput,
    String? workingDirectory,
    bool runInShell = false,
  }) async {
    return ProcessResult(0, 0, '', '');
  }

  @override
  Future<Process> start(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) {
    throw UnimplementedError();
  }
}

void main() {
  group('BuildCommand', () {
    test('parser has apk subcommand', () {
      final parser = BuildCommand.parser();
      expect(parser.commands.containsKey('apk'), isTrue);
    });

    test('apk subcommand has release flag', () {
      final results = BuildCommand.parser().parse(['apk', '--release']);
      expect(results.command!['release'], isTrue);
    });

    test('apk subcommand has debug flag', () {
      final results = BuildCommand.parser().parse(['apk', '--debug']);
      expect(results.command!['debug'], isTrue);
    });

    test('apk subcommand defaults to no mode flags', () {
      final results = BuildCommand.parser().parse(['apk']);
      expect(results.command!['release'], isFalse);
      expect(results.command!['debug'], isFalse);
    });

    test('apk subcommand has interactive flag defaulting to true', () {
      final results = BuildCommand.parser().parse(['apk']);
      expect(results.command!['interactive'], isTrue);
    });

    test('apk subcommand has path option with default value', () {
      final results = BuildCommand.parser().parse(['apk']);
      expect(results.command!['path'], isNotNull);
    });

    test('parser has help flag', () {
      final parser = BuildCommand.parser();
      expect(parser.options.containsKey('help'), isTrue);
    });

    test('supports appbundle target without mutating pubspec.yaml', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_build_');
      try {
        final pubspec = File(
          '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
        );
        const originalPubspec = 'name: demo\nversion: 1.0.0+1\n';
        pubspec.writeAsStringSync(originalPubspec);
        File(
          '${tempDir.path}${Platform.pathSeparator}.env',
        ).writeAsStringSync('FLAVOR=stag\n');

        final runner = _FakeProcessRunner();
        final cmd = BuildCommand.parser().parse([
          'appbundle',
          '--release',
          '--env',
          'prod',
          '--version-name',
          '2.0.0',
          '--version-code',
          '42',
          '--path',
          tempDir.path,
          '--no-interactive',
        ]);
        final code = await BuildCommand(
          _BufferConsole(),
          processRunner: runner,
        ).run(cmd);

        expect(code, ExitCode.success.code);
        expect(pubspec.readAsStringSync(), equals(originalPubspec));
        final args = runner.recorded.single;
        expect(args, contains('appbundle'));
        expect(args, contains('--build-name=2.0.0'));
        expect(args, contains('--build-number=42'));
        final envFileIdx = args.indexOf('--dart-define-from-file=.env');
        final flavorIdx = args.indexOf('--dart-define=FLAVOR=prod');
        expect(envFileIdx, greaterThan(-1));
        expect(flavorIdx, greaterThan(envFileIdx));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
