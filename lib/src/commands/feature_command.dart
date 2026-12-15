import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../generators/feature_generator.dart';
import '../state_management.dart';
import '../templates/feature_templates.dart';
import '../ui/cli_ui.dart';
import '../utils/arcle_config.dart';
import '../utils/cli_options.dart';
import '../utils/command_suggester.dart';
import '../utils/console.dart';
import '../utils/identifier_validator.dart';
import '../utils/state_picker.dart';
import '../utils/string_helpers.dart';

class FeatureCommand {
  FeatureCommand(this.console);

  final Console console;

  static ArgParser _configureCreateOptions(ArgParser p) {
    p
      ..addOption(
        'state',
        abbr: 's',
        allowed: const ['bloc', 'getx', 'riverpod'],
        help: 'State management option (bloc, getx, riverpod)',
      )
      ..addOption(
        'path',
        abbr: 'p',
        help: 'Directory of an existing Flutter project',
        defaultsTo: Directory.current.path,
      )
      ..addFlag(
        'force',
        abbr: 'f',
        help: 'Overwrite existing files if they exist',
        negatable: false,
      )
      ..addFlag(
        'skip-codegen',
        help: 'Skip automatic build_runner DI regeneration on BLoC projects',
        negatable: false,
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        help: 'Prompt for any missing values',
        defaultsTo: true,
      );
    return CliOptions.addOutputFlags(p, dryRun: true);
  }

  static ArgParser parser() {
    final create = _configureCreateOptions(ArgParser());
    final root = ArgParser()..addFlag('help', abbr: 'h', negatable: false);
    _configureCreateOptions(root);
    root.addCommand('create', create);
    return root;
  }

  Future<int> run(ArgResults cmd) async {
    final ui = CliUi(console);
    if (cmd['help'] == true) {
      console.line(_usage());
      return ExitCode.success.code;
    }

    if (cmd.command == null) {
      if (cmd.rest.length > 1) {
        final unknown = cmd.rest.first;
        ui.error('Unknown feature command: $unknown');
        final suggestion = CommandSuggester().suggest(unknown, const [
          'create',
        ]);
        if (suggestion != null) {
          ui.info('Did you mean: arcle feature $suggestion ?');
        }
        console.line(_usage());
        return ExitCode.usage.code;
      }
      return _runCreate(cmd);
    }

    switch (cmd.command!.name) {
      case 'create':
        return _runCreate(cmd.command!);
      default:
        ui.error('Unknown feature command.');
        console.line(_usage());
        return ExitCode.usage.code;
    }
  }

  Future<int> _runCreate(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final dryRun = CliOptions.readBool(cmd, 'dry-run');
    final ui = CliUi(console);
    var featureName = cmd.rest.isNotEmpty ? cmd.rest.first : null;
    if (featureName == null || featureName.trim().isEmpty) {
      if (_readBoolOption(cmd, 'interactive', true) && !jsonMode) {
        featureName = console.prompt('Feature name: ');
      }
      if (featureName == null || featureName.trim().isEmpty) {
        if (jsonMode) {
          CliOptions.printJson(console, {
            'ok': false,
            'error': 'Missing feature name.',
          });
        } else {
          ui.error('Missing feature name.');
          console.line(_usage());
        }
        return ExitCode.usage.code;
      }
    }

    final trimmedName = featureName.trim();
    final normalizedSnake = StringHelpers.snakeCase(trimmedName);
    final nameError = IdentifierValidator.validateFeatureName(
      trimmedName,
      normalizedSnake,
    );
    if (nameError != null) {
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': nameError});
      } else {
        ui.error(nameError);
      }
      return ExitCode.usage.code;
    }

    final targetDir = Directory(
      _readStringOption(cmd, 'path') ?? Directory.current.path,
    );
    final config = ArcleConfig.readFrom(targetDir);

    final stateInput = _readStringOption(cmd, 'state');
    final interactive = _readBoolOption(cmd, 'interactive', true) && !jsonMode;

    StateManagement? state;
    if (stateInput != null && stateInput.trim().isNotEmpty) {
      state = StatePicker(console).resolve(stateInput, interactive: false);
    } else if (config?.state != null) {
      state = config!.state;
      ui.info(
        'Detected state management from ${ArcleConfig.filename}: ${state.label}.',
      );
    } else {
      state = StatePicker(console).resolve(null, interactive: interactive);
    }

    if (state == null) {
      const msg =
          'No state management selected. Run with --state bloc|getx|riverpod.';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error('No state management selected.');
        ui.info('Run with --state bloc|getx|riverpod to be explicit.');
      }
      return ExitCode.usage.code;
    }

    final network = config?.network ?? NetworkClient.dio;
    if (dryRun) {
      final plannedFiles = FeatureTemplates.files(
        state,
        normalizedSnake,
        network: network,
      ).keys.toList()..sort();
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'feature',
          'dryRun': true,
          'feature': normalizedSnake,
          'state': state.label,
          'files': plannedFiles,
        });
      } else {
        ui.section('✨ Creating Feature Module (Dry Run)');
        ui.step('FEATURE ', normalizedSnake);
        ui.step('STATE   ', state.label);
        for (final path in plannedFiles) {
          ui.itemCreated('$path (dry-run)');
        }
      }
      return ExitCode.success.code;
    }

    final generator = FeatureGenerator(
      ui: ui,
      state: state,
      force: _readBoolOption(cmd, 'force', false),
    );
    ui.section('✨ Creating Feature Module');
    ui.step('FEATURE ', normalizedSnake);
    ui.step('STATE   ', '${state.label} ${_stateIcon(state)}');
    generator.createFeature(targetDir, trimmedName);
    final diUpdated = await generator.syncBlocDi(
      targetDir,
      skipCodegen: CliOptions.readBool(cmd, 'skip-codegen'),
    );
    await generator.formatProject(targetDir);
    if (jsonMode) {
      final generatedFiles = FeatureTemplates.files(
        state,
        normalizedSnake,
        network: network,
      ).keys.toList()..sort();
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'feature',
        'feature': normalizedSnake,
        'state': state.label,
        'diUpdated': diUpdated,
        'files': generatedFiles,
      });
    }
    return ExitCode.success.code;
  }

  String _stateIcon(StateManagement state) {
    switch (state) {
      case StateManagement.bloc:
        return '🧱';
      case StateManagement.getx:
        return '⚡';
      case StateManagement.riverpod:
        return '🌊';
    }
  }

  bool _readBoolOption(ArgResults cmd, String name, bool fallback) {
    if (!cmd.options.contains(name)) return fallback;
    return cmd[name] as bool? ?? fallback;
  }

  String? _readStringOption(ArgResults cmd, String name) {
    if (!cmd.options.contains(name)) return null;
    return cmd[name] as String?;
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle feature create <feature_name> [options]',
      '  arcle feature <feature_name> [options]',
      '',
      'Options:',
      parser().commands['create']!.usage,
    ].join('\n');
  }
}
