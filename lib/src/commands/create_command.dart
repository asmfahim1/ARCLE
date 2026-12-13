import 'dart:io';
import 'package:arcle/src/state_management.dart';
import 'package:args/args.dart';
import 'package:io/io.dart';

import '../generators/project_generator.dart';
import '../ui/cli_ui.dart';
import '../utils/console.dart';
import '../utils/identifier_validator.dart';
import '../utils/state_picker.dart';

class CreateCommand {
  CreateCommand(this.console);

  final Console console;

  static ArgParser parser() {
    return ArgParser()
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
  }

  Future<int> run(ArgResults cmd) async {
    final ui = CliUi(console);
    if (cmd['help'] == true) {
      console.line(_usage());
      return ExitCode.success.code;
    }

    if (cmd.rest.isEmpty) {
      ui.error('Missing project name.');
      ui.info('Usage: arcle create <project_name>');
      ui.info('Example: arcle create my_awesome_app');
      console.line('');
      return ExitCode.usage.code;
    }

    final projectName = cmd.rest.first.trim();
    final validationError = IdentifierValidator.validatePackageName(
      projectName,
    );
    if (validationError != null) {
      ui.error(validationError);
      return ExitCode.usage.code;
    }

    final basePath = Directory(cmd['path'] as String);
    final targetDir = Directory(
      '${basePath.path}${Platform.pathSeparator}$projectName',
    );
    if (!IdentifierValidator.isWithinBase(basePath, targetDir)) {
      ui.error('Target path escapes base directory: ${targetDir.path}');
      return ExitCode.usage.code;
    }

    final state = StatePicker(
      console,
    ).resolve(cmd['state'] as String?, interactive: cmd['interactive'] as bool);
    if (state == null) {
      ui.error('No state management selected.');
      ui.info('Run with --state bloc|getx|riverpod to be explicit.');
      return ExitCode.usage.code;
    }

    final network = NetworkPicker(console).resolve(
      cmd['network'] as String?,
      interactive: cmd['interactive'] as bool,
    );

    ui.section('📦 Creating New Project');
    ui.step('PROJECT ', projectName);
    ui.step('STATE   ', '${state.label} ${_stateIcon(state)}');
    ui.step('NETWORK ', network.label);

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
    );

    if (cmd['no-flutter-create'] == true) {
      if (!targetDir.existsSync()) {
        ui.error('Target directory does not exist: ${targetDir.path}');
        return ExitCode.noInput.code;
      }
      ui.warn('Skipping flutter create (scaffolding only).');
      await generator.scaffold(targetDir);
      final pubCode = await generator.pubGet(targetDir);
      if (pubCode != ExitCode.success.code) {
        return pubCode;
      }
      if (state == StateManagement.bloc) {
        final codegenCode = await generator.buildRunner(targetDir);
        if (codegenCode != ExitCode.success.code) {
          return codegenCode;
        }
      }
      await generator.formatProject(targetDir);
      return ExitCode.success.code;
    }

    final org = (cmd['org'] as String?)?.trim();
    final code = await generator.flutterCreate(projectName, basePath, org: org);
    if (code != ExitCode.success.code) {
      return code;
    }

    await generator.scaffold(targetDir);
    final pubCode = await generator.pubGet(targetDir);
    if (pubCode != ExitCode.success.code) {
      return pubCode;
    }
    if (state == StateManagement.bloc) {
      final codegenCode = await generator.buildRunner(targetDir);
      if (codegenCode != ExitCode.success.code) {
        return codegenCode;
      }
    } else {
      ui.info('Build runner skipped (not required for ${state.label}).');
    }
    await generator.formatProject(targetDir);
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
