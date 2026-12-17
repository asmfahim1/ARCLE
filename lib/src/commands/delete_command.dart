import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../generators/bloc_providers_updater.dart';
import '../generators/riverpod_providers_updater.dart';
import '../generators/route_updater.dart';
import '../state_management.dart';
import '../templates/core/localization_templates.dart';
import '../ui/cli_ui.dart';
import '../utils/arcle_config.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/dart_import_normalizer.dart';
import '../utils/endpoint_injector.dart';
import '../utils/history_writer.dart';
import '../utils/identifier_validator.dart';
import '../utils/localization_injector.dart';
import '../utils/process_runner.dart';
import '../utils/pubspec_editor.dart';
import '../utils/state_picker.dart';
import '../utils/string_helpers.dart';

/// Handles `arcle delete feature <name>` and `arcle delete locale <code>`.
class DeleteCommand {
  DeleteCommand(this.console, {ProcessRunner? processRunner})
    : _processRunner = processRunner ?? const SystemProcessRunner();

  final Console console;
  final ProcessRunner _processRunner;

  static ArgParser _commonParser() {
    final p = ArgParser()
      ..addOption(
        'state',
        abbr: 's',
        allowed: const ['bloc', 'getx', 'riverpod'],
        help: 'State management option (bloc, getx, riverpod)',
      )
      ..addOption(
        'path',
        abbr: 'p',
        help: 'Directory of an ARCLE Flutter project',
        defaultsTo: Directory.current.path,
      )
      ..addFlag(
        'force',
        abbr: 'f',
        help: 'Skip confirmation prompt',
        negatable: false,
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        help: 'Prompt for missing values / confirmation',
        defaultsTo: true,
      )
      ..addFlag(
        'skip-codegen',
        help: 'Skip automatic build_runner DI regeneration on BLoC projects',
        negatable: false,
      );
    return CliOptions.addOutputFlags(p, dryRun: true);
  }

