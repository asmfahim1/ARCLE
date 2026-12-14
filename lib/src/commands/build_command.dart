import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../generators/platform_config_patcher.dart';
import '../ui/cli_ui.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/process_runner.dart';
import '../utils/pubspec_editor.dart';

class BuildCommand {
  BuildCommand(
    this.console, {
    ProcessRunner? processRunner,
    bool? isMacOSOverride,
  }) : _processRunner = processRunner ?? const SystemProcessRunner(),
       _isMacOS = isMacOSOverride ?? Platform.isMacOS;

  final Console console;
  final ProcessRunner _processRunner;
  final bool _isMacOS;

  static ArgParser _targetParser() {
    final p = ArgParser()
      ..addFlag(
        'release',
        abbr: 'r',
        help: 'Build in release mode',
        negatable: false,
      )
      ..addFlag(
        'debug',
        abbr: 'd',
        help: 'Build in debug mode',
        negatable: false,
      )
      ..addOption(
        'env',
        help: 'Build environment passed as --dart-define=FLAVOR',
        allowed: const ['prod', 'stag', 'local'],
      )
      ..addOption(
        'version-name',
        help: 'Override Flutter --build-name / Android versionName',
      )
      ..addOption(
        'version-code',
        help: 'Override Flutter --build-number / Android versionCode',
      )
      ..addFlag(
        'persist-version',
        help: 'Persist overridden version into pubspec.yaml',
        negatable: false,
      )
      ..addFlag(
        'prompt-version',
        help: 'Prompt to customize version interactively',
        negatable: false,
      )
      ..addOption(
        'path',
        abbr: 'p',
        help: 'Directory of a Flutter project',
        defaultsTo: Directory.current.path,
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        help: 'Prompt for any missing values',
        defaultsTo: true,
      );
    return CliOptions.addOutputFlags(p);
  }

  static ArgParser _ipaTargetParser() {
    return _targetParser()..addOption(
      'export-options-plist',
      help: 'Path to ExportOptions.plist passed to flutter build ipa',
    );
  }

  static ArgParser parser() {
    return ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addCommand('apk', _targetParser())
      ..addCommand('appbundle', _targetParser())
      ..addCommand('ipa', _ipaTargetParser());
  }

  Future<int> run(ArgResults cmd) async {
    final ui = CliUi(console);
    if (cmd['help'] == true) {
      console.line(_usage());
      return ExitCode.success.code;
    }

    final target = cmd.command?.name;
    if (target != 'apk' && target != 'appbundle' && target != 'ipa') {
      const msg = 'Missing build target.';
      if (console.jsonOutput) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
        ui.info('Usage: arcle build <apk|appbundle|ipa> [--release | --debug]');
      }
      return ExitCode.usage.code;
    }

    final buildCmd = cmd.command!;
    final jsonMode = CliOptions.configureOutput(console, buildCmd);
    final interactive = (buildCmd['interactive'] as bool) && !jsonMode;
    final isRelease = buildCmd['release'] as bool;
    final isDebug = buildCmd['debug'] as bool;
    final env = buildCmd['env'] as String?;
    final versionName = (buildCmd['version-name'] as String?)?.trim();
    final versionCode = (buildCmd['version-code'] as String?)?.trim();
    final persistVersion = buildCmd['persist-version'] as bool;
    final promptVersion = buildCmd['prompt-version'] as bool;
    final exportPlist = target == 'ipa'
        ? (buildCmd['export-options-plist'] as String?)?.trim()
        : null;

    if (target == 'ipa' && !_isMacOS) {
      const msg = 'iOS IPA builds require macOS and Xcode tooling.';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.unavailable.code;
    }

    if (target == 'ipa' && isDebug) {
      const msg = 'IPA builds require release mode; omit --debug.';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.usage.code;
    }

    List<String> modes;
    if (isRelease && isDebug) {
      const msg = 'Cannot specify both --release and --debug.';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.usage.code;
    } else if (isRelease || target == 'ipa') {
      modes = ['release'];
    } else if (isDebug) {
      modes = ['debug'];
    } else {
      // Prompt for mode if neither flag is provided
      final promptedModes = _promptModes(ui, interactive);
      if (promptedModes == null) {
        const msg = 'No build mode selected. Use --release or --debug flag.';
        if (jsonMode) {
          CliOptions.printJson(console, {'ok': false, 'error': msg});
        } else {
          ui.error('No build mode selected.');
          ui.info('Use --release or --debug flag.');
        }
        return ExitCode.usage.code;
      }
      modes = promptedModes;
    }

