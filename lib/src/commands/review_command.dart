import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../ui/cli_ui.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/process_runner.dart';
import '../utils/report_writer.dart';

class ReviewCommand {
  ReviewCommand(this.console, {ProcessRunner? processRunner})
    : _processRunner = processRunner ?? const SystemProcessRunner();

  final Console console;
  final ProcessRunner _processRunner;

  static ArgParser parser() {
    final p = ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addFlag('skip-analyze', help: 'Skip dart analyze', negatable: false)
      ..addFlag('skip-format', help: 'Skip dart format check', negatable: false)
      ..addFlag(
        'skip-missing-tests',
        help: 'Skip missing-tests scan',
        negatable: false,
      )
      ..addFlag(
        'test',
        help: 'Compatibility flag; tests run by default',
        negatable: false,
      )
      ..addFlag(
        'skip-test',
        help: 'Skip flutter test and coverage',
        negatable: false,
      )
      ..addFlag(
        'coverage',
        help: 'Compatibility flag; coverage runs by default',
        negatable: false,
      )
      ..addFlag(
        'ai',
        help: 'Compatibility flag; AI review runs by default',
        negatable: false,
      )
      ..addFlag('skip-ai', help: 'Skip AI-assisted review', negatable: false)
      ..addFlag(
        'staged',
        help:
            'Diff only staged changes (git diff --staged); default: all uncommitted',
        negatable: false,
      )
      ..addOption(
        'path',
        abbr: 'p',
        help: 'Project directory',
        defaultsTo: Directory.current.path,
      );
    return CliOptions.addOutputFlags(p);
  }

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final ui = CliUi(console);

    if (cmd['help'] == true) {
      console.line(_usage());
      return ExitCode.success.code;
    }

    final targetDir = Directory(cmd['path'] as String);
    final staged = cmd['staged'] as bool;
    // A plain `arcle review` runs the complete review workflow. The flags are
    // retained as compatibility options; skip-* flags remain available to
    // reduce the workflow when needed.

    if (!targetDir.existsSync()) {
      final msg = 'Directory not found: ${targetDir.path}';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.usage.code;
    }

    ui.section('Pre-Commit Review');
    ui.step('PATH    ', targetDir.path);
    ui.raw('');

    var passed = 0;
    var failed = 0;
    var warnings = 0;
    final report = <String>[];

    // ── dart analyze ─────────────────────────────────────────────────────────
    if (cmd['skip-analyze'] != true) {
      final ok = await _runCheck(ui, 'ANALYZE ', 'dart', const [
        'analyze',
      ], targetDir);
      ok ? passed++ : failed++;
      report.add('Analyze: ${ok ? 'passed' : 'failed'}');
    }

    // ── dart format ──────────────────────────────────────────────────────────
    if (cmd['skip-format'] != true) {
      final ok = await _runCheck(ui, 'FORMAT  ', 'dart', const [
        'format',
        '--output=none',
        '--set-exit-if-changed',
        '.',
      ], targetDir);
      ok ? passed++ : failed++;
      report.add('Format check: ${ok ? 'passed' : 'failed'}');
    }

    // ── missing-tests scan ───────────────────────────────────────────────────
    if (cmd['skip-missing-tests'] != true) {
      final w = await _runMissingTestsScan(ui, targetDir, staged: staged);
      warnings += w;
      if (w == 0) passed++;
      report.add('Missing-tests scan: ${w == 0 ? 'passed' : '$w warning(s)'}');
    }

    // ── flutter test ─────────────────────────────────────────────────────────
    if (cmd['skip-test'] != true) {
      const testArgs = ['test', '--coverage'];
      final ok = await _runCheck(
        ui,
        'COVERAGE',
        'flutter',
        testArgs,
        targetDir,
      );
      ok ? passed++ : failed++;
      report.add('Tests with coverage: ${ok ? 'passed' : 'failed'}');
      if (ok) _reportCoverage(ui, targetDir);
    }

    // ── AI review ────────────────────────────────────────────────────────────
    if (cmd['skip-ai'] != true) {
      final aiStatus = await _runAiReview(ui, targetDir, staged: staged);
      report.add('AI review: $aiStatus');
    }