  static ArgParser parser() {
    return ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addCommand('locale', _commonParser())
      ..addCommand('loc', _commonParser())
      ..addCommand('feature', _commonParser())
      ..addCommand('feat', _commonParser());
  }

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final ui = CliUi(console);
    if (cmd['help'] == true || cmd.command == null) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'delete',
          'usage': _usage(),
        });
      } else {
        console.line(_usage());
      }
      return ExitCode.success.code;
    }

    switch (cmd.command!.name) {
      case 'locale':
      case 'loc':
        return _runDeleteLocale(cmd.command!);
      case 'feature':
      case 'feat':
        return _runDeleteFeature(cmd.command!);
      default:
        final msg = 'Unknown delete subcommand: ${cmd.command!.name}';
        if (jsonMode) {
          CliOptions.printJson(console, {'ok': false, 'error': msg});
        } else {
          ui.error(msg);
          console.line(_usage());
        }
        return ExitCode.usage.code;
    }
  }

  int _fail(bool jsonMode, CliUi ui, String message, int exitCode) {
    if (jsonMode) {
      CliOptions.printJson(console, {'ok': false, 'error': message});
    } else {
      ui.error(message);
    }
    return exitCode;
  }

  // ─── Delete locale ────────────────────────────────────────────────────────

  Future<int> _runDeleteLocale(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final dryRun = CliOptions.readBool(cmd, 'dry-run');
    final force = CliOptions.readBool(cmd, 'force');
    final interactive = CliOptions.readBool(cmd, 'interactive');
    final ui = CliUi(console);
    final langCode = cmd.rest.isNotEmpty
        ? cmd.rest.first.trim().toLowerCase()
        : null;

    if (langCode == null || langCode.isEmpty) {
      if (!jsonMode) {
        ui.error('Missing locale code.');
        ui.info('Usage: arcle delete locale <code>  (e.g. en, bn, my)');
        return ExitCode.usage.code;
      }
      return _fail(
        jsonMode,
        ui,
        'Missing locale code. Usage: arcle delete locale <code>',
        ExitCode.usage.code,
      );
    }

    if (!RegExp(r'^[a-z]{2,3}$').hasMatch(langCode)) {
      return _fail(
        jsonMode,
        ui,
        'Invalid locale code "$langCode".',
        ExitCode.usage.code,
      );
    }

    final targetDir = Directory(cmd['path'] as String);
    if (!targetDir.existsSync()) {
      return _fail(
        jsonMode,
        ui,
        'Project directory does not exist: ${targetDir.path}',
        ExitCode.software.code,
      );
    }

    final config = ArcleConfig.readFrom(targetDir);
    final stateInput = cmd['state'] as String?;

    StateManagement? state;
    if (stateInput != null && stateInput.trim().isNotEmpty) {
      state = StatePicker(console).resolve(stateInput, interactive: false);
    } else if (config?.state != null) {
      state = config!.state;
      ui.info(
        'Detected state management from ${ArcleConfig.filename}: ${state.label}.',
      );
    } else {
      state = StatePicker(
        console,
      ).resolve(null, interactive: interactive && !jsonMode);
    }

    if (state == null) {
      return _fail(
        jsonMode,
        ui,
        'No state management selected. Use --state bloc|getx|riverpod.',
        ExitCode.usage.code,
      );
    }

    final country = LocalizationTemplates.countryCode(langCode);
    final jsonFile = File(_join(targetDir.path, 'assets/langs/$langCode.json'));
    final appStringsFile = File(
      _join(targetDir.path, 'lib/core/localization/app_strings.dart'),
    );

    if (!jsonFile.existsSync() && !appStringsFile.existsSync()) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'delete locale',
          'locale': langCode,
          'deleted': false,
          'dryRun': dryRun,
        });
      } else {
        ui.info('Locale "$langCode" is not present in this project.');
      }
      return ExitCode.success.code;
    }

    final planned = <String>[
      if (jsonFile.existsSync()) 'assets/langs/$langCode.json',
      if (appStringsFile.existsSync()) 'lib/core/localization/app_strings.dart',
      if (state == StateManagement.getx &&
          File(
            _join(
              targetDir.path,
              'lib/core/localization/getx_localization.dart',
            ),
          ).existsSync())
        'lib/core/localization/getx_localization.dart',
    ];

    if (dryRun) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'delete locale',
          'locale': langCode,
          'state': state.label,
          'dryRun': true,
          'wouldModify': planned,
        });
      } else {
        ui.section('Delete Locale (Dry Run)');
        ui.step('PATH    ', targetDir.path);
        ui.step('LOCALE  ', '$langCode  →  ${langCode}_$country');
        for (final path in planned) {
          ui.raw('    - $path (dry-run)');
        }
      }
      return ExitCode.success.code;
    }

    if (!force) {
      if (!interactive || jsonMode) {
        return _fail(
          jsonMode,
          ui,
          'Pass --force to delete a locale non-interactively.',
          ExitCode.usage.code,
        );
      }
      ui.section('Delete Locale');
      ui.step('PATH    ', targetDir.path);
      ui.step('LOCALE  ', '$langCode  →  ${langCode}_$country');
      final answer = console.prompt(
        'Remove locale "$langCode" from the project? [y/N]: ',
      );
      if ((answer ?? '').trim().toLowerCase() != 'y') {
        ui.info('Cancelled.');
        return ExitCode.success.code;
      }
    } else {
      ui.section('Delete Locale');
      ui.step('PATH    ', targetDir.path);
      ui.step('LOCALE  ', '$langCode  →  ${langCode}_$country');
    }

    // 1. Remove JSON file
    var jsonRemoved = false;
    if (jsonFile.existsSync()) {
      jsonFile.deleteSync();
      jsonRemoved = true;
      ui.raw(
        '    ${console.color('-', ConsoleColor.red)} assets/langs/$langCode.json',
      );
    } else {
      ui.warn('assets/langs/$langCode.json not found — skipped.');
    }

    // 2. Update app_strings.dart
    var appStringsUpdated = false;
    if (appStringsFile.existsSync()) {
      var content = appStringsFile.readAsStringSync();
      if (content.contains("Locale('$langCode',")) {
        content = _removeSupportedLocale(content, langCode);
        if (state != StateManagement.getx) {
          content = _updateIsSupported(content, langCode, add: false);
        }
        appStringsFile.writeAsStringSync(content);
        appStringsUpdated = true;
        ui.itemUpdated('lib/core/localization/app_strings.dart');
      }
    }

    // 3. Update getx_localization.dart
    var getxUpdated = false;
    if (state == StateManagement.getx) {
      final getxFile = File(
        _join(targetDir.path, 'lib/core/localization/getx_localization.dart'),
      );
      if (getxFile.existsSync()) {
        final original = getxFile.readAsStringSync();
        final updated = _removeGetxLocaleSection(original, langCode, country);
        if (updated != original) {
          getxFile.writeAsStringSync(updated);
          getxUpdated = true;
          ui.itemUpdated('lib/core/localization/getx_localization.dart');
        }
      }
    }

    // 4. If assets/langs/ is now empty, remove pubspec entry
    var pubspecUpdated = false;
    final langsDir = Directory(_join(targetDir.path, 'assets/langs'));
    if (langsDir.existsSync()) {
      final remaining = langsDir.listSync().whereType<File>().where(
        (f) => f.path.endsWith('.json'),
      );
      if (remaining.isEmpty) {
        pubspecUpdated = _removeLangsAsset(targetDir, ui);
      }
    }

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'delete locale',
        'locale': langCode,
        'state': state.label,
        'deleted': jsonRemoved || appStringsUpdated || getxUpdated,
        'jsonRemoved': jsonRemoved,
        'appStringsUpdated': appStringsUpdated,
        'getxUpdated': getxUpdated,
        'pubspecUpdated': pubspecUpdated,
      });
    } else {
      ui.success('Locale "$langCode" removed.');
    }
    return ExitCode.success.code;
  }

  // ─── Delete feature ───────────────────────────────────────────────────────

  Future<int> _runDeleteFeature(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final dryRun = CliOptions.readBool(cmd, 'dry-run');
    final force = CliOptions.readBool(cmd, 'force');
    final interactive = CliOptions.readBool(cmd, 'interactive');
    final ui = CliUi(console);

    final rawName = cmd.rest.isNotEmpty ? cmd.rest.first.trim() : null;
    if (rawName == null || rawName.isEmpty) {
      const msg = 'Missing feature name. Usage: arcle delete feature <name>';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.usage.code;
    }

    final snake = StringHelpers.snakeCase(rawName);
    final validationError = IdentifierValidator.validateFeatureName(
      rawName,
      snake,
    );
    if (validationError != null) {
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': validationError});
      } else {
        ui.error(validationError);
      }
      return ExitCode.usage.code;
    }

    if (snake == 'auth' || snake == 'demo' || snake == 'settings') {
      final msg = 'Cannot delete built-in core module "$snake".';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.usage.code;
    }

    final targetDir = Directory(cmd['path'] as String);
    if (!targetDir.existsSync()) {
      final msg = 'Project directory does not exist: ${targetDir.path}';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.software.code;
    }

    final config = ArcleConfig.readFrom(targetDir);
    final stateInput = cmd['state'] as String?;
    StateManagement? state;
    if (stateInput != null && stateInput.trim().isNotEmpty) {
      state = StatePicker(console).resolve(stateInput, interactive: false);
    } else if (config?.state != null) {
      state = config!.state;
      ui.info(
        'Detected state management from ${ArcleConfig.filename}: ${state.label}.',
      );
    } else {
      state = StatePicker(
        console,
      ).resolve(null, interactive: interactive && !jsonMode);
    }

    if (state == null) {
      const msg =
          'No state management selected. Use --state bloc|getx|riverpod.';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.usage.code;
    }

    final featureDir = Directory(_join(targetDir.path, 'lib/features/$snake'));
    final testFeatureDir = Directory(
      _join(targetDir.path, 'test/features/$snake'),
    );
    if (!featureDir.existsSync() && !testFeatureDir.existsSync()) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'delete feature',
          'feature': snake,
          'deleted': false,
          'dryRun': dryRun,
        });
      } else {
        ui.info('Feature "$snake" is not present in this project.');
      }
      return ExitCode.success.code;
    }

    if (!force && !dryRun) {
      if (!interactive || jsonMode) {
        const msg = 'Pass --force to delete a feature non-interactively.';
        if (jsonMode) {
          CliOptions.printJson(console, {'ok': false, 'error': msg});
        } else {
          ui.error(msg);
        }
        return ExitCode.usage.code;
      }
      final answer = console.prompt(
        'Remove feature "$snake" and its wired routes/DI/tests? [y/N]: ',
      );
      if ((answer ?? '').trim().toLowerCase() != 'y') {
        ui.info('Cancelled.');
        return ExitCode.success.code;
      }
    }

    final planned = <String>[
      if (featureDir.existsSync()) 'lib/features/$snake/',
      if (testFeatureDir.existsSync()) 'test/features/$snake/',
    ];

    if (dryRun) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'delete feature',
          'feature': snake,
          'state': state.label,
          'dryRun': true,
          'wouldRemove': planned,
        });
      } else {
        ui.section('Delete Feature (Dry Run)');
        for (final path in planned) {
          ui.raw('    - $path (dry-run)');
        }
        ui.info('Would prune routes, DI providers, endpoints, and l10n keys.');
      }
      return ExitCode.success.code;
    }

    ui.section('Delete Feature');
    ui.step('FEATURE ', snake);
    ui.step('STATE   ', state.label);

    if (featureDir.existsSync()) {
      featureDir.deleteSync(recursive: true);
      ui.raw(
        '    ${console.color('-', ConsoleColor.red)} lib/features/$snake/',
      );
    }
    if (testFeatureDir.existsSync()) {
      testFeatureDir.deleteSync(recursive: true);
      ui.raw(
        '    ${console.color('-', ConsoleColor.red)} test/features/$snake/',
      );
    }

    RouteUpdater(
      stdout: ui.log,
      stderr: ui.logError,
    ).removeFeatureRoute(targetDir, snake, state);

    if (state == StateManagement.bloc) {
      BlocProvidersUpdater(
        stdout: ui.log,
        stderr: ui.logError,
      ).removeFeatureBlocProvider(targetDir, snake);

      final injectionConfig = File(
        _join(targetDir.path, 'lib/core/di/injection.config.dart'),
      );
      if (injectionConfig.existsSync()) {
        final original = injectionConfig.readAsStringSync();
        final className = StringHelpers.pascalCase(snake);
        final pruned =
            DartImportNormalizer.removeBlocInjectionFeatureRegistrations(
              original,
              snake,
              className,
            );
        if (pruned != original) {
          injectionConfig.writeAsStringSync(pruned);
          ui.itemUpdated('lib/core/di/injection.config.dart');
        }
      }

      if (!CliOptions.readBool(cmd, 'skip-codegen')) {
        final pkgConfig = File(
          _join(targetDir.path, '.dart_tool/package_config.json'),
        );
        final pubspec = File(_join(targetDir.path, 'pubspec.yaml'));
        if (pkgConfig.existsSync() &&
            pubspec.existsSync() &&
            pubspec.readAsStringSync().contains('build_runner')) {
          ui.step('CODEGEN ', 'Regenerating BLoC DI (build_runner)...');
          try {
            final res = await _processRunner.run(
              'dart',
              const [
                'run',
                'build_runner',
                'build',
                '--force-jit',
                '--delete-conflicting-outputs',
              ],
              workingDirectory: targetDir.path,
              runInShell: true,
            );
            if (res.exitCode != 0) {
              ui.warn(
                'build_runner returned exit ${res.exitCode}; pruned injection.config.dart statically.',
              );
            }
          } catch (_) {
            ui.warn(
              'Could not execute build_runner; pruned injection.config.dart statically.',
            );
          }
        }
      }
    } else if (state == StateManagement.riverpod) {
      RiverpodProvidersUpdater(
        stdout: ui.log,
        stderr: ui.logError,
      ).removeFeatureProviders(targetDir, snake);
    }

    final endpointsRemoved = EndpointInjector.remove(targetDir, snake);
    if (endpointsRemoved) {
      ui.itemUpdated('lib/core/utils/endpoints.dart');
    }

    final l10nRemoved = LocalizationInjector.remove(targetDir, snake, state);
    if (l10nRemoved > 0) {
      ui.itemUpdated('localization (${snake}_title removed)');
    }

    await DartImportNormalizer.formatProjectDir(_processRunner, targetDir);

    HistoryWriter.appendRoot(
      targetDir,
      summary: 'Feature "$snake" removed.',
      feature: snake,
    );

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'delete feature',
        'feature': snake,
        'state': state.label,
        'deleted': true,
        'removed': planned,
        'endpointsRemoved': endpointsRemoved,
        'l10nFilesUpdated': l10nRemoved,
      });
    } else {
      ui.success('Feature "$snake" removed cleanly.');
    }
    return ExitCode.success.code;
  }

  // ─── app_strings.dart modifiers ───────────────────────────────────────────

  String _removeSupportedLocale(String content, String langCode) {
    final lines = content.split('\n');
    return lines.where((l) => !l.contains("Locale('$langCode',")).join('\n');
  }

  String _updateIsSupported(
    String content,
    String langCode, {
    required bool add,
  }) {
    final lines = content.split('\n');
    for (var i = 0; i < lines.length; i++) {
      if (!lines[i].contains('.contains(locale.languageCode)')) continue;

      final listMatch = RegExp(r'\[([^\]]*)\]').firstMatch(lines[i]);
      if (listMatch == null) continue;

      final codes = listMatch
          .group(1)!
          .split(',')
          .map((s) => s.trim().replaceAll("'", ''))
          .where((s) => s.isNotEmpty)
          .toList();

      if (add && !codes.contains(langCode)) {
        codes.add(langCode);
      } else if (!add) {
        codes.remove(langCode);
      }

      final newList = codes.map((c) => "'$c'").join(', ');
      lines[i] = lines[i].replaceFirst(listMatch.group(0)!, '[$newList]');
      break;
    }
    return lines.join('\n');
  }

  // ─── getx_localization.dart modifier ─────────────────────────────────────

  /// Removes the `'<lang>_<COUNTRY>': { ... },` section from getx_localization.
  String _removeGetxLocaleSection(
    String content,
    String langCode,
    String country,
  ) {
    final localeKey = '${langCode}_$country';
    final lines = content.split('\n');
    final result = <String>[];
    var inSection = false;
    var braceCount = 0;

    for (final line in lines) {
      final trimmed = line.trim();

      if (!inSection) {
        if (trimmed.startsWith("'$localeKey':")) {
          inSection = true;
          braceCount =
              '{'.allMatches(trimmed).length - '}'.allMatches(trimmed).length;
          continue; // skip this line (don't add to result)
        }
        result.add(line);
      } else {
        braceCount += '{'.allMatches(trimmed).length;
        braceCount -= '}'.allMatches(trimmed).length;
        if (braceCount <= 0) {
          inSection = false; // skip closing line too
        }
        // don't add to result while inside the section
      }
    }

    return result.join('\n');
  }

  // ─── pubspec helper ───────────────────────────────────────────────────────

  bool _removeLangsAsset(Directory targetDir, CliUi ui) {
    final pubspecFile = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) return false;

    final original = pubspecFile.readAsStringSync();
    final updated = PubspecEditor.removeAsset(original, 'assets/langs/');
    if (updated != original) {
      pubspecFile.writeAsStringSync(updated);
      ui.itemUpdated('pubspec.yaml (removed assets/langs/ entry)');
      return true;
    }
    return false;
  }

  // ─── path helpers ─────────────────────────────────────────────────────────

  String _join(String base, String relative) {
    final norm = relative.replaceAll('/', Platform.pathSeparator);
    return '$base${Platform.pathSeparator}$norm';
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle delete feature <name> [options]',
      '  arcle delete locale <code>  [options]',
      '  arcle del    feature <name> [options]',
      '',
      'Options:',
      '  -s, --state       bloc | getx | riverpod',
      '  -p, --path        Project directory (default: current)',
      '  -f, --force       Skip confirmation prompt',
      '      --dry-run     Preview removal without modifying files',
      '      --json        Emit machine-readable JSON output',
      '      --quiet       Suppress decorative progress output',
      '',
      'Examples:',
      '  arcle delete feature orders --force',
      '  arcle delete feature orders --dry-run --json',
      '  arcle delete locale en',
    ].join('\n');
  }
}
