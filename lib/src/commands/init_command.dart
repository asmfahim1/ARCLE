import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../generators/project_generator.dart';
import '../state_management.dart';
import '../ui/cli_ui.dart';
import '../utils/console.dart';
import '../utils/state_picker.dart';

class InitCommand {
  InitCommand(this.console);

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
        help: 'Directory of an existing Flutter project',
        defaultsTo: Directory.current.path,
      )
      ..addOption(
        'state-version',
        help:
            'Version constraint for the selected state package (default: any)',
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

    final targetDir = Directory(cmd['path'] as String);
    final projectName =
        targetDir.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ??
        'my_app';
    final generator = ProjectGenerator(
      ui: ui,
      state: state,
      network: network,
      stateVersion: (cmd['state-version'] as String?)?.trim(),
      force: cmd['force'] as bool,
      projectName: projectName,
    );

    ui.section('🛠️  Initializing Clean Architecture');
    ui.step('PATH    ', targetDir.path);
    ui.step('STATE   ', '${state.label} ${_stateIcon(state)}');
    ui.step('NETWORK ', network.label);
    await generator.scaffold(targetDir);
    ui.success('✨ Clean architecture scaffolded successfully!');
    ui.info(
      'Your project is now organized with data/domain/presentation layers.',
    );
    if (cmd['force'] != true) {
      ui.info(
        'If lib/main.dart was kept unchanged, update it to call bootstrap() from package:<your_app>/bootstrap.dart (or re-run with --force).',
      );
    }
    ui.info('✅ Android: Gradle configured (SDK 21-35, desugaring enabled)');
    ui.info(
      '✅ iOS: Podfile configured (deployment target 13.0+), Info.plist ready',
    );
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

  String _usage() {
    return [
      'Usage:',
      '  arcle init [options]',
      '',
      'Options:',
      parser().usage,
    ].join('\n');
  }
}