    final targetDir = Directory(buildCmd['path'] as String);
    if (versionCode != null &&
        versionCode.isNotEmpty &&
        int.tryParse(versionCode) == null) {
      const msg = '--version-code must be an integer.';
      if (jsonMode) {
        CliOptions.printJson(console, {'ok': false, 'error': msg});
      } else {
        ui.error(msg);
      }
      return ExitCode.usage.code;
    }
    var selectedVersionName = versionName;
    var selectedVersionCode = versionCode;
    final shouldPromptVersion =
        selectedVersionName == null &&
        selectedVersionCode == null &&
        interactive &&
        (promptVersion || (!isRelease && !isDebug && target != 'ipa'));
    if (shouldPromptVersion) {
      final version = _promptVersion(ui, targetDir);
      if (version == null) {
        ui.error('No version selected.');
        return ExitCode.usage.code;
      }
      selectedVersionName = version.$1;
      selectedVersionCode = version.$2;
    }
    if (persistVersion &&
        ((selectedVersionName != null && selectedVersionName.isNotEmpty) ||
            (selectedVersionCode != null && selectedVersionCode.isNotEmpty))) {
      final updated = _updatePubspecVersion(
        targetDir,
        ui,
        versionName: selectedVersionName,
        versionCode: selectedVersionCode,
      );
      if (!updated) {
        if (jsonMode) {
          CliOptions.printJson(console, {
            'ok': false,
            'error': 'Failed to persist version into pubspec.yaml.',
          });
        }
        return ExitCode.software.code;
      }
    }

    final envFile = File(_join(targetDir.path, '.env'));
    final envExampleFile = File(_join(targetDir.path, '.env.example'));
    if (!envFile.existsSync() && envExampleFile.existsSync()) {
      if (interactive) {
        ui.warn('No .env file found in project root.');
        final answer = console
            .prompt('  Create .env from .env.example? (y/n) [y]: ')
            ?.trim()
            .toLowerCase();
        if (answer == null ||
            answer.isEmpty ||
            answer == 'y' ||
            answer == 'yes') {
          envExampleFile.copySync(envFile.path);
          ui.success('Created .env from .env.example');
        } else {
          ui.warn('Proceeding without .env file; default values will be used.');
        }
      } else {
        ui.warn('No .env file found. Proceeding with default values.');
      }
    }

