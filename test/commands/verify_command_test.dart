import 'dart:io';

import 'package:arcle/src/commands/verify_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:arcle/src/utils/process_runner.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _BufferConsole extends Console {
  _BufferConsole() : super(enableColor: false, hasTerminal: false);
  final lines = <String>[];
  @override
  void line(String message) => lines.add(message);
  @override
  void error(String message) => lines.add(message);
}

class _FakeProcessRunner implements ProcessRunner {
  final recordedArgs = <List<String>>[];

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) async {
    recordedArgs.add([executable, ...arguments]);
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
  group('VerifyCommand', () {
    test('parser supports skip flags', () {
      final results = VerifyCommand.parser().parse([
        '--skip-analyze',
        '--skip-test',
        '--skip-codegen',
        '--include-boilerplate-tests',
      ]);
      expect(results['skip-analyze'], isTrue);
      expect(results['skip-test'], isTrue);
      expect(results['skip-codegen'], isTrue);
      expect(results['include-boilerplate-tests'], isTrue);
    });

    test('parser supports state option', () {
      final results = VerifyCommand.parser().parse(['--state', 'riverpod']);
      expect(results['state'], 'riverpod');
    });

    test('parser defaults interactive to true', () {
      final results = VerifyCommand.parser().parse([]);
      expect(results['interactive'], isTrue);
    });

    test('without --full skips 16KB/feature/asset/l10n checks', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_verify_');
      try {
        File(
          '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
        ).writeAsStringSync('state: bloc\nnetwork: dio\n');

        final runner = _FakeProcessRunner();
        final console = _BufferConsole();
        final cmd = VerifyCommand.parser().parse([
          '--path',
          tempDir.path,
          '--no-interactive',
        ]);
        final code = await VerifyCommand(
          console,
          processRunner: runner,
        ).run(cmd);

        expect(code, ExitCode.success.code);
        expect(
          runner.recordedArgs.any((args) => args.contains('apk')),
          isFalse,
        );
        expect(
          runner.recordedArgs.any((args) => args.contains('--force-jit')),
          isTrue,
        );
        final report = File(
          '${tempDir.path}${Platform.pathSeparator}docs${Platform.pathSeparator}verify_report.md',
        );
        expect(report.existsSync(), isTrue);
        expect(report.readAsStringSync(), contains('Code generation: passed'));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      '--check-features and --check-l10n handle built-in demo/settings cleanly',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_verify_fn_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
          ).writeAsStringSync('state: riverpod\n');
          Directory(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}demo',
          ).createSync(recursive: true);
          Directory(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}settings',
          ).createSync(recursive: true);
          Directory(
            '${tempDir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}langs',
          ).createSync(recursive: true);
          File(
            '${tempDir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}langs${Platform.pathSeparator}en.json',
          ).writeAsStringSync('{"login_title":"Login","settings":"Settings"}');

          final runner = _FakeProcessRunner();
          final cmd = VerifyCommand.parser().parse([
            '--path',
            tempDir.path,
            '--skip-analyze',
            '--skip-test',
            '--check-features',
            '--check-l10n',
            '--no-interactive',
          ]);
          final code = await VerifyCommand(
            _BufferConsole(),
            processRunner: runner,
          ).run(cmd);
          expect(code, ExitCode.success.code);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
