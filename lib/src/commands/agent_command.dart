import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../state_management.dart';
import '../templates/ai/claude_templates.dart';
import '../templates/ai/codex_templates.dart';
import '../templates/ai/gemini_templates.dart';
import '../ui/cli_ui.dart';
import '../utils/arcle_config.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/identifier_validator.dart';
import '../utils/pubspec_editor.dart';

/// Supported agent names
const _supportedAgents = ['claude', 'codex', 'gemini', 'custom'];

class AgentCommand {
  AgentCommand(this.console);

  final Console console;

  static ArgParser _subParser() {
    final p = ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addOption('path', abbr: 'p', defaultsTo: Directory.current.path);
    return CliOptions.addOutputFlags(p);
  }

  static ArgParser parser() {
    final parser = ArgParser()..addFlag('help', abbr: 'h', negatable: false);
    CliOptions.addOutputFlags(parser);

    parser.addCommand('add', _subParser());
    parser.addCommand('remove', _subParser());
    parser.addCommand('switch', _subParser());
    parser.addCommand('list', _subParser());
    parser.addCommand('validate', _subParser());

    return parser;
  }

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final ui = CliUi(console);
    if (cmd['help'] == true || cmd.command == null) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'agent',
          'usage': _usage(),
        });
      } else {
        console.line(_usage());
      }
      return ExitCode.success.code;
    }

    final sub = cmd.command!;
    final subJsonMode = CliOptions.configureOutput(console, sub);
    switch (sub.name) {
      case 'add':
        return _runAdd(ui, sub, jsonMode: subJsonMode);
      case 'remove':
        return _runRemove(ui, sub, jsonMode: subJsonMode);
      case 'switch':
        return _runSwitch(ui, sub, jsonMode: subJsonMode);
      case 'list':
        return _runList(ui, sub, jsonMode: subJsonMode);
      case 'validate':
        return _runValidate(ui, sub, jsonMode: subJsonMode);
      default:
        final msg = 'Unknown agent subcommand: ${sub.name}';
        if (subJsonMode) {
          CliOptions.printJson(console, {'ok': false, 'error': msg});
        } else {
          ui.error(msg);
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

  Future<int> _runAdd(
    CliUi ui,
    ArgResults cmd, {
    required bool jsonMode,
  }) async {
    if (cmd.rest.isEmpty) {
      if (!jsonMode) {
        ui.error('Missing agent name.');
        ui.info('Usage: arcle agent add <agent>');
        ui.info('Supported agents: ${_supportedAgents.join(', ')}');
        return ExitCode.usage.code;
      }
      return _fail(
        jsonMode,
        ui,
        'Missing agent name. Supported agents: ${_supportedAgents.join(', ')}',
        ExitCode.usage.code,
      );
    }

    final agentName = cmd.rest.first.trim().toLowerCase();
    final targetDir = Directory(cmd['path'] as String);

    if (!_isValidAgent(agentName)) {
      if (!jsonMode) {
        ui.error('Unknown agent: $agentName');
        ui.info('Supported agents: ${_supportedAgents.join(', ')}');
        return ExitCode.usage.code;
      }
      return _fail(
        jsonMode,
        ui,
        'Unknown agent "$agentName". Supported: ${_supportedAgents.join(', ')}',
        ExitCode.usage.code,
      );
    }

    ui.section('🤖 Adding AI Agent');
    ui.step('AGENT   ', agentName);

    _generateAgentConfig(ui, targetDir, agentName);

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'agent add',
        'agent': agentName,
        'directory': _agentDir(agentName),
      });
    } else {
      ui.success('Agent "$agentName" configured.');
      ui.info(
        'Review the generated files in .'
        '${Platform.pathSeparator}${_agentDir(agentName).replaceFirst('.', '')}'
        '${Platform.pathSeparator}',
      );
    }
    return ExitCode.success.code;
  }

  Future<int> _runRemove(
    CliUi ui,
    ArgResults cmd, {
    required bool jsonMode,
  }) async {
    if (cmd.rest.isEmpty) {
      return _fail(
        jsonMode,
        ui,
        'Missing agent name. Usage: arcle agent remove <agent>',
        ExitCode.usage.code,
      );
    }

    final agentName = cmd.rest.first.trim().toLowerCase();
    if (!_isValidAgent(agentName)) {
      return _fail(
        jsonMode,
        ui,
        'Unknown agent "$agentName". Supported agents: ${_supportedAgents.join(', ')}',
        ExitCode.usage.code,
      );
    }

    final targetDir = Directory(cmd['path'] as String);
    final dirName = _agentDir(agentName);
    final agentDir = Directory(
      '${targetDir.path}${Platform.pathSeparator}$dirName',
    );
    if (!IdentifierValidator.isWithinBase(targetDir, agentDir)) {
      return _fail(
        jsonMode,
        ui,
        'Target path escapes project root: ${agentDir.path}',
        ExitCode.usage.code,
      );
    }

    if (!agentDir.existsSync()) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'agent remove',
          'agent': agentName,
          'removed': false,
        });
      } else {
        ui.warn('Agent directory $dirName/ not found — nothing to remove.');
      }
      return ExitCode.success.code;
    }

    ui.section('🗑️  Removing AI Agent');
    ui.step('AGENT   ', agentName);
    agentDir.deleteSync(recursive: true);
    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'agent remove',
        'agent': agentName,
        'directory': dirName,
        'removed': true,
      });
    } else {
      ui.success('Agent "$agentName" removed.');
    }
    return ExitCode.success.code;
  }

  Future<int> _runSwitch(
    CliUi ui,
    ArgResults cmd, {
    required bool jsonMode,
  }) async {
    if (cmd.rest.isEmpty) {
      return _fail(
        jsonMode,
        ui,
        'Missing agent name. Usage: arcle agent switch <agent>',
        ExitCode.usage.code,
      );
    }

    final agentName = cmd.rest.first.trim().toLowerCase();
    final targetDir = Directory(cmd['path'] as String);
    final settingsFile = File(
      '${targetDir.path}${Platform.pathSeparator}.ai'
      '${Platform.pathSeparator}settings.yaml',
    );

    if (!settingsFile.existsSync()) {
      return _fail(
        jsonMode,
        ui,
        '.ai/settings.yaml not found. Run "arcle ai init" first.',
        ExitCode.software.code,
      );
    }

    if (!_isValidAgent(agentName)) {
      return _fail(
        jsonMode,
        ui,
        'Unknown agent: $agentName',
        ExitCode.usage.code,
      );
    }

    ui.section('🔄 Switching Active Agent');
    ui.step('AGENT   ', agentName);

    var content = settingsFile.readAsStringSync();
    // Update or add active_agent field
    if (content.contains('active_agent:')) {
      content = content.replaceAll(
        RegExp(r'active_agent:.*'),
        'active_agent: $agentName',
      );
    } else {
      content += '\nactive_agent: $agentName\n';
    }
    settingsFile.writeAsStringSync(content);
    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'agent switch',
        'agent': agentName,
      });
    } else {
      ui.success('Active agent set to "$agentName".');
    }
    return ExitCode.success.code;
  }

  Future<int> _runList(
    CliUi ui,
    ArgResults cmd, {
    required bool jsonMode,
  }) async {
    final targetDir = Directory(cmd['path'] as String);
    ui.section('🤖 Configured AI Agents');

    final configured = <Map<String, String>>[];
    for (final agent in _supportedAgents) {
      final dirName = _agentDir(agent);
      final dir = Directory(
        '${targetDir.path}${Platform.pathSeparator}$dirName',
      );
      if (dir.existsSync()) {
        configured.add({'agent': agent, 'directory': dirName});
        ui.success('$agent — configured ($dirName/)');
      }
    }

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'agent list',
        'agents': configured,
      });
    } else if (configured.isEmpty) {
      ui.info('No agents configured yet.');
      ui.info('Run "arcle agent add <agent>" to add one.');
    }

    return ExitCode.success.code;
  }

  Future<int> _runValidate(
    CliUi ui,
    ArgResults cmd, {
    required bool jsonMode,
  }) async {
    final targetDir = Directory(cmd['path'] as String);
    ui.section('✅ Validating Agent Configurations');

    final aiDir = Directory('${targetDir.path}${Platform.pathSeparator}.ai');
    if (!aiDir.existsSync()) {
      return _fail(
        jsonMode,
        ui,
        '.ai/ directory not found. Run "arcle ai init" first.',
        ExitCode.software.code,
      );
    }

    var passed = true;
    final requiredAiFiles = [
      '.ai/settings.yaml',
      '.ai/project-context.md',
      '.ai/architecture-rules.md',
      '.ai/coding-rules.md',
      '.ai/security-rules.md',
      '.ai/permissions.yaml',
    ];

    for (final rel in requiredAiFiles) {
      final norm = rel.replaceAll('/', Platform.pathSeparator);
      final file = File('${targetDir.path}${Platform.pathSeparator}$norm');
      if (file.existsSync()) {
        ui.success('$rel — OK');
      } else {
        passed = false;
        ui.warn('$rel — missing');
      }
    }

    // Check agent instruction files and stale legacy files
    final agentInstructionMap = {
      'claude': '.claude/CLAUDE.md',
      'codex': '.codex/CODEX.md',
      'gemini': '.gemini/GEMINI.md',
      'custom': '.custom-agent/instructions.md',
    };

    for (final entry in agentInstructionMap.entries) {
      final agentDirName = entry.key == 'custom'
          ? '.custom-agent'
          : '.${entry.key}';
      final agentDir = Directory(
        '${targetDir.path}${Platform.pathSeparator}$agentDirName',
      );
      if (agentDir.existsSync()) {
        final norm = entry.value.replaceAll('/', Platform.pathSeparator);
        final file = File('${targetDir.path}${Platform.pathSeparator}$norm');
        if (file.existsSync()) {
          ui.success('${entry.value} — OK');
          if (entry.key != 'custom') {
            final content = file.readAsStringSync();
            if (!content.contains('.ai/architecture-rules.md') ||
                !content.contains('.ai/coding-rules.md')) {
              passed = false;
              ui.warn(
                '${entry.value} is missing references to mandatory .ai/ shared rules',
              );
            }
          }
        } else {
          passed = false;
          ui.warn('${entry.value} — missing');
        }
      }
    }

    // Check for stale legacy Codex instruction file
    final staleCodex = File(
      '${targetDir.path}${Platform.pathSeparator}.codex${Platform.pathSeparator}instructions.md',
    );
    if (staleCodex.existsSync()) {
      ui.warn(
        '.codex/instructions.md is stale/deprecated. Rename or migrate to .codex/CODEX.md',
      );
    }

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': passed,
        'command': 'agent validate',
      });
      return passed ? ExitCode.success.code : ExitCode.software.code;
    }

    if (passed) {
      ui.success('All agent configurations are valid.');
    } else {
      ui.error('Some configuration files are missing. Run "arcle ai init".');
      return ExitCode.software.code;
    }
    return ExitCode.success.code;
  }

  void _generateAgentConfig(CliUi ui, Directory targetDir, String agentName) {
    final config = ArcleConfig.readFrom(targetDir);
    final state = config?.state ?? StateManagement.bloc;
    final network = config?.network ?? NetworkClient.dio;
    final pubspec = File(
      '${targetDir.path}${Platform.pathSeparator}pubspec.yaml',
    );
    final projectName = pubspec.existsSync()
        ? (PubspecEditor.readValue(pubspec.readAsStringSync(), 'name') ??
              'my_app')
        : 'my_app';

    switch (agentName) {
      case 'claude':
        _writeFile(
          ui,
          targetDir,
          '.claude/CLAUDE.md',
          ClaudeTemplates.claudeMd(projectName, state, network),
        );
        _writeFile(
          ui,
          targetDir,
          '.claude/settings.json',
          ClaudeTemplates.claudeSettings(),
        );
        break;
      case 'codex':
        _writeFile(
          ui,
          targetDir,
          '.codex/CODEX.md',
          CodexTemplates.codexMd(projectName, state),
        );
        _writeFile(
          ui,
          targetDir,
          '.codex/settings.json',
          CodexTemplates.codexSettings(state),
        );
        break;
      case 'gemini':
        _writeFile(
          ui,
          targetDir,
          '.gemini/GEMINI.md',
          GeminiTemplates.geminiMd(projectName, state),
        );
        _writeFile(
          ui,
          targetDir,
          '.gemini/settings.json',
          GeminiTemplates.geminiSettings(state),
        );
        break;
      case 'custom':
        _writeFile(
          ui,
          targetDir,
          '.custom-agent/instructions.md',
          _customPlaceholder(),
        );
        _writeFile(
          ui,
          targetDir,
          '.custom-agent/settings.json',
          _customSettingsPlaceholder(),
        );
        break;
    }
  }

  void _writeFile(CliUi ui, Directory base, String relative, String content) {
    final norm = relative.replaceAll('/', Platform.pathSeparator);
    final file = File('${base.path}${Platform.pathSeparator}$norm');
    file.parent.createSync(recursive: true);
    if (!file.existsSync()) {
      file.writeAsStringSync(content);
      ui.itemCreated(relative);
    } else {
      ui.itemSkipped(relative);
    }
  }

  String _agentDir(String agent) => switch (agent) {
    'claude' => '.claude',
    'codex' => '.codex',
    'gemini' => '.gemini',
    _ => '.custom-agent',
  };

  bool _isValidAgent(String name) => _supportedAgents.contains(name);

  String _customPlaceholder() => '''# Custom Agent Instructions
# Generated by arcle agent add custom.
# Edit this file to provide your custom AI agent with project instructions.
# See .ai/ directory for architecture and coding rules.

Read .ai/project-context.md, .ai/architecture-rules.md, .ai/coding-rules.md, and .ai/security-rules.md.
''';

  String _customSettingsPlaceholder() => '''{
  "endpoint": "https://your-custom-agent-endpoint.com/v1",
  "model": "your-model-name",
  "context_files": [
    ".ai/settings.yaml",
    ".ai/project-context.md",
    ".ai/architecture-rules.md",
    ".ai/coding-rules.md",
    ".ai/security-rules.md"
  ]
}
''';

  String _usage() {
    return [
      'Usage:',
      '  arcle agent <subcommand> [options]',
      '',
      'Subcommands:',
      '  add <agent>      Add an AI agent (claude, codex, gemini, custom)',
      '  remove <agent>   Remove an AI agent configuration',
      '  switch <agent>   Set the active AI agent in .ai/settings.yaml',
      '  list             List all configured AI agents',
      '  validate         Validate agent configuration files',
      '',
      'Examples:',
      '  arcle agent add claude',
      '  arcle agent add gemini',
      '  arcle agent list',
      '  arcle agent switch claude',
      '  arcle agent validate',
    ].join('\n');
  }
}
