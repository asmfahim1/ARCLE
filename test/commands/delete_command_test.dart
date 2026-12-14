import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/delete_command.dart';
import 'package:arcle/src/generators/feature_generator.dart';
import 'package:arcle/src/state_management.dart';
import 'package:arcle/src/templates/core/constants_templates.dart';
import 'package:arcle/src/templates/core/di_templates.dart';
import 'package:arcle/src/templates/core/localization_templates.dart';
import 'package:arcle/src/templates/core/route_templates.dart';
import 'package:arcle/src/ui/cli_ui.dart';
import 'package:arcle/src/utils/arcle_config.dart';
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

  @override
  void write(String message) {}
}

class _NoOpProcessRunner implements ProcessRunner {
  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) async {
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

void _seedProject(Directory dir, StateManagement state) {
  String p(String rel) =>
      '${dir.path}${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}';

  File(p('pubspec.yaml'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('name: test_app\nversion: 1.0.0+1\n');
  File(p(ArcleConfig.filename)).writeAsStringSync(
    ArcleConfig(state: state, createdAt: DateTime(2026)).toYaml(),
  );
  File(p('lib/core/route_handler/app_routes.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(RouteTemplates.routes());
  File(
    p('lib/core/route_handler/app_router.dart'),
  ).writeAsStringSync(RouteTemplates.router(state));
  File(p('lib/core/utils/endpoints.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(ConstantsTemplates.apiEndpoints());

  if (state == StateManagement.bloc) {
    File(p('lib/core/di/bloc_providers.dart'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('''
import 'package:flutter_bloc/flutter_bloc.dart';
// arcle:feature_imports

class AppBlocProviders {
  static List<BlocProvider> get providers => [
    // arcle:feature_providers
  ];
}
''');
  } else if (state == StateManagement.riverpod) {
    File(p('lib/core/di/providers.dart'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(DiTemplates.riverpodProviders());
  }

  if (state == StateManagement.getx) {
    File(p('lib/core/localization/getx_localization.dart'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(LocalizationTemplates.getxLocalization());
  } else {
    File(p('assets/langs/en.json'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{"settings":"Settings"}');
  }
}

void main() {
  group('DeleteCommand feature rollback', () {
    for (final state in StateManagement.values) {
      test(
        'removes scaffolded ${state.label} feature, tests, routes, DI, endpoints, and l10n',
        () async {
          final tempDir = Directory.systemTemp.createTempSync(
            'arcle_del_${state.label}_',
          );
          try {
            _seedProject(tempDir, state);
            final ui = CliUi(_BufferConsole());
            FeatureGenerator(
              ui: ui,
              state: state,
              force: true,
              processRunner: _NoOpProcessRunner(),
            ).createFeature(tempDir, 'orders');

            final libFeature = Directory(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}orders',
            );
            final testFeature = Directory(
              '${tempDir.path}${Platform.pathSeparator}test${Platform.pathSeparator}features${Platform.pathSeparator}orders',
            );
            expect(libFeature.existsSync(), isTrue);
            expect(testFeature.existsSync(), isTrue);

            // 1. Dry run leaves files intact and emits valid JSON.
            final dryConsole = _BufferConsole();
            final dryCmd = DeleteCommand.parser().parse([
              'feature',
              'orders',
              '--path',
              tempDir.path,
              '--dry-run',
              '--json',
            ]);
            final dryCode = await DeleteCommand(
              dryConsole,
              processRunner: _NoOpProcessRunner(),
            ).run(dryCmd);
            expect(dryCode, ExitCode.success.code);
            final dryPayload =
                jsonDecode(dryConsole.lines.single) as Map<String, dynamic>;
            expect(dryPayload['dryRun'], isTrue);
            expect(libFeature.existsSync(), isTrue);

            // 2. Real deletion with --force --no-interactive --json removes everything cleanly.
            final console = _BufferConsole();
            final cmd = DeleteCommand.parser().parse([
              'feature',
              'orders',
              '--path',
              tempDir.path,
              '--force',
              '--no-interactive',
              '--json',
            ]);
            final code = await DeleteCommand(
              console,
              processRunner: _NoOpProcessRunner(),
            ).run(cmd);
            expect(code, ExitCode.success.code);
            final payload =
                jsonDecode(console.lines.single) as Map<String, dynamic>;
            expect(payload['ok'], isTrue);
            expect(payload['deleted'], isTrue);

            expect(libFeature.existsSync(), isFalse);
            expect(testFeature.existsSync(), isFalse);

            final routes = File(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_routes.dart',
            ).readAsStringSync();
            expect(routes, isNot(contains('orders')));

            final router = File(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_router.dart',
            ).readAsStringSync();
            expect(router, isNot(contains('OrdersScreen')));

            final endpoints = File(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}utils${Platform.pathSeparator}endpoints.dart',
            ).readAsStringSync();
            expect(endpoints, isNot(contains('ordersList')));

            if (state == StateManagement.bloc) {
              final blocDi = File(
                '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}di${Platform.pathSeparator}bloc_providers.dart',
              ).readAsStringSync();
              expect(blocDi, isNot(contains('OrdersBloc')));
            } else if (state == StateManagement.riverpod) {
              final riverpodDi = File(
                '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}di${Platform.pathSeparator}providers.dart',
              ).readAsStringSync();
              expect(riverpodDi, isNot(contains('orders_providers.dart')));
            }

            if (state == StateManagement.getx) {
              final getxL10n = File(
                '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}localization${Platform.pathSeparator}getx_localization.dart',
              ).readAsStringSync();
              expect(getxL10n, isNot(contains('orders_title')));
            } else {
              final enJson = File(
                '${tempDir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}langs${Platform.pathSeparator}en.json',
              ).readAsStringSync();
              expect(enJson, isNot(contains('orders_title')));
            }
          } finally {
            tempDir.deleteSync(recursive: true);
          }
        },
      );
    }

    test('blocks deleting built-in demo or settings modules', () async {
      final console = _BufferConsole();
      final cmd = DeleteCommand.parser().parse([
        'feature',
        'demo',
        '--force',
        '--no-interactive',
        '--json',
      ]);
      final code = await DeleteCommand(
        console,
        processRunner: _NoOpProcessRunner(),
      ).run(cmd);
      expect(code, ExitCode.usage.code);
      expect(console.lines.single, contains('Cannot delete built-in'));
    });

    test('requires --force when running non-interactively', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_del_nf_');
      try {
        _seedProject(tempDir, StateManagement.riverpod);
        Directory(
          '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}orders',
        ).createSync(recursive: true);

        final console = _BufferConsole();
        final cmd = DeleteCommand.parser().parse([
          'feature',
          'orders',
          '--path',
          tempDir.path,
          '--no-interactive',
        ]);
        final code = await DeleteCommand(
          console,
          processRunner: _NoOpProcessRunner(),
        ).run(cmd);
        expect(code, ExitCode.usage.code);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