    final builtArtifacts = <Map<String, String>>[];
    for (final mode in modes) {
      final buildEnv = env ?? (mode == 'release' ? 'prod' : 'stag');
      final title = switch (target) {
        'appbundle' => 'Building AppBundle',
        'ipa' => 'Building iOS IPA',
        _ => 'Building APK',
      };
      ui.section(title);
      ui.step('TARGET  ', target!);
      ui.step('MODE    ', mode == 'release' ? 'Release' : 'Debug');
      ui.step('PROJECT ', targetDir.path);
      ui.step('ENV     ', buildEnv);
      if (selectedVersionName != null && selectedVersionName.isNotEmpty) {
        ui.step('VERNAME ', selectedVersionName);
      }
      if (selectedVersionCode != null && selectedVersionCode.isNotEmpty) {
        ui.step('VERCODE ', selectedVersionCode);
      }
      ui.info('ARCLE is building $target in $mode mode...');
      ui.info('This may take a few minutes...');

      final args = ['build', target, '--$mode'];
      final hasNativeFlavor = _hasNativeFlavor(targetDir, target, buildEnv);
      if (hasNativeFlavor) {
        args.add('--flavor=$buildEnv');
        ui.step('FLAVOR  ', buildEnv);
      }
      if (envFile.existsSync()) {
        args.add('--dart-define-from-file=.env');
        ui.step('DEFINES ', 'Injected --dart-define-from-file=.env');
      }
      // Explicit FLAVOR define after --dart-define-from-file ensures CLI --env wins.
      args.add('--dart-define=FLAVOR=$buildEnv');
      if (selectedVersionName != null && selectedVersionName.isNotEmpty) {
        args.add('--build-name=$selectedVersionName');
      }
      if (selectedVersionCode != null && selectedVersionCode.isNotEmpty) {
        args.add('--build-number=$selectedVersionCode');
      }
      if (exportPlist != null && exportPlist.isNotEmpty) {
        args.add('--export-options-plist=$exportPlist');
      }
      if (mode == 'release') {
        final symbolPath = target == 'ipa'
            ? _join('build', 'ios/symbols')
            : _join('build', 'app/outputs/symbols');
        args.addAll(['--obfuscate', '--split-debug-info=$symbolPath']);
        ui.step(
          'SECURITY',
          'Dart obfuscation enabled (--obfuscate --split-debug-info)',
        );
      }
      final result = await _processRunner.run(
        'flutter',
        args,
        workingDirectory: targetDir.path,
        runInShell: true,
      );
      if (result.exitCode != 0) {
        if (jsonMode) {
          CliOptions.printJson(console, {
            'ok': false,
            'command': 'build $target',
            'mode': mode,
            'exitCode': result.exitCode,
            'stderr': result.stderr.toString().trim(),
          });
        } else {
          if (result.stdout.toString().trim().isNotEmpty) {
            ui.raw(result.stdout.toString().trim());
          }
          if (result.stderr.toString().trim().isNotEmpty) {
            ui.raw(result.stderr.toString().trim());
          }
          ui.error('Build failed. Check the output above for errors.');
        }
        return result.exitCode;
      }
      ui.success('${target.toUpperCase()} built successfully!');
      String? artifactPath;
      if (target == 'apk') {
        artifactPath = _renameApk(
          targetDir,
          mode,
          ui,
          env: buildEnv,
          flavor: hasNativeFlavor ? buildEnv : null,
          versionName: selectedVersionName,
        );
      } else if (target == 'ipa') {
        artifactPath = _findIpaFile(targetDir)?.path;
        if (artifactPath != null) {
          ui.success('IPA output at $artifactPath');
        }
      }
      builtArtifacts.add({
        'mode': mode,
        'env': buildEnv,
        if (artifactPath != null) 'path': artifactPath,
      });
    }

    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': true,
        'command': 'build',
        'target': target,
        'project': targetDir.path,
        'builds': builtArtifacts,
      });
    }
    return ExitCode.success.code;
  }

  List<String>? _promptModes(CliUi ui, bool interactive) {
    if (!interactive) return null;
    ui.section('🎯 Select Build Mode');
    ui.raw('  1) Build APK in debug (env = stag)');
    ui.raw('  2) Build APK for release (env = prod)');
    ui.raw('  3) Build APK for both (debug = stag, release = prod)');
    ui.raw('');
    for (var attempt = 0; attempt < 3; attempt++) {
      final input = console.prompt('  Select option (1/2/3) [2]: ')?.trim();
      if (input == null || input.isEmpty || input == '2') return ['release'];
      if (input == '1' || input.toLowerCase() == 'debug') return ['debug'];
      if (input == '3' || input.toLowerCase() == 'both') {
        return ['debug', 'release'];
      }
      ui.warn('Invalid selection. Please choose 1, 2, or 3.');
    }
    return null;
  }

  (String, String?)? _promptVersion(CliUi ui, Directory targetDir) {
    final pubspec = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final current = _extractYamlValue(pubspec.readAsStringSync(), 'version');
    if (current == null || current.isEmpty) return null;
    final parts = current.split('+');
    final currentName = parts.first.trim();
    final currentCode = parts.length > 1 ? parts[1].trim() : null;
    ui.section('Select Version');
    ui.raw('  1) Current version ($current)');
    ui.raw('  2) Type your custom version name');
    for (var attempt = 0; attempt < 3; attempt++) {
      final choice = console.prompt('  Select option (1/2) [1]: ')?.trim();
      if (choice == null || choice.isEmpty || choice == '1') {
        return (currentName, currentCode);
      }
      if (choice == '2') {
        final custom = console
            .prompt('  Type your custom version name: ')
            ?.trim();
        if (custom == null || custom.isEmpty) {
          ui.warn('Version name cannot be empty.');
          continue;
        }
        final customParts = custom.split('+');
        final name = customParts.first.trim();
        final code = customParts.length > 1
            ? customParts[1].trim()
            : currentCode;
        if (name.isEmpty || (code != null && int.tryParse(code) == null)) {
          ui.warn(
            'Use a valid version name and optional numeric version code.',
          );
          continue;
        }
        return (name, code);
      }
      ui.warn('Invalid selection. Please choose 1 or 2.');
    }
    return null;
  }

  String? _renameApk(
    Directory targetDir,
    String mode,
    CliUi ui, {
    String? env,
    String? flavor,
    String? versionName,
  }) {
    final apkFile = _findApkFile(targetDir, mode, flavor: flavor);
    if (apkFile == null) {
      ui.warn('APK not found at expected output locations; skipping rename.');
      return null;
    }

    final pubspec = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) {
      ui.warn('pubspec.yaml not found; skipping APK rename.');
      return apkFile.path;
    }

    final content = pubspec.readAsStringSync();
    final name = PubspecEditor.readValue(content, 'name');
    final version = (versionName != null && versionName.isNotEmpty)
        ? versionName
        : PubspecEditor.readValue(content, 'version');
    if (name == null || version == null) {
      ui.warn(
        'Could not read name/version from pubspec.yaml; skipping rename.',
      );
      return apkFile.path;
    }

    final safeName = _sanitizeFilePart(name);
    final safeVersion = _sanitizeFilePart(version.split('+').first);
    final safeEnv = env == null || env.isEmpty ? null : _sanitizeFilePart(env);
    final newName = safeEnv == null
        ? '${safeName}_V$safeVersion.apk'
        : '${safeName}_${safeEnv}_V$safeVersion.apk';
    final newPath = _join(apkFile.parent.path, newName);
    final targetFile = File(newPath);
    if (targetFile.existsSync()) {
      targetFile.deleteSync();
    }
    final renamed = apkFile.renameSync(newPath);
    ui.success('APK renamed to ${renamed.path}');
    return renamed.path;
  }

  File? _findIpaFile(Directory targetDir) {
    final ipaDir = Directory(_join(targetDir.path, 'build/ios/ipa'));
    if (!ipaDir.existsSync()) return null;
    final candidates =
        ipaDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.ipa'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    return candidates.isEmpty ? null : candidates.first;
  }

  bool _updatePubspecVersion(
    Directory targetDir,
    CliUi ui, {
    String? versionName,
    String? versionCode,
  }) {
    final pubspec = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) {
      ui.error('pubspec.yaml not found; cannot persist version changes.');
      return false;
    }

    final content = pubspec.readAsStringSync();
    final currentVersion = _extractYamlValue(content, 'version');
    if (currentVersion == null || currentVersion.isEmpty) {
      ui.error('Could not read version from pubspec.yaml.');
      return false;
    }

    final parts = currentVersion.split('+');
    final currentName = parts.first.trim();
    final currentCode = parts.length > 1 ? parts[1].trim() : null;
    final nextName = (versionName != null && versionName.isNotEmpty)
        ? versionName
        : currentName;
    final nextCode = (versionCode != null && versionCode.isNotEmpty)
        ? versionCode
        : currentCode;
    final nextVersion = nextCode == null || nextCode.isEmpty
        ? nextName
        : '$nextName+$nextCode';

    final updated = PubspecEditor.replaceVersion(content, nextVersion);
    if (updated == content) {
      ui.step('VERSION ', 'pubspec.yaml already set to $nextVersion');
      return true;
    }

    pubspec.writeAsStringSync(updated);
    ui.step('VERSION ', 'pubspec.yaml -> $nextVersion');
    return true;
  }

  File? _findApkFile(Directory targetDir, String mode, {String? flavor}) {
    final candidates = <String>[
      if (flavor != null && flavor.isNotEmpty) ...[
        _join(
          targetDir.path,
          'build/app/outputs/flutter-apk/app-$flavor-$mode.apk',
        ),
        _join(
          targetDir.path,
          'build/app/outputs/apk/$flavor/$mode/app-$flavor-$mode.apk',
        ),
      ],
      _join(targetDir.path, 'build/app/outputs/flutter-apk/app-$mode.apk'),
      _join(targetDir.path, 'build/app/outputs/apk/$mode/app-$mode.apk'),
    ];
    for (final path in candidates) {
      final file = File(path);
      if (file.existsSync()) return file;
    }
    return null;
  }

  bool _hasNativeFlavor(Directory targetDir, String target, String flavor) {
    if (target == 'ipa') {
      final scheme = File(
        _join(
          targetDir.path,
          'ios/Runner.xcodeproj/xcshareddata/xcschemes/$flavor.xcscheme',
        ),
      );
      return scheme.existsSync();
    }
    return PlatformConfigPatcher.hasAndroidFlavor(targetDir, flavor);
  }

  String? _extractYamlValue(String content, String key) {
    return PubspecEditor.readValue(content, key);
  }

  String _sanitizeFilePart(String value) {
    final replaced = value.replaceAll(RegExp(r'\s+'), '_');
    return replaced.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
  }

  String _join(String base, String relative) {
    final normalized = relative.replaceAll('/', Platform.pathSeparator);
    return '$base${Platform.pathSeparator}$normalized';
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle build apk [options]',
      '  arcle build appbundle [options]',
      '  arcle build ipa [options]',
      '',
      'Options:',
      parser().commands['apk']!.usage,
      '',
      'IPA-only Options:',
      '    --export-options-plist   Path to ExportOptions.plist (macOS only)',
      '',
      'Security Notes:',
      '  Release builds automatically inject .env (--dart-define-from-file),',
      '  pass --dart-define=FLAVOR=..., enable native Dart obfuscation (--obfuscate),',
      '  and strip debug symbols (--split-debug-info). Tracked files are not mutated',
      '  unless --persist-version is passed.',
      '',
      'Examples:',
      '  arcle build apk              # Interactive mode and version selection',
      '  arcle build apk --release    # Build secure release APK with obfuscation',
      '  arcle build appbundle --release --env prod',
      '  arcle build ipa --release --env prod',
      '  arcle build apk --release --env prod --version-name 1.2.0 --version-code 12',
    ].join('\n');
  }
}
