import 'package:args/args.dart';
import 'package:io/io.dart';
import 'commands/add_command.dart';
import 'commands/agent_command.dart';
import 'commands/ai_command.dart';
import 'commands/auto_gen_di_command.dart';
import 'commands/build_command.dart';
import 'commands/ci_command.dart';
import 'commands/configure_ai_command.dart';
import 'commands/create_command.dart';
import 'commands/delete_command.dart';
import 'commands/doctor_command.dart';
import 'commands/feature_command.dart';
import 'commands/gen_di_command.dart';
import 'commands/gen_doc_command.dart';
import 'commands/history_command.dart';
import 'commands/init_command.dart';
import 'commands/localization_command.dart';
import 'commands/organize_command.dart';
import 'commands/review_command.dart';
import 'commands/upgrade_command.dart';
import 'commands/verify_command.dart';
import 'ui/cli_ui.dart';
import 'utils/cli_options.dart';
import 'utils/command_suggester.dart';
import 'utils/console.dart';
import 'utils/first_run.dart';
import 'utils/version.dart';

class Cli {
  Cli({Console? console}) : _console = console;

  final Console? _console;

  Future<int> run(List<String> args) async {
    final console = _console ?? Console();
    final ui = CliUi(console);
    final parser = _buildParser();
    final normalizedArgs = _normalizeArgs(args);

    final isJsonGlobal = args.contains('--json');
    final isQuietGlobal = args.contains('--quiet') || isJsonGlobal;
    console.jsonOutput = isJsonGlobal;
    console.quietOutput = isQuietGlobal;

    late ArgResults results;
    try {
      results = parser.parse(normalizedArgs);
    } on ArgParserException catch (e) {
      if (isJsonGlobal) {
        CliOptions.printJson(console, {'ok': false, 'error': e.message});
      } else {
        ui.error(e.message);
        console.line('');
        ui.info('Run ${console.bold('arcle --help')} for usage information.');
      }
      return ExitCode.usage.code;
    }

    if (results['version'] == true) {
      if (isJsonGlobal) {
        CliOptions.printJson(console, {
          'name': 'arcle',
          'version': arcleVersion,
        });
      } else {
        console.line('ARCLE CLI v$arcleVersion');
      }
      return ExitCode.success.code;
    }

    if (results['help'] == true) {
      if (isJsonGlobal) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'help',
          'version': arcleVersion,
          'usage': _usage(parser),
        });
      } else {
        console.line(_usage(parser));
      }
      return ExitCode.success.code;
    }

    if (results.command == null) {
      if (results.rest.isNotEmpty) {
        final unknown = results.rest.first;
        final suggestion = CommandSuggester().suggest(unknown, _commandNames());
        if (isJsonGlobal) {
          CliOptions.printJson(console, {
            'ok': false,
            'error': 'Unknown command: $unknown',
            if (suggestion != null) 'suggestion': suggestion,
          });
        } else {
          ui.error('Unknown command: $unknown');
          if (suggestion != null) {
            ui.info('Did you mean: ${console.bold('arcle $suggestion')}?');
          }
          console.line('');
          ui.info(
            'Run ${console.bold('arcle --help')} to see available commands.',
          );
        }
        return ExitCode.usage.code;
      }
      if (isJsonGlobal) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'help',
          'version': arcleVersion,
          'usage': _usage(parser),
        });
        return ExitCode.success.code;
      }
      FirstRunTracker(
        ui,
      ).greetOnce(interactive: results['interactive'] == true);
      console.line(_usage(parser));
      return ExitCode.success.code;
    }

    final isNonInteractive =
        results['interactive'] == false ||
        args.contains('--no-interactive') ||
        isJsonGlobal ||
        isQuietGlobal;
    FirstRunTracker(ui).greetOnce(interactive: !isNonInteractive);

    final cmd = results.command!;
    switch (cmd.name) {
      case 'create':
        return CreateCommand(console).run(cmd);
      case 'init':
        return InitCommand(console).run(cmd);
      case 'feature':
        return FeatureCommand(console).run(cmd);
      case 'doctor':
        return DoctorCommand(console).run(cmd);
      case 'auto-gen-di':
      case 'auto_gen_di':
        return AutoGenDiCommand(console).run(cmd);
      case 'gen-di':
        return GenDiCommand(console).run(cmd);
      case 'build':
        return BuildCommand(console).run(cmd);
      case 'gen-doc':
        return GenDocCommand(console).run(cmd);
      case 'verify':
        return VerifyCommand(console).run(cmd);
      case 'configure-ai':
        return ConfigureAiCommand(console).run(cmd);
      case 'ai':
        return AiCommand(console).run(cmd);
      case 'agent':
        return AgentCommand(console).run(cmd);
      case 'review':
        return ReviewCommand(console).run(cmd);
      case 'organize':
        return OrganizeCommand(console).run(cmd);
      case 'ci':
        return CiCommand(console).run(cmd);
      case 'add':
        return AddCommand(console).run(cmd);
      case 'delete':
        return DeleteCommand(console).run(cmd);
      case 'localization':
        return LocalizationCommand(console).run(cmd);
      case 'history':
        return HistoryCommand(console).run(cmd);
      case 'upgrade':
        return UpgradeCommand(console).run(cmd);
      default:
        ui.error('Unknown command: ${cmd.name}');
        return ExitCode.usage.code;
    }
  }

  List<String> _normalizeArgs(List<String> args) {
    if (args.isEmpty) return args;

    const shortcutAliases = <String, List<String>>{
      '--b--r': ['build', 'apk', '--release'],
      '--b--d': ['build', 'apk', '--debug'],
    };
    const commandAliases = <String, String>{
      'new': 'create',
      'setup': 'init',
      'feat': 'feature',
      'health': 'doctor',
      'autodi': 'auto-gen-di',
      'di': 'gen-di',
      'b': 'build',
      'docs': 'gen-doc',
      'ver': 'verify',
      'audit': 'review',
      'agent-init': 'configure-ai',
      'del': 'delete',
      'l10n': 'localization',
    };

    final shortcutReplacement = shortcutAliases[args.first];
    if (shortcutReplacement != null) {
      return [...shortcutReplacement, ...args.skip(1)];
    }

    if (args.first == '-r') {
      return ['review', ...args.skip(1)];
    }

    final normalized = List<String>.from(args);
    final firstTokenIndex = normalized.indexWhere(
      (token) => !token.startsWith('-'),
    );
    if (firstTokenIndex != -1) {
      final commandReplacement = commandAliases[normalized[firstTokenIndex]];
      if (commandReplacement != null) {
        normalized[firstTokenIndex] = commandReplacement;
      }
    }

    return normalized;
  }

  ArgParser _buildParser() {
    final parser = ArgParser()
      ..addFlag(
        'help',
        abbr: 'h',
        negatable: false,
        help: 'Show this help message',
      )
      ..addFlag(
        'version',
        abbr: 'v',
        negatable: false,
        help: 'Print ARCLE CLI version',
      )
      ..addFlag(
        'json',
        negatable: false,
        help: 'Emit machine-readable JSON output',
      )
      ..addFlag(
        'quiet',
        negatable: false,
        help: 'Suppress decorative progress output',
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        defaultsTo: true,
        help: 'Prompt for missing values (use --no-interactive for CI)',
      );
    parser.addCommand('create', CreateCommand.parser());
    parser.addCommand('init', InitCommand.parser());
    parser.addCommand('feature', FeatureCommand.parser());
    parser.addCommand('doctor', DoctorCommand.parser());
    parser.addCommand('auto-gen-di', AutoGenDiCommand.parser());
    parser.addCommand('auto_gen_di', AutoGenDiCommand.parser());
    parser.addCommand('gen-di', GenDiCommand.parser());
    parser.addCommand('build', BuildCommand.parser());
    parser.addCommand('gen-doc', GenDocCommand.parser());
    parser.addCommand('verify', VerifyCommand.parser());
    parser.addCommand('configure-ai', ConfigureAiCommand.parser());
    parser.addCommand('ai', AiCommand.parser());
    parser.addCommand('agent', AgentCommand.parser());
    parser.addCommand('review', ReviewCommand.parser());
    parser.addCommand('organize', OrganizeCommand.parser());
    parser.addCommand('ci', CiCommand.parser());
    parser.addCommand('add', AddCommand.parser());
    parser.addCommand('delete', DeleteCommand.parser());
    parser.addCommand('localization', LocalizationCommand.parser());
    parser.addCommand('history', HistoryCommand.parser());
    parser.addCommand('upgrade', UpgradeCommand.parser());
    return parser;
  }

  List<String> _commandNames() {
    return [
      'create',
      'new',
      'init',
      'setup',
      'feature',
      'feat',
      'doctor',
      'health',
      'auto-gen-di',
      'auto_gen_di',
      'autodi',
      'gen-di',
      'di',
      'build',
      'b',
      'gen-doc',
      'docs',
      'verify',
      'ver',
      'configure-ai',
      'agent-init',
      'ai',
      'agent',
      'review',
      'audit',
      'organize',
      'ci',
      'add',
      'delete',
      'del',
      'localization',
      'l10n',
      'history',
      'upgrade',
    ];
  }

  String _usage(ArgParser parser) {
    final versionLine = 'ARCLE Version : $arcleVersion'.padRight(49);
    return [
      '',
      '  ╔══════════════════════════════════════════════════════════╗',
      '  ║   🚀  $versionLine  ║',
      '  ║   Build production-ready Flutter apps with ease          ║',
      '  ╚══════════════════════════════════════════════════════════╝',
      '',
      '  USAGE',
      '    arcle <command> [options]',
      '',
      '  COMMANDS',
      '    📦  create <name>      Create a new Flutter project + clean architecture',
      '         alias: new',
      '    🔧  init               Scaffold clean architecture in existing project',
      '         alias: setup',
      '    ✨  feature <name>     Generate a feature (data/domain/presentation)',
      '         alias: feat',
      '    🩺  doctor             Validate project health and safe repairs',
      '         alias: health',
      '    🔄  auto-gen-di        Auto-gen DI + dependencies + build_runner (complete)',
      '         alias: autodi',
      '    🔧  gen-di             Generate DI files only (manual control)',
      '         alias: di',
      '    🔨  build              Build APK, AppBundle, or iOS IPA (debug or release)',
      '         alias: b',
      '    📚  gen-doc            Generate architecture documentation (.docx / .tex)',
      '         alias: docs',
      '    ✅  verify             Run analyze/test/codegen/16KB/structure checks',
      '         alias: ver',
      '    ⚙️   configure-ai       Add AI agent context to an existing project',
      '         alias: agent-init',
      '    🤖  ai                 Manage shared .ai/ configuration (init/sync/validate/doctor)',
      '    🤖  agent              Manage AI agent adapters (add/remove/switch/list/validate)',
      '    🔍  review             Pre-commit quality gate (analyze, format, missing tests, AI)',
      '         alias: audit, -r',
      '    🧹  organize imports   Organize full package imports',
      '    🚀  ci add <target>    Add a CI/CD pipeline (github, gitlab)',
      '    🌍  add locale <c>     Add a locale to the project',
      '    🗑️   delete             Remove a feature module or locale cleanly',
      '         alias: del',
      '    🌐  localization       Bulk add or remove localization (alias: l10n)',
      '    📝  history add        Log AI/human work to docs/HISTORY.md',
      '    ⬆️   upgrade            Upgrade an existing ARCLE project to v$arcleVersion',
      '',
      '  DI COMMAND DIFFERENCES',
      '    ─────────────────────────────────────────────────────────────',
      '    gen-di      → Generates DI files only (you control pub get & build)',
      '    auto-gen-di → Full workflow: DI + pub get + build_runner (one-shot)',
      '    ─────────────────────────────────────────────────────────────',
      '',
      '  STATE MANAGEMENT OPTIONS',
      '    🧱  BLoC       Business Logic Component, predictable state',
      '    ⚡  GetX       Lightweight, reactive, no boilerplate',
      '    🌊  Riverpod   Type-safe, no context needed',
      '',
      '  GLOBAL OPTIONS',
      parser.usage,
      '',
      '  EXAMPLES',
      '    arcle create my_app                  # Prompt selects state and network',
      '    arcle create my_app --state bloc     # Explicit state (CI/CD)',
      '    arcle feature payments               # Generate a feature',
      '    arcle configure-ai                   # Add AI agent context after create',
      '    arcle review                         # Pre-commit check + coverage + AI review',
      '    arcle -r --skip-ai                   # Pre-commit check without AI review',
      '    arcle organize imports               # Organize package imports',
      '    arcle build apk --release            # Build release APK',
      '    arcle verify --full                  # Run all structural and 16 KB checks',
      '    arcle ci add github                  # Add a GitHub Actions pipeline',
      '    arcle ci add gitlab --coverage       # Add a GitLab CI pipeline with coverage',
      '    arcle add locale bn                  # Add a locale',
      '    arcle delete locale bn               # Remove a locale',
      '    arcle history add --summary "Fixed login" --agent claude',
      '                                         # Log work to docs/HISTORY.md',
      '',
      '  DI COMMAND EXAMPLES',
      '    arcle gen-di                         # Quick DI update (manual build)',
      '    arcle auto-gen-di                    # Complete setup (auto pub get + build)',
      '    arcle di --state bloc                # Explicit state + quick DI only',
      '    arcle autodi --force                 # Rebuild everything (auto-gen with force)',
      '',
      '  💡 TIP: Use --state bloc/getx/riverpod in CI/CD for explicit configuration',
      '',
    ].join('\n');
  }
}
