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

/// Handles `arcle add locale <code>` and `arcle add loc <code>`.
///
/// On first call it creates the full localization infrastructure
/// (dart files + assets/langs/ directory + pubspec update).
/// On subsequent calls it adds the new locale to the existing files.
class AddCommand {
  AddCommand(this.console);

  final Console console;

  static ArgParser parser() {
    final localeParser = ArgParser()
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
    CliOptions.addOutputFlags(localeParser);

    final root = ArgParser()..addFlag('help', abbr: 'h', negatable: false);
    CliOptions.addOutputFlags(root);
    return root
      ..addCommand('locale', localeParser)
      ..addCommand('loc', localeParser); // short alias
  }

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final ui = CliUi(console);
    if (cmd['help'] == true || cmd.command == null) {
      if (jsonMode) {
        CliOptions.printJson(console, {
          'ok': true,
          'command': 'add',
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
        return _runAddLocale(cmd.command!);
      default:
        return CliOptions.fail(
          console,
          jsonMode: jsonMode,
          command: 'add',
          message: 'Unknown add subcommand: ${cmd.command!.name}',
          exitCode: ExitCode.usage.code,
          onTextError: ui.error,
        );
    }
  }

  // ─── Add locale ──────────────────────────────────────────────────────────

  Future<int> _runAddLocale(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final interactive = CliOptions.readBool(cmd, 'interactive');
    final ui = CliUi(console);
    final langCode = cmd.rest.isNotEmpty
        ? cmd.rest.first.trim().toLowerCase()
        : null;

    if (langCode == null || langCode.isEmpty) {
      if (!jsonMode) {
        ui.error('Missing locale code.');
        ui.info('Usage: arcle add locale <code>  (e.g. en, bn, fr, my)');
        return ExitCode.usage.code;
      }
      return CliOptions.fail(
        console,
        jsonMode: true,
        command: 'add locale',
        message: 'Missing locale code. Usage: arcle add locale <code>',
        exitCode: ExitCode.usage.code,
      );
    }

    if (!RegExp(r'^[a-z]{2,3}$').hasMatch(langCode)) {
      return CliOptions.fail(
        console,
        jsonMode: jsonMode,
        command: 'add locale',
        message:
            'Invalid locale code "$langCode". Use an ISO 639-1 two- or three-letter code.',
        exitCode: ExitCode.usage.code,
        onTextError: ui.error,
      );
    }

    final targetDir = Directory(cmd['path'] as String);
    if (!targetDir.existsSync()) {
      return CliOptions.fail(
        console,
        jsonMode: jsonMode,
        command: 'add locale',
        message: 'Project directory does not exist: ${targetDir.path}',
        exitCode: ExitCode.software.code,
        onTextError: ui.error,
      );
    }

    final config = ArcleConfig.readFrom(targetDir);
    final stateInput = cmd['state'] as String?;
    final force = cmd['force'] as bool;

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
        command: 'add locale',
        message:
            'No state management selected. Use --state bloc|getx|riverpod.',
        exitCode: ExitCode.usage.code,
        onTextError: ui.error,
      );
    }

    final country = LocalizationTemplates.countryCode(langCode);

    ui.section('Add Locale');
    ui.step('PATH    ', targetDir.path);
    ui.step('LOCALE  ', '$langCode  →  ${langCode}_$country');
    ui.step('STATE   ', state.label);

    final appStringsPath = _join(
      targetDir.path,
      'lib/core/localization/app_strings.dart',
    );
    final isFirstLocale = !File(appStringsPath).existsSync();

    if (isFirstLocale) {
      _createInfrastructure(
        targetDir: targetDir,
        state: state,
        langCode: langCode,
        country: country,
        force: force,
        ui: ui,
      );
    } else {
      _addLocaleToExisting(
        targetDir: targetDir,
        state: state,
        langCode: langCode,
        country: country,
        ui: ui,
      );
    }

    _createLocaleJson(targetDir, langCode, force, ui);
    _ensurePubspec(targetDir, ui);

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'add locale',
        'locale': langCode,
        'country': country,
        'state': state.label,
        'createdInfrastructure': isFirstLocale,
      });
    } else {
      ui.success('Locale "$langCode" added.');
      if (isFirstLocale) {
        ui.info(
          'Register AppLocalizations.delegate in your MaterialApp localizationsDelegates.',
        );
      }
    }
    return ExitCode.success.code;
  }

  // ─── Infrastructure creation (first locale) ───────────────────────────────

  void _createInfrastructure({
    required Directory targetDir,
    required StateManagement state,
    required String langCode,
    required String country,
    required bool force,
    required CliUi ui,
  }) {
    final locDir = Directory(_join(targetDir.path, 'lib/core/localization'));
    if (!locDir.existsSync()) locDir.createSync(recursive: true);

    _writeFile(
      _join(targetDir.path, 'lib/core/localization/app_strings.dart'),
      LocalizationTemplates.initialAppStrings(state, langCode, country),
      targetDir,
      force,
      ui,
    );

    if (state == StateManagement.getx) {
      _writeFile(
        _join(targetDir.path, 'lib/core/localization/getx_localization.dart'),
        LocalizationTemplates.initialGetxLocalization(langCode, country),
        targetDir,
        force,
        ui,
      );
    }
  }

  // ─── Add locale to existing infrastructure ────────────────────────────────

  void _addLocaleToExisting({
    required Directory targetDir,
    required StateManagement state,
    required String langCode,
    required String country,
    required CliUi ui,
  }) {
    final appStringsFile = File(
      _join(targetDir.path, 'lib/core/localization/app_strings.dart'),
    );

    if (appStringsFile.existsSync()) {
      final original = appStringsFile.readAsStringSync();

      if (original.contains("Locale('$langCode',")) {
        ui.itemSkipped(
          'lib/core/localization/app_strings.dart ($langCode already listed)',
        );
      } else {
        var updated = _insertSupportedLocale(original, langCode, country);
        if (state != StateManagement.getx) {
          updated = _updateIsSupported(updated, langCode, add: true);
        }
        appStringsFile.writeAsStringSync(updated);
        ui.itemUpdated('lib/core/localization/app_strings.dart');
      }
    }

    if (state == StateManagement.getx) {
      final getxFile = File(
        _join(targetDir.path, 'lib/core/localization/getx_localization.dart'),
      );
      if (getxFile.existsSync()) {
        final localeKey = '${langCode}_$country';
        final original = getxFile.readAsStringSync();
        if (original.contains("'$localeKey':")) {
          ui.itemSkipped(
            'lib/core/localization/getx_localization.dart ($localeKey already there)',
          );
        } else {
          getxFile.writeAsStringSync(
            _addGetxLocaleSection(original, langCode, country),
          );
          ui.itemUpdated('lib/core/localization/getx_localization.dart');
        }
      }
    }
  }

  // ─── JSON file ────────────────────────────────────────────────────────────

  void _createLocaleJson(
    Directory targetDir,
    String langCode,
    bool force,
    CliUi ui,
  ) {
    final langsDir = Directory(_join(targetDir.path, 'assets/langs'));
    if (!langsDir.existsSync()) langsDir.createSync(recursive: true);

    _writeFile(
      _join(targetDir.path, 'assets/langs/$langCode.json'),
      LocalizationTemplates.localeJson(langCode),
      targetDir,
      force,
      ui,
    );
  }

  // ─── pubspec ──────────────────────────────────────────────────────────────

  void _ensurePubspec(Directory targetDir, CliUi ui) {
    final pubspecFile = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) return;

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

  // ─── app_strings.dart modifiers ───────────────────────────────────────────

  String _insertSupportedLocale(
    String content,
    String langCode,
    String country,
  ) {
    final lines = content.split('\n');
    var inSupportedLocales = false;
    var insertBefore = -1;

    for (var i = 0; i < lines.length; i++) {
      if (lines[i].contains('supportedLocales')) inSupportedLocales = true;
      if (inSupportedLocales && lines[i].trim() == '];') {
        insertBefore = i;
        break;
      }
    }

    if (insertBefore == -1) return content;
    lines.insert(insertBefore, "    Locale('$langCode', '$country'),");
    return lines.join('\n');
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

  // ─── getx_localization.dart modifiers ────────────────────────────────────

  String _addGetxLocaleSection(
    String content,
    String langCode,
    String country,
  ) {
    // Insert the new section before the closing `      };`
    final lines = content.split('\n');
    var insertBefore = -1;
    for (var i = lines.length - 1; i >= 0; i--) {
      if (lines[i].trim() == '};') {
        insertBefore = i;
        break;
      }
    }
    if (insertBefore == -1) return content;

    final section = [
      "        '${langCode}_$country': {",
      "          'welcome': 'Welcome',",
      "          'login_title': 'Login',",
      "          'login_hint': 'Use your demo credentials to continue.',",
      "          'email': 'Email',",
      "          'password': 'Password',",
      "          'login': 'Login',",
      "          'settings': 'Settings',",
      "          'user_list': 'User List',",
      "          'retry': 'Retry',",
      "          'theme': 'Theme',",
      "          'dark_mode': 'Dark mode',",
      "          'language': 'Language',",
      "          // arcle:keys_$langCode",
      "        },",
    ];

    lines.insertAll(insertBefore, section);
    return lines.join('\n');
  }

  // ─── file helper ─────────────────────────────────────────────────────────

  void _writeFile(
    String fullPath,
    String content,
    Directory targetDir,
    bool force,
    CliUi ui,
  ) {
    final file = File(fullPath);
    final display = _relative(targetDir.path, fullPath);
    if (file.existsSync() && !force) {
      ui.itemSkipped(display);
      return;
    }
    file.writeAsStringSync(content);
    ui.itemCreated(display);
  }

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
      '  arcle add locale <code> [options]',
      '  arcle add loc <code>    [options]   (short form)',
      '',
      'Options:',
      '  -s, --state   bloc | getx | riverpod',
      '  -p, --path    Project directory (default: current)',
      '  -f, --force   Overwrite existing files',
      '',
      'Examples:',
      '  arcle add locale en',
      '  arcle add locale bn',
      '  arcle add locale my               # Myanmar/Burmese',
    ].join('\n');
  }
}
