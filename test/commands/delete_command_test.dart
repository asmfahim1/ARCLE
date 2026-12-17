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

    test('blocks deleting built-in auth, demo, or settings modules', () async {
      for (final coreModule in const ['auth', 'demo', 'settings']) {
        final console = _BufferConsole();
        final cmd = DeleteCommand.parser().parse([
          'feature',
          coreModule,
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
      }
    });

    test(
      'delete feature users removes sample users feature across states and updates authenticatedRoute',
      () async {
        for (final state in StateManagement.values) {
          final tempDir = Directory.systemTemp.createTempSync(
            'arcle_del_users_${state.id}_',
          );
          try {
            _seedProject(tempDir, state);
            final usersDir = Directory(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}users',
            )..createSync(recursive: true);
            File(
              '${usersDir.path}${Platform.pathSeparator}users_marker.dart',
            ).writeAsStringSync('// users');
            Directory(
              '${tempDir.path}${Platform.pathSeparator}test${Platform.pathSeparator}features${Platform.pathSeparator}users',
            ).createSync(recursive: true);

            if (state == StateManagement.bloc) {
              File(
                '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}di${Platform.pathSeparator}injection.config.dart',
              ).writeAsStringSync(DiTemplates.blocInjectionConfig());
            }

            final console = _BufferConsole();
            final cmd = DeleteCommand.parser().parse([
              'feature',
              'users',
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
            expect(payload['endpointsRemoved'], isTrue);
            expect(usersDir.existsSync(), isFalse);

            final endpoints = File(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}utils${Platform.pathSeparator}endpoints.dart',
            ).readAsStringSync();
            expect(endpoints, isNot(contains('usersList')));
            expect(endpoints, contains('login'));

            final routes = File(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_routes.dart',
            ).readAsStringSync();
            expect(routes, isNot(contains("users = '/users'")));
            expect(
              routes,
              contains('static String authenticatedRoute = settings;'),
            );

            final router = File(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_router.dart',
            ).readAsStringSync();
            expect(router, isNot(contains('features/users/')));
            expect(router, isNot(contains('UsersListScreen')));

            if (state == StateManagement.bloc) {
              final inj = File(
                '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}di${Platform.pathSeparator}injection.config.dart',
              ).readAsStringSync();
              expect(inj, isNot(contains('features/users/')));
              expect(inj, isNot(contains('UsersRemoteDataSource')));
              expect(inj, isNot(contains('GetUsersUseCase')));
              expect(inj, contains('AuthRepository'));
            }
          } finally {
            tempDir.deleteSync(recursive: true);
          }
        }
      },
    );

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

    test(
      'prunes BLoC injection.config.dart registrations when deleting a feature',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_del_inj_');
        try {
          _seedProject(tempDir, StateManagement.bloc);
          Directory(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}orders',
          ).createSync(recursive: true);
          final injFile = File(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}di${Platform.pathSeparator}injection.config.dart',
          )..parent.createSync(recursive: true);
          injFile.writeAsStringSync('''
import 'package:get_it/get_it.dart' as _i1;
import 'package:injectable/injectable.dart' as _i2;
import 'package:test_app/features/orders/data/source/orders_local_source.dart' as _i3;
import 'package:test_app/features/orders/domain/repository/orders_repository.dart' as _i4;
import 'package:test_app/features/auth/domain/usecases/login_usecase.dart' as _i5;

extension GetItInjectableX on _i1.GetIt {
  _i1.GetIt init() {
    final gh = _i2.GetItHelper(this);
    gh.factory<_i3.OrdersLocalSource>(() => _i3.OrdersLocalSource(gh()));
    gh.lazySingleton<_i4.OrdersRepository>(() => OrdersRepositoryImpl());
    gh.factory<_i5.LoginUseCase>(() => _i5.LoginUseCase(gh()));
    return this;
  }
}
''');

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
          final updated = injFile.readAsStringSync();
          expect(updated, isNot(contains('features/orders')));
          expect(updated, isNot(contains('OrdersLocalSource')));
          expect(updated, isNot(contains('OrdersRepository')));
          expect(updated, contains('LoginUseCase'));
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      'delete locale supports --dry-run, --no-interactive guard, and --json',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_del_loc_');
        try {
          _seedProject(tempDir, StateManagement.riverpod);
          final frFile = File(
            '${tempDir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}langs${Platform.pathSeparator}fr.json',
          )..createSync(recursive: true);
          frFile.writeAsStringSync('{"hello":"Bonjour"}');
          File(
              '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core${Platform.pathSeparator}localization${Platform.pathSeparator}app_strings.dart',
            )
            ..parent.createSync(recursive: true)
            ..writeAsStringSync(
              LocalizationTemplates.initialAppStrings(
                StateManagement.riverpod,
                'fr',
                'FR',
              ),
            );

          // Dry run leaves files intact and returns structured JSON.
          final dryConsole = _BufferConsole();
          final dryCode =
              await DeleteCommand(
                dryConsole,
                processRunner: _NoOpProcessRunner(),
              ).run(
                DeleteCommand.parser().parse([
                  'locale',
                  'fr',
                  '--path',
                  tempDir.path,
                  '--dry-run',
                  '--json',
                ]),
              );
          expect(dryCode, ExitCode.success.code);
          final dryJson =
              jsonDecode(dryConsole.lines.single) as Map<String, dynamic>;
          expect(dryJson['dryRun'], isTrue);
          expect(frFile.existsSync(), isTrue);

          // Non-interactive without --force rejects cleanly.
          final guardConsole = _BufferConsole();
          final guardCode =
              await DeleteCommand(
                guardConsole,
                processRunner: _NoOpProcessRunner(),
              ).run(
                DeleteCommand.parser().parse([
                  'locale',
                  'fr',
                  '--path',
                  tempDir.path,
                  '--no-interactive',
                  '--json',
                ]),
              );
          expect(guardCode, ExitCode.usage.code);

          // Real deletion with --force --json emits valid JSON.
          final delConsole = _BufferConsole();
          final delCode =
              await DeleteCommand(
                delConsole,
                processRunner: _NoOpProcessRunner(),
              ).run(
                DeleteCommand.parser().parse([
                  'locale',
                  'fr',
                  '--path',
                  tempDir.path,
                  '--force',
                  '--json',
                ]),
              );
          expect(delCode, ExitCode.success.code);
          final delJson =
              jsonDecode(delConsole.lines.single) as Map<String, dynamic>;
          expect(delJson['ok'], isTrue);
          expect(delJson['deleted'], isTrue);
          expect(frFile.existsSync(), isFalse);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
