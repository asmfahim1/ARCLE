import 'dart:io';
import 'package:arcle/src/state_management.dart';
import 'package:args/args.dart';
import 'package:io/io.dart';

import '../generators/project_generator.dart';
import '../generators/state/state_project_files.dart';
import '../ui/cli_ui.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/identifier_validator.dart';
import '../utils/state_picker.dart';

class CreateCommand {
  CreateCommand(this.console);

  final Console console;

  static ArgParser parser() {
    final p = ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addOption(
        'state',
        abbr: 's',
        allowed: const ['bloc', 'getx', 'riverpod'],
        help: 'State management option (bloc, getx, riverpod)',
      )
      ..addOption(
        'network',
        abbr: 'n',
        allowed: const ['dio', 'http'],
        help: 'Network Ecosystem for the API layer (dio, http). Default: dio',
      )
      ..addOption(
        'path',
        abbr: 'p',
        help: 'Directory to create the project in',
        defaultsTo: Directory.current.path,
      )
      ..addOption(
        'org',
        help: 'Organization identifier passed to flutter create',
      )
      ..addOption(
        'state-version',
        help:
            'Version constraint for the selected state package (default: any)',
      )
      ..addFlag(
        'no-flutter-create',
        help: 'Skip flutter create and only scaffold architecture',
        negatable: false,
      )
      ..addFlag(
        'native-flavors',
        help: 'Configure native Android productFlavors (stag, prod)',
        negatable: false,
      )
      ..addFlag(
        'force',
        abbr: 'f',
        help: 'Overwrite existing files if they exist',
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

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final dryRun = CliOptions.readBool(cmd, 'dry-run');
    final ui = CliUi(console);
    if (cmd['help'] == true) {
      console.line(_usage());
      return ExitCode.success.code;
    }

    if (cmd.rest.isEmpty) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': false,
          'error': 'Missing project name.',
        });
      } else {
        ui.error('Missing project name.');
        ui.info('Usage: arcle create <project_name>');
        ui.info('Example: arcle create my_awesome_app');
        console.line('');
      }
      return ExitCode.usage.code;
    }

    final projectName = cmd.rest.first.trim();
    final validationError = IdentifierValidator.validatePackageName(
      projectName,
    );
    if (validationError != null) {
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': validationError});
      } else {
        ui.error(validationError);
      }
      return ExitCode.usage.code;
    }

    final basePath = Directory(cmd['path'] as String);
    final targetDir = Directory(
      '${basePath.path}${Platform.pathSeparator}$projectName',
    );
    if (!IdentifierValidator.isWithinBase(basePath, targetDir)) {
      final msg = 'Target path escapes base directory: ${targetDir.path}';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.usage.code;
    }

    final interactive = (cmd['interactive'] as bool) && !jsonMode;
    final state = StatePicker(
      console,
    ).resolve(cmd['state'] as String?, interactive: interactive);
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

    final network = NetworkPicker(
      console,
    ).resolve(cmd['network'] as String?, interactive: interactive);
    final nativeFlavors = CliOptions.readBool(cmd, 'native-flavors');

    if (dryRun) {
      final plannedFiles = buildProjectFiles(
        state,
        projectName: projectName,
        network: network,
      ).keys.toList()..sort();
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'create',
          'dryRun': true,
          'project': projectName,
          'targetDir': targetDir.path,
          'state': state.label,
          'network': network.label,
          'nativeFlavors': nativeFlavors,
          'files': plannedFiles,
        });
      } else {
        ui.section('📦 Create Project (Dry Run)');
        ui.step('PROJECT ', projectName);
        ui.step('STATE   ', state.label);
        ui.step('NETWORK ', network.label);
        if (nativeFlavors) {
          ui.step('FLAVORS ', 'stag, prod (Android productFlavors)');
        }
        for (final path in plannedFiles) {
          ui.itemCreated('$path (dry-run)');
        }
      }
      return ExitCode.success.code;
    }

    ui.section('📦 Creating New Project');
    ui.step('PROJECT ', projectName);
    ui.step('STATE   ', '${state.label} ${_stateIcon(state)}');
    ui.step('NETWORK ', network.label);
    if (nativeFlavors) {
      ui.step('FLAVORS ', 'stag, prod');
    }

    final generator = ProjectGenerator(
      ui: ui,
      state: state,
      network: network,
      stateVersion: (cmd['state-version'] as String?)?.trim(),
      force: cmd['force'] as bool,
      projectName: projectName,
      overwriteMain: true,
      overwriteWidgetTest: true,
      overwriteAnalysisOptions: true,
      nativeFlavors: nativeFlavors,
    );

    if (cmd['no-flutter-create'] == true) {
      if (!targetDir.existsSync()) {
        return _fail(
          jsonMode,
          ui,
          'Target directory does not exist: ${targetDir.path}',
          ExitCode.noInput.code,
        );
      }
      ui.warn('Skipping flutter create (scaffolding only).');
      await generator.scaffold(targetDir);
      final pubCode = await generator.pubGet(targetDir);
      if (pubCode != ExitCode.success.code) {
        return _fail(
          jsonMode,
          ui,
          'flutter pub get failed (exit $pubCode).',
          pubCode,
        );
      }
      if (state == StateManagement.bloc) {
        final codegenCode = await generator.buildRunner(targetDir);
        if (codegenCode != ExitCode.success.code) {
          return _fail(
            jsonMode,
            ui,
            'build_runner failed (exit $codegenCode).',
            codegenCode,
          );
        }
      }
      await generator.formatProject(targetDir);
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'create',
          'project': projectName,
          'targetDir': targetDir.path,
          'state': state.label,
          'network': network.label,
        });
      }
      return ExitCode.success.code;
    }

    final org = (cmd['org'] as String?)?.trim();
    final code = await generator.flutterCreate(projectName, basePath, org: org);
    if (code != ExitCode.success.code) {
      return _fail(jsonMode, ui, 'flutter create failed (exit $code).', code);
    }

    await generator.scaffold(targetDir);
    final pubCode = await generator.pubGet(targetDir);
    if (pubCode != ExitCode.success.code) {
      return _fail(
        jsonMode,
        ui,
        'flutter pub get failed (exit $pubCode).',
        pubCode,
      );
    }
    if (state == StateManagement.bloc) {
      final codegenCode = await generator.buildRunner(targetDir);
      if (codegenCode != ExitCode.success.code) {
        return _fail(
          jsonMode,
          ui,
          'build_runner failed (exit $codegenCode).',
          codegenCode,
        );
      }
    } else {
      ui.info('Build runner skipped (not required for ${state.label}).');
    }
    await generator.formatProject(targetDir);
    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'create',
        'project': projectName,
        'targetDir': targetDir.path,
        'state': state.label,
        'network': network.label,
      });
      return ExitCode.success.code;
    }
    ui.success('🎉 Project "$projectName" created successfully!');
    ui.info('✅ Android: Gradle configured (SDK 21-35, desugaring enabled)');
    ui.info(
      '✅ iOS: Podfile configured (deployment target 13.0+), Info.plist ready',
    );
    ui.nextSteps([
      'cd $projectName',
      'flutter run                    ← Launch your app',
      'arcle feature login            ← Add your first feature',
      'arcle configure-ai             ← Add AI agent context (optional)',
      'arcle review                   ← Pre-commit quality check',
      'code .                         ← Open in VS Code',
    ], projectPath: targetDir.path);
    return ExitCode.success.code;
  }

  int _fail(bool jsonMode, CliUi ui, String message, int exitCode) {
    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': false,
        'command': 'create',
        'error': message,
        'exitCode': exitCode,
      });
    } else {
      ui.error(message);
    }
    return exitCode;
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle create <project_name> [options]',
      '',
      'Options:',
      parser().usage,
    ].join('\n');
  }

  String _stateIcon(StateManagement state) {
    switch (state) {
      case StateManagement.bloc:
        return '🧱';
      case StateManagement.getx:
        return '✨';
      case StateManagement.riverpod:
        return '🌊';
    }
  }
}
