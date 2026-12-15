import 'dart:io';

import 'package:arcle/src/commands/review_command.dart';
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

class _RecordedCall {
  _RecordedCall(this.executable, this.arguments, {this.stdinInput});
  final String executable;
  final List<String> arguments;
  final String? stdinInput;
}

class _FakeProcessRunner implements ProcessRunner {
  _FakeProcessRunner(this.handler);

  final ProcessResult Function(String executable, List<String> arguments)
  handler;
  final calls = <_RecordedCall>[];

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) async {
    calls.add(_RecordedCall(executable, arguments));
    return handler(executable, arguments);
  }

  @override
  Future<ProcessResult> runWithStdin(
    String executable,
    List<String> arguments, {
    required String stdinInput,
    String? workingDirectory,
    bool runInShell = false,
  }) async {
    calls.add(_RecordedCall(executable, arguments, stdinInput: stdinInput));
    return handler(executable, arguments);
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
  group('ReviewCommand', () {
    test('parser supports --staged and --skip-ai flags', () {
      final results = ReviewCommand.parser().parse([
        '--staged',
        '--skip-ai',
        '--skip-missing-tests',
      ]);
      expect(results['staged'], isTrue);
      expect(results['skip-ai'], isTrue);
      expect(results['skip-missing-tests'], isTrue);
    });

    test(
      'scans untracked files via git ls-files and respects active_agent via stdin',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_review_');
        try {
          Directory(
            '${tempDir.path}${Platform.pathSeparator}.ai',
          ).createSync(recursive: true);
          File(
            '${tempDir.path}${Platform.pathSeparator}.ai${Platform.pathSeparator}settings.yaml',
          ).writeAsStringSync('active_agent: claude\n');
          Directory(
            '${tempDir.path}${Platform.pathSeparator}lib',
          ).createSync(recursive: true);
          File(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}new_service.dart',
          ).writeAsStringSync('class NewService {}\n');

          final runner = _FakeProcessRunner((executable, args) {
            if (executable == 'git' && args.contains('ls-files')) {
              return ProcessResult(0, 0, 'lib/new_service.dart\n', '');
            }
            if (executable == 'git' && args.contains('diff')) {
              return ProcessResult(0, 0, 'diff --git a/x b/x\n+print(1);', '');
            }
            if (executable == 'claude') {
              return ProcessResult(0, 0, 'LGTM: Looks good.', '');
            }
            return ProcessResult(0, 0, '', '');
          });

          final console = _BufferConsole();
          final cmd = ReviewCommand.parser().parse([
            '--path',
            tempDir.path,
            '--skip-analyze',
            '--skip-format',
            '--skip-test',
          ]);
          final code = await ReviewCommand(
            console,
            processRunner: runner,
          ).run(cmd);

          expect(code, ExitCode.success.code);
          // Claude invoked via stdin rather than passing diff as CLI argument
          final claudeCall = runner.calls.firstWhere(
            (c) => c.executable == 'claude',
          );
          expect(
            claudeCall.arguments,
            equals(['-p', 'Review the diff provided via stdin.']),
          );
          expect(console.lines.join('\n'), contains('lib/new_service.dart'));
          expect(claudeCall.stdinInput, contains('+print(1);'));

          final report = File(
            '${tempDir.path}${Platform.pathSeparator}docs${Platform.pathSeparator}review_report.md',
          );
          expect(report.existsSync(), isTrue);
          expect(
            report.readAsStringSync(),
            contains('Missing-tests scan: 1 warning(s)'),
          );
          expect(report.readAsStringSync(), contains('AI review: passed'));
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      'excludes entity, repository interface, event, and state files from missing-test warnings',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_rev_excl_');
        try {
          final runner = _FakeProcessRunner((executable, args) {
            if (executable == 'git' && args.contains('ls-files')) {
              return ProcessResult(
                0,
                0,
                'lib/features/orders/domain/entity/orders_entity.dart\n'
                    'lib/features/orders/domain/repository/orders_repository.dart\n'
                    'lib/features/orders/presentation/bloc/orders_event.dart\n'
                    'lib/features/orders/presentation/bloc/orders_state.dart\n'
                    'lib/core/route_handler/app_router.dart\n',
                '',
              );
            }
            return ProcessResult(0, 0, '', '');
          });

          final console = _BufferConsole();
          final cmd = ReviewCommand.parser().parse([
            '--path',
            tempDir.path,
            '--skip-analyze',
            '--skip-format',
            '--skip-test',
            '--skip-ai',
            '--json',
          ]);
          final code = await ReviewCommand(
            console,
            processRunner: runner,
          ).run(cmd);

          expect(code, ExitCode.success.code);
          expect(console.lines.single, contains('"warnings":0'));
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      'scans custom feature files when project is not a git repository',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'arcle_rev_nongit_',
        );
        try {
          File(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}orders${Platform.pathSeparator}presentation${Platform.pathSeparator}bloc${Platform.pathSeparator}orders_bloc.dart',
            )
            ..parent.createSync(recursive: true)
            ..writeAsStringSync('class OrdersBloc {}\n');

          final runner = _FakeProcessRunner((executable, args) {
            if (executable == 'git') {
              return ProcessResult(0, 128, '', 'not a git repository');
            }
            return ProcessResult(0, 0, '', '');
          });

          final console = _BufferConsole();
          final cmd = ReviewCommand.parser().parse([
            '--path',
            tempDir.path,
            '--skip-analyze',
            '--skip-format',
            '--skip-test',
            '--skip-ai',
            '--json',
          ]);
          final code = await ReviewCommand(
            console,
            processRunner: runner,
          ).run(cmd);

          expect(code, ExitCode.success.code);
          expect(console.lines.single, contains('"warnings":1'));
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
