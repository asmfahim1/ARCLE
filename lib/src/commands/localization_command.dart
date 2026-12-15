import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../state_management.dart';
import '../templates/core/localization_templates.dart';
import '../ui/cli_ui.dart';
import '../utils/arcle_config.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/pubspec_editor.dart';
import '../utils/state_picker.dart';

class LocalizationCommand {
  LocalizationCommand(this.console);

  final Console console;

  static ArgParser parser() {
    final addParser = ArgParser()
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
        help: 'Overwrite existing localization files',
        negatable: false,
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        help: 'Prompt for missing state management selection',
        defaultsTo: true,
      );
    CliOptions.addOutputFlags(addParser);

    final removeParser = ArgParser()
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
        help: 'Prompt for confirmation when not using --force',
        defaultsTo: true,
      );
    CliOptions.addOutputFlags(removeParser);

    final root = ArgParser()..addFlag('help', abbr: 'h', negatable: false);
    CliOptions.addOutputFlags(root);
    return root
      ..addCommand('add', addParser)
      ..addCommand('remove', removeParser);
  }

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final ui = CliUi(console);
    if (cmd['help'] == true || cmd.command == null) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'localization',
          'usage': _usage(),
        });
      } else {
        console.line(_usage());
      }
      return ExitCode.success.code;
    }

    switch (cmd.command!.name) {
      case 'add':
        return _runAdd(cmd.command!);
      case 'remove':
        return _runRemove(cmd.command!);
      default:
        return CliOptions.fail(
          console,
          jsonMode: jsonMode,
          command: 'localization',
          message: 'Unknown localization subcommand: ${cmd.command!.name}',
          exitCode: ExitCode.usage.code,
          onTextError: ui.error,
        );
    }
  }

  // ─── Add ─────────────────────────────────────────────────────────────────

  Future<int> _runAdd(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final interactive = CliOptions.readBool(cmd, 'interactive');
    final ui = CliUi(console);
    final targetDir = Directory(cmd['path'] as String);
    final force = cmd['force'] as bool;

    if (!targetDir.existsSync()) {
      return CliOptions.fail(
        console,
        jsonMode: jsonMode,
        command: 'localization add',
        message: 'Project directory does not exist: ${targetDir.path}',
        exitCode: ExitCode.software.code,
        onTextError: ui.error,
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
      return CliOptions.fail(
        console,
        jsonMode: jsonMode,
        command: 'localization add',
        message:
            'No state management selected. Run with --state bloc|getx|riverpod.',
        exitCode: ExitCode.usage.code,
        onTextError: ui.error,
      );
    }

    ui.section('Add Localization');
    ui.step('PATH    ', targetDir.path);
    ui.step('STATE   ', state.label);

    final appStringsFile = File(
      _join(targetDir.path, 'lib/core/localization/app_strings.dart'),
    );
    if (appStringsFile.existsSync() && !force) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'localization add',
          'state': state.label,
          'created': false,
        });
      } else {
        ui.warn('Localization already exists. Use --force to overwrite.');
      }
      return ExitCode.success.code;
    }

    _createJsonAssets(targetDir, ui, force);
    _createDartFiles(targetDir, state, ui, force);
    _updatePubspec(targetDir, ui);

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'localization add',
        'state': state.label,
        'created': true,
      });
    } else {
      ui.success('Localization added successfully.');
      ui.info(
        'Register AppLocalizations.delegate in your MaterialApp localizationsDelegates.',
      );
    }

    return ExitCode.success.code;
  }

  void _createJsonAssets(Directory targetDir, CliUi ui, bool force) {
    final langsDir = Directory(_join(targetDir.path, 'assets/langs'));
    if (!langsDir.existsSync()) {
      langsDir.createSync(recursive: true);
    }

    _writeFile(
      _join(targetDir.path, 'assets/langs/en.json'),
      LocalizationTemplates.enJson(),
      targetDir,
      ui,
      force,
    );
    _writeFile(
      _join(targetDir.path, 'assets/langs/bn.json'),
      LocalizationTemplates.bnJson(),
      targetDir,
      ui,
      force,
    );
  }

  void _createDartFiles(
    Directory targetDir,
    StateManagement state,
    CliUi ui,
    bool force,
  ) {
    final locDir = Directory(_join(targetDir.path, 'lib/core/localization'));
    if (!locDir.existsSync()) {
      locDir.createSync(recursive: true);
    }

    _writeFile(
      _join(targetDir.path, 'lib/core/localization/app_strings.dart'),
      LocalizationTemplates.appStrings(state),
      targetDir,
      ui,
      force,
    );

    if (state == StateManagement.getx) {
      _writeFile(
        _join(targetDir.path, 'lib/core/localization/getx_localization.dart'),
        LocalizationTemplates.getxLocalization(),
        targetDir,
        ui,
        force,
      );
    }
  }

  void _writeFile(
    String fullPath,
    String content,
    Directory targetDir,
    CliUi ui,
    bool force,
  ) {
    final file = File(fullPath);
    final displayPath = _relative(targetDir.path, fullPath);
    if (file.existsSync() && !force) {
      ui.itemSkipped(displayPath);
      return;
    }
    file.writeAsStringSync(content);
    ui.itemCreated(displayPath);
  }

  void _updatePubspec(Directory targetDir, CliUi ui) {
    final pubspecFile = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      ui.warn('pubspec.yaml not found; skipping pubspec update.');
      return;
    }

    final original = pubspecFile.readAsStringSync();
    var content = original;

    if (!RegExp(r'^\s*intl\s*:', multiLine: true).hasMatch(content)) {
      content = PubspecEditor.addDependency(content, 'intl', 'any');
    }
    if (!content.contains('flutter_localizations')) {
      content = PubspecEditor.addSdkDependency(
        content,
        'flutter_localizations',
      );
    }
    content = PubspecEditor.ensureAssets(content, const ['assets/langs/']);

    if (content != original) {
      pubspecFile.writeAsStringSync(content);
      ui.itemUpdated('pubspec.yaml');
    }
  }

  // ─── Remove ──────────────────────────────────────────────────────────────

  Future<int> _runRemove(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final interactive = CliOptions.readBool(cmd, 'interactive');
    final ui = CliUi(console);
    final targetDir = Directory(cmd['path'] as String);
    final force = cmd['force'] as bool;

    if (!targetDir.existsSync()) {
      return CliOptions.fail(
        console,
        jsonMode: jsonMode,
        command: 'localization remove',
        message: 'Project directory does not exist: ${targetDir.path}',
        exitCode: ExitCode.software.code,
        onTextError: ui.error,
      );
    }

    ui.section('Remove Localization');
    ui.step('PATH    ', targetDir.path);

    final locDir = Directory(_join(targetDir.path, 'lib/core/localization'));
    final langsDir = Directory(_join(targetDir.path, 'assets/langs'));

    if (!locDir.existsSync() && !langsDir.existsSync()) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'localization remove',
          'removed': false,
        });
      } else {
        ui.info('No localization found in this project.');
      }
      return ExitCode.success.code;
    }

    if (!force) {
      if (!interactive || jsonMode) {
        return CliOptions.fail(
          console,
          jsonMode: jsonMode,
          command: 'localization remove',
          message: 'Pass --force to remove localization non-interactively.',
          exitCode: ExitCode.usage.code,
          onTextError: ui.error,
        );
      }
      final answer = console.prompt(
        'Remove all localization files and asset entries? [y/N]: ',
      );
      if ((answer ?? '').trim().toLowerCase() != 'y') {
        ui.info('Cancelled.');
        return ExitCode.success.code;
      }
    }

    if (locDir.existsSync()) {
      locDir.deleteSync(recursive: true);
      ui.raw(
        '    ${console.color('-', ConsoleColor.red)} lib/core/localization/',
      );
    }

    if (langsDir.existsSync()) {
      langsDir.deleteSync(recursive: true);
      ui.raw('    ${console.color('-', ConsoleColor.red)} assets/langs/');
    }

    _removeLangsAsset(targetDir, ui);

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'localization remove',
        'removed': true,
      });
    } else {
      ui.success('Localization removed.');
    }
    return ExitCode.success.code;
  }

  void _removeLangsAsset(Directory targetDir, CliUi ui) {
    final pubspecFile = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) return;

    final original = pubspecFile.readAsStringSync();
    final updated = PubspecEditor.removeAsset(original, 'assets/langs/');
    if (updated != original) {
      pubspecFile.writeAsStringSync(updated);
      ui.itemUpdated('pubspec.yaml');
    }
  }

  // ─── path helpers ─────────────────────────────────────────────────────────

  String _join(String base, String relative) {
    final norm = relative.replaceAll('/', Platform.pathSeparator);
    return '$base${Platform.pathSeparator}$norm';
  }

  String _relative(String base, String full) {
    final b = base.endsWith(Platform.pathSeparator)
        ? base
        : '$base${Platform.pathSeparator}';
    return full.startsWith(b) ? full.substring(b.length) : full;
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle localization add [options]     Add localization to the project',
      '  arcle localization remove [options]  Remove localization from the project',
      '',
      'Options (add):',
      '  -s, --state    bloc | getx | riverpod',
      '  -p, --path     Project directory (default: current)',
      '  -f, --force    Overwrite existing files',
      '',
      'Options (remove):',
      '  -p, --path     Project directory (default: current)',
      '  -f, --force    Skip confirmation prompt',
      '',
      'Aliases: l10n',
    ].join('\n');
  }
}