    // ── summary ──────────────────────────────────────────────────────────────
    ui.raw('');
    ui.raw('  ─────────────────────────────────────────────────');
    final parts = <String>[];
    if (passed > 0) parts.add('$passed passed');
    if (failed > 0) parts.add('$failed failed');
    if (warnings > 0) parts.add('$warnings warning(s)');
    ui.raw('  ${parts.join(', ')}');
    ui.raw('');

    if (failed > 0) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': false,
          'command': 'review',
          'path': targetDir.path,
          'passed': passed,
          'failed': failed,
          'warnings': warnings,
          'checks': report,
        });
      } else {
        ui.error('Review failed — fix issues before committing.');
      }
      return ExitCode.software.code;
    }
    if (warnings > 0) {
      ui.warn('Review passed with warnings. Consider adding missing tests.');
    } else {
      ui.success('Review passed. Ready to commit.');
    }
    ReportWriter.write(targetDir, 'review', [
      'Path: `${targetDir.path}`',
      'Mode: ${staged ? 'staged changes only' : 'all uncommitted changes'}',
      ...report,
      'Summary: ${parts.join(', ')}',
    ]);
    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'review',
        'path': targetDir.path,
        'passed': passed,
        'failed': failed,
        'warnings': warnings,
        'checks': report,
        'reportFile': 'docs/${ReportWriter.filenameFor('review')}',
      });
    } else {
      ui.success('Report saved to docs/${ReportWriter.filenameFor('review')}');
    }
    return ExitCode.success.code;
  }

  Future<bool> _runCheck(
    CliUi ui,
    String label,
    String executable,
    List<String> args,
    Directory dir,
  ) async {
    ui.step(label, '$executable ${args.join(' ')}');
    try {
      final result = await _processRunner.run(
        executable,
        args,
        workingDirectory: dir.path,
        runInShell: true,
      );
      if (result.exitCode != 0) {
        final out = result.stdout.toString().trim();
        final err = result.stderr.toString().trim();
        if (out.isNotEmpty) ui.raw(out);
        if (err.isNotEmpty) ui.raw(err);
        ui.error('$executable ${args.first} failed.');
        return false;
      }
      ui.success('$executable ${args.first} passed.');
      return true;
    } catch (e) {
      ui.error('Could not run $executable: $e');
      return false;
    }
  }

  Future<int> _runMissingTestsScan(
    CliUi ui,
    Directory dir, {
    required bool staged,
  }) async {
    ui.step(
      'TESTS   ',
      'Scanning changed files for missing test counterparts...',
    );

    final gitChangedFiles = await _getChangedDartFiles(dir, staged: staged);
    final List<String> candidateFiles;
    if (gitChangedFiles == null) {
      ui.info(
        'Not a git repository — scanning custom feature and lib/ modules.',
      );
      candidateFiles = _collectNonGitCandidateFiles(dir);
    } else {
      candidateFiles = gitChangedFiles;
    }

    if (candidateFiles.isEmpty) {
      ui.success('No changed lib/ files to check.');
      return 0;
    }

    final missing = <String>[];
    for (final relPath in candidateFiles) {
      if (_isExcludedFromTestScan(relPath)) continue;
      final testPath = _toTestPath(relPath);
      if (testPath == null) continue;
      final testFile = File(
        '${dir.path}${Platform.pathSeparator}'
        '${testPath.replaceAll('/', Platform.pathSeparator)}',
      );
      if (!testFile.existsSync()) missing.add(relPath);
    }

    if (missing.isEmpty) {
      ui.success(
        gitChangedFiles == null
            ? 'All scanned modules have test counterparts.'
            : 'All changed files have test counterparts.',
      );
      return 0;
    }

    ui.warn(
      '${missing.length} ${gitChangedFiles == null ? 'lib/' : 'changed'} file(s) have no test counterpart:',
    );
    for (final f in missing) {
      ui.raw('    └ $f');
    }
    return missing.length;
  }

  List<String> _collectNonGitCandidateFiles(Directory dir) {
    final libDir = Directory('${dir.path}${Platform.pathSeparator}lib');
    if (!libDir.existsSync()) return const [];
    final baseNormalized = dir.absolute.path.replaceAll('\\', '/');
    final files = <String>[];
    for (final entity in libDir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final full = entity.absolute.path.replaceAll('\\', '/');
      if (!full.startsWith('$baseNormalized/')) continue;
      final rel = full.substring(baseNormalized.length + 1);
      if (rel.startsWith('lib/core/') ||
          rel.startsWith('lib/app/') ||
          rel.startsWith('lib/features/auth/') ||
          rel.startsWith('lib/features/users/') ||
          rel.startsWith('lib/features/demo/') ||
          rel.startsWith('lib/features/settings/')) {
        continue;
      }
      files.add(rel);
    }
    return files..sort();
  }

  bool _isExcludedFromTestScan(String relPath) {
    if (relPath.endsWith('.g.dart') ||
        relPath.endsWith('.freezed.dart') ||
        relPath.endsWith('.config.dart')) {
      return true;
    }
    if (relPath == 'lib/main.dart' ||
        relPath == 'lib/bootstrap.dart' ||
        relPath == 'lib/core/utils/endpoints.dart') {
      return true;
    }
    if (relPath.startsWith('lib/core/di/') ||
        relPath.startsWith('lib/core/route_handler/') ||
        relPath.startsWith('lib/core/localization/')) {
      return true;
    }
    if (relPath.contains('/domain/entity/') ||
        relPath.contains('/domain/entities/') ||
        relPath.contains('/domain/repository/') ||
        relPath.contains('/domain/repositories/') ||
        relPath.endsWith('_event.dart') ||
        relPath.endsWith('_state.dart') ||
        relPath.endsWith('_binding.dart')) {
      return true;
    }
    return false;
  }

  Future<List<String>?> _getChangedDartFiles(
    Directory dir, {
    required bool staged,
  }) async {
    try {
      if (staged) {
        final result = await _processRunner.run(
          'git',
          const ['diff', '--staged', '--name-only'],
          workingDirectory: dir.path,
          runInShell: true,
        );
        if (result.exitCode != 0) return null;
        return result.stdout
            .toString()
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.startsWith('lib/') && l.endsWith('.dart'))
            .toList();
      }

      final trackedResult = await _processRunner.run(
        'git',
        const ['diff', 'HEAD', '--name-only'],
        workingDirectory: dir.path,
        runInShell: true,
      );
      if (trackedResult.exitCode != 0) return null;

      final untrackedResult = await _processRunner.run(
        'git',
        const ['ls-files', '--others', '--exclude-standard', 'lib/'],
        workingDirectory: dir.path,
        runInShell: true,
      );

      final files = <String>{};
      for (final raw in [
        ...trackedResult.stdout.toString().split('\n'),
        if (untrackedResult.exitCode == 0)
          ...untrackedResult.stdout.toString().split('\n'),
      ]) {
        final path = raw.trim().replaceAll('\\', '/');
        if (path.startsWith('lib/') && path.endsWith('.dart')) {
          files.add(path);
        }
      }
      return files.toList()..sort();
    } catch (_) {
      return null;
    }
  }

  String? _toTestPath(String libPath) {
    if (!libPath.startsWith('lib/')) return null;
    final withoutLib = libPath.substring('lib/'.length);
    final withoutExt = withoutLib.endsWith('.dart')
        ? withoutLib.substring(0, withoutLib.length - 5)
        : withoutLib;
    return 'test/${withoutExt}_test.dart';
  }

  void _reportCoverage(CliUi ui, Directory dir) {
    final lcov = File(
      '${dir.path}${Platform.pathSeparator}'
      'coverage${Platform.pathSeparator}lcov.info',
    );
    if (!lcov.existsSync()) return;
    try {
      final lines = lcov.readAsLinesSync();
      var found = 0;
      var hit = 0;
      for (final line in lines) {
        if (line.startsWith('LF:')) found += int.parse(line.substring(3));
        if (line.startsWith('LH:')) hit += int.parse(line.substring(3));
      }
      if (found == 0) return;
      final pct = ((hit / found) * 100).toStringAsFixed(1);
      ui.info('Coverage: $pct% ($hit/$found lines)');
    } catch (_) {}
  }

  Future<String> _runAiReview(
    CliUi ui,
    Directory dir, {
    required bool staged,
  }) async {
    ui.step('AI      ', 'Running AI-assisted review...');

    final agent = _detectAgent(dir);
    if (agent == null) {
      ui.warn('No AI agent configured. Run arcle configure-ai first.');
      return 'skipped (no agent configured)';
    }

    final diff = await _getDiff(dir, staged: staged);
    if (diff == null || diff.trim().isEmpty) {
      ui.warn('No diff found — nothing to review.');
      return 'skipped (no diff)';
    }

    const prompt =
        'You are a senior Flutter developer. Review the following code diff '
        'for this Clean Architecture Flutter project. Check for: bugs, logic '
        'errors, missing error handling, architecture violations, naming '
        'inconsistencies, and test coverage gaps. Be concise and actionable.'
        '\n\nDiff:\n\n';

    final args = switch (agent) {
      'codex' => const ['exec', '-'],
      'gemini' => const ['-p', 'Review the diff provided via stdin.'],
      _ => const ['-p', 'Review the diff provided via stdin.'],
    };

    try {
      final result = await _processRunner.runWithStdin(
        agent,
        args,
        stdinInput: '$prompt$diff',
        workingDirectory: dir.path,
        runInShell: Platform.isWindows,
      );
      if (result.exitCode == 0) {
        final output = result.stdout.toString().trim();
        if (output.isNotEmpty) {
          console.line('');
          console.line(
            '  ── AI Review ($agent) ──────────────────────────────',
          );
          for (final line in output.split('\n')) {
            console.line('  $line');
          }
          console.line('');
        }
        return 'passed ($agent)';
      } else {
        ui.warn(
          '$agent returned non-zero exit — check that it is installed and authenticated.',
        );
        return 'failed ($agent exit ${result.exitCode})';
      }
    } catch (_) {
      ui.warn(
        'Could not run $agent — make sure it is installed and on your PATH.',
      );
      return 'skipped ($agent unavailable)';
    }
  }

  String? _detectAgent(Directory dir) {
    final settingsFile = File(
      '${dir.path}${Platform.pathSeparator}.ai${Platform.pathSeparator}settings.yaml',
    );
    if (settingsFile.existsSync()) {
      final match = RegExp(
        r'^\s*active_agent\s*:\s*(claude|codex|gemini)\b',
        multiLine: true,
      ).firstMatch(settingsFile.readAsStringSync());
      if (match != null) {
        return match.group(1);
      }
    }

    const candidates = {
      '.claude': 'claude',
      '.codex': 'codex',
      '.gemini': 'gemini',
    };
    for (final entry in candidates.entries) {
      final agentDir = Directory(
        '${dir.path}${Platform.pathSeparator}${entry.key}',
      );
      if (agentDir.existsSync()) return entry.value;
    }
    return null;
  }

  Future<String?> _getDiff(Directory dir, {required bool staged}) async {
    try {
      final args = staged ? const ['diff', '--staged'] : const ['diff', 'HEAD'];
      final result = await _processRunner.run(
        'git',
        args,
        workingDirectory: dir.path,
        runInShell: true,
      );
      if (result.exitCode != 0) return null;
      final diff = result.stdout.toString();
      if (diff.length > 8000) {
        return '${diff.substring(0, 8000)}\n...(truncated)';
      }
      return diff;
    } catch (_) {
      return null;
    }
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle review  [options]',
      '  arcle audit   [options]',
      '  arcle -r      [options]',
      '',
      'Pre-commit quality gate: analyze, format, missing-tests scan.',
      'Runs analyze, format, missing-tests, coverage, and AI review by default.',
      '',
      'Options:',
      parser().usage,
      '',
      'Examples:',
      '  arcle review                  # full review + coverage + AI review',
      '  arcle review --ai --staged    # review only staged changes',
      '  arcle -r                      # shortcut',
    ].join('\n');
  }
}
