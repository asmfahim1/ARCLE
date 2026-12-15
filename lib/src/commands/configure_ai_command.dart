import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../state_management.dart';
import '../templates/ai/agent_templates.dart';
import '../templates/ai/claude_templates.dart';
import '../templates/ai/codex_templates.dart';
import '../templates/ai/gemini_templates.dart';
import '../templates/project_docs_templates.dart';
import '../templates/scripts/scripts_templates.dart';
import '../ui/cli_ui.dart';
import '../utils/arcle_config.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/pubspec_editor.dart';
import '../utils/state_picker.dart';

class ConfigureAiCommand {
  ConfigureAiCommand(this.console);

  final Console console;

  static ArgParser parser() {
    final p = ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addOption(
        'path',
        abbr: 'p',
        help: 'Path to the Flutter project (defaults to current directory)',
        defaultsTo: Directory.current.path,
      )
      ..addOption(
        'agent',
        abbr: 'a',
        allowed: const ['claude', 'codex', 'gemini', 'all'],
        help: 'Target AI agent (claude, codex, gemini, all)',
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        help: 'Prompt for missing selections',
        defaultsTo: true,
      )
      ..addFlag(
        'force',
        abbr: 'f',
        help: 'Overwrite existing AI config files',
        negatable: false,
      );
    return CliOptions.addOutputFlags(p);
  }

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final ui = CliUi(console);

