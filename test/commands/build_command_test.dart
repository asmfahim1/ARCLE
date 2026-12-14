import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/build_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:arcle/src/utils/process_runner.dart';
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

    test('ipa target returns unavailable error when not on macOS', () async {
      final console = _BufferConsole();
      final cmd = BuildCommand.parser().parse([
        'ipa',
        '--release',
        '--no-interactive',
        '--json',
      ]);
      final code = await BuildCommand(
        console,
        processRunner: _FakeProcessRunner(),
        isMacOSOverride: false,
      ).run(cmd);
      expect(code, ExitCode.unavailable.code);
      final json = jsonDecode(console.lines.single) as Map<String, dynamic>;
      expect(json['ok'], isFalse);
      expect(json['error'], contains('macOS'));
    });

    test(
      'ipa target runs flutter build ipa on macOS with JSON output',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_ipa_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}.env',
          ).writeAsStringSync('FLAVOR=prod\n');
          final console = _BufferConsole();
          final runner = _FakeProcessRunner();
          final cmd = BuildCommand.parser().parse([
            'ipa',
            '--release',
            '--env',
            'prod',
            '--export-options-plist',
            'ios/ExportOptions.plist',
            '--path',
            tempDir.path,
            '--no-interactive',
            '--json',
          ]);
          final code = await BuildCommand(
            console,
            processRunner: runner,
            isMacOSOverride: true,
          ).run(cmd);
          expect(code, ExitCode.success.code);
          final args = runner.recorded.single;
          expect(args, contains('ipa'));
          expect(args, contains('--release'));
          expect(
            args,
            contains('--export-options-plist=ios/ExportOptions.plist'),
          );
          final json = jsonDecode(console.lines.single) as Map<String, dynamic>;
          expect(json['ok'], isTrue);
          expect(json['target'], 'ipa');
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      'auto-detects native productFlavors and locates flavor APK output',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_bflavor_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('name: flavor_app\nversion: 1.2.0+5\n');
          final gradleKts = File(
            '${tempDir.path}${Platform.pathSeparator}android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle.kts',
          )..parent.createSync(recursive: true);
          gradleKts.writeAsStringSync('''
android {
    flavorDimensions += "default"
    productFlavors {
        create("stag") {
            dimension = "default"
        }
        create("prod") {
            dimension = "default"
        }
    }
}
''');
          final apk = File(
            '${tempDir.path}${Platform.pathSeparator}build${Platform.pathSeparator}app${Platform.pathSeparator}outputs${Platform.pathSeparator}flutter-apk${Platform.pathSeparator}app-stag-debug.apk',
          )..parent.createSync(recursive: true);
          apk.writeAsBytesSync([0, 1, 2]);

          final runner = _FakeProcessRunner();
          final cmd = BuildCommand.parser().parse([
            'apk',
            '--debug',
            '--env',
            'stag',
            '--path',
            tempDir.path,
            '--no-interactive',
            '--json',
          ]);
          final console = _BufferConsole();
          final code = await BuildCommand(
            console,
            processRunner: runner,
          ).run(cmd);

          expect(code, ExitCode.success.code);
          final args = runner.recorded.single;
          expect(args, contains('--flavor=stag'));
          expect(args, contains('--dart-define=FLAVOR=stag'));
          final json = jsonDecode(console.lines.single) as Map<String, dynamic>;
          final builds = json['builds'] as List<dynamic>;
          final path = (builds.first as Map<String, dynamic>)['path'] as String;
          expect(path, endsWith('flavor_app_stag_V1.2.0.apk'));
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