    if (cmd['help'] == true) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'configure-ai',
          'usage': _usage(),
        });
      } else {
        console.line(_usage());
      }
      return ExitCode.success.code;
    }

    final targetDir = Directory(cmd['path'] as String);
    final force = cmd['force'] as bool;
    final interactive = (cmd['interactive'] as bool) && !jsonMode;
    final explicitAgent = (cmd['agent'] as String?)?.trim().toLowerCase();

    final pubspec = File(
      '${targetDir.path}${Platform.pathSeparator}pubspec.yaml',
    );
    if (!pubspec.existsSync()) {
      if (!jsonMode) {
        ui.error(
          'No pubspec.yaml found. Run from a Flutter project directory.',
        );
        ui.info('Usage: arcle configure-ai [--path <project_dir>]');
        return ExitCode.usage.code;
      }
      return CliOptions.fail(
        console,
        jsonMode: true,
        command: 'configure-ai',
        message: 'No pubspec.yaml found. Run from a Flutter project directory.',
        exitCode: ExitCode.usage.code,
      );
    }

    ui.section('AI Agent Configuration');

    final projectName = _readProjectName(pubspec);

    final config = ArcleConfig.readFrom(targetDir);
    final network = config?.network ?? NetworkClient.dio;
    var state = config?.state;
    if (state != null) {
      ui.info('Detected state management: ${state.label} (from arcle.yaml)');
    } else {
      ui.info('No arcle.yaml found. Please select your state management:');
      state = StatePicker(console).resolve(null, interactive: interactive);
      if (state == null) {
        return CliOptions.fail(
          console,
          jsonMode: jsonMode,
          command: 'configure-ai',
          message: 'No state management selected. Aborting.',
          exitCode: ExitCode.usage.code,
          onTextError: ui.error,
        );
      }
    }

    final aiDir = Directory('${targetDir.path}${Platform.pathSeparator}.ai');
    if (aiDir.existsSync() && !force) {
      ui.warn('.ai/ already exists. Use --force to overwrite.');
      ui.raw('');
    }

    final agentIndex = _resolveAgentIndex(
      explicitAgent,
      interactive: interactive,
      ui: ui,
    );

    if (agentIndex < 0 || agentIndex >= 4) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'configure-ai',
          'skipped': true,
        });
      } else {
        ui.info('AI configuration skipped.');
      }
      return ExitCode.success.code;
    }

    ui.section('Writing AI Config Files');
    ui.step('PROJECT ', projectName);
    ui.step('STATE   ', state.label);

    final writeClaude = agentIndex == 0 || agentIndex == 3;
    final writeCodex = agentIndex == 1 || agentIndex == 3;
    final writeGemini = agentIndex == 2 || agentIndex == 3;

    final files = <String, String>{
      'docs/PLAN.md': ProjectDocsTemplates.rootPlan(projectName),
      'docs/HISTORY.md': ProjectDocsTemplates.rootHistory(projectName),
      '.ai/settings.yaml': AgentTemplates.settingsYaml(state),
      '.ai/project-context.md': AgentTemplates.projectContext(
        projectName,
        state,
      ),
      '.ai/architecture-rules.md': AgentTemplates.architectureRules(state),
      '.ai/coding-rules.md': AgentTemplates.codingRules(state),
      '.ai/security-rules.md': AgentTemplates.securityRules(),
      '.ai/permissions.yaml': AgentTemplates.permissionsYaml(),
      'scripts/setup.sh': ScriptsTemplates.setupSh(),
      'scripts/setup.ps1': ScriptsTemplates.setupPs1(),
      'scripts/doctor.sh': ScriptsTemplates.doctorSh(),
      'scripts/doctor.ps1': ScriptsTemplates.doctorPs1(),
    };

    if (writeClaude) {
      files['.claude/CLAUDE.md'] = ClaudeTemplates.claudeMd(
        projectName,
        state,
        network,
      );
      files['.claude/settings.json'] = ClaudeTemplates.claudeSettings();
    }
    if (writeCodex) {
      files['.codex/CODEX.md'] = CodexTemplates.codexMd(projectName, state);
      files['.codex/settings.json'] = CodexTemplates.codexSettings(state);
    }
    if (writeGemini) {
      files['.gemini/GEMINI.md'] = GeminiTemplates.geminiMd(projectName, state);
      files['.gemini/settings.json'] = GeminiTemplates.geminiSettings(state);
    }

    _writeFiles(targetDir, files, force: force, ui: ui);

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'configure-ai',
        'project': projectName,
        'state': state.label,
        'agent': explicitAgent ?? 'all',
        'files': files.keys.toList()..sort(),
      });
    } else {
      ui.success('AI configuration complete!');
      console.line('');
      ui.info('Run arcle review --ai to use AI-powered code review.');
    }
    return ExitCode.success.code;
  }

  void _writeFiles(
    Directory targetDir,
    Map<String, String> files, {
    required bool force,
    required CliUi ui,
  }) {
    for (final entry in files.entries) {
      final relativePath = entry.key.replaceAll('/', Platform.pathSeparator);
      final file = File(
        '${targetDir.path}${Platform.pathSeparator}$relativePath',
      );
      if (file.existsSync() && !force) {
        ui.itemSkipped(entry.key);
        continue;
      }
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(entry.value);
      ui.itemCreated(entry.key);
    }
  }

  int _resolveAgentIndex(
    String? explicitAgent, {
    required bool interactive,
    required CliUi ui,
  }) {
    if (explicitAgent != null && explicitAgent.isNotEmpty) {
      return switch (explicitAgent) {
        'claude' => 0,
        'codex' => 1,
        'gemini' => 2,
        'all' => 3,
        _ => -1,
      };
    }
    if (!interactive) return 3;

    console.line('');
    ui.info('Select an AI agent to configure:');
    console.line('');
    console.line('  1. Claude Code   (.claude/ + .ai/)');
    console.line('  2. OpenAI Codex  (.codex/ + .ai/)');
    console.line('  3. Google Gemini (.gemini/ + .ai/)');
    console.line('  4. All three agents');
    console.line('  5. Skip');
    console.line('');
    final input = console.prompt('  Enter your choice (1-5): ')?.trim();
    return (int.tryParse(input ?? '') ?? 5) - 1;
  }

  String _readProjectName(File pubspec) {
    try {
      return PubspecEditor.readValue(pubspec.readAsStringSync(), 'name') ??
          'my_app';
    } catch (_) {
      return 'my_app';
    }
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle configure-ai [options]',
      '  arcle agent-init   [options]',
      '',
      'Configure AI agent context files for this Flutter project.',
      'Writes .ai/, .claude/, .codex/, or .gemini/ based on your selection.',
      '',
      'Options:',
      parser().usage,
      '',
      'Examples:',
      '  arcle configure-ai              # interactive wizard (run from project root)',
      '  arcle configure-ai --force      # overwrite existing config',
      '  arcle configure-ai --path ./my_app',
    ].join('\n');
  }
}
