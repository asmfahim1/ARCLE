import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../generators/platform_config_patcher.dart';
import '../state_management.dart';
import '../ui/cli_ui.dart';
import '../utils/apk_16kb_analyzer.dart';
import '../utils/arcle_config.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/process_runner.dart';
import '../utils/report_writer.dart';
import '../utils/state_picker.dart';

class VerifyCommand {
  VerifyCommand(this.console, {ProcessRunner? processRunner})
    : _processRunner = processRunner ?? const SystemProcessRunner();

  final Console console;
  final ProcessRunner _processRunner;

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
        'path',
        abbr: 'p',
        help: 'Directory of an ARCLE Flutter project',
        defaultsTo: Directory.current.path,
      )
      ..addFlag('skip-analyze', help: 'Skip flutter analyze', negatable: false)
      ..addFlag('skip-test', help: 'Skip flutter test', negatable: false)
      ..addFlag(
        'skip-codegen',
        help: 'Skip build_runner check for BLoC projects',
        negatable: false,
      )
      ..addFlag(
        'include-boilerplate-tests',
        help:
            'Include ARCLE-generated widget boilerplate tests during flutter test',
        negatable: false,
      )
      ..addFlag(
        'check-16kb',
        help: 'Inspect release APK/AAB for static 16 KB page-size alignment',
        negatable: false,
      )
      ..addOption(
        'artifact',
        help:
            'Existing .apk or .aab artifact path to inspect during --check-16kb',
      )
      ..addFlag(
        'check-features',
        help: 'Check that each feature module has all required ARCLE layers',
        negatable: false,
      )
      ..addFlag(
        'check-assets',
        help:
            'Check that all asset paths declared in pubspec.yaml exist on disk',
        negatable: false,
      )
      ..addFlag(
        'check-l10n',
        help:
            'Check that each feature has a localization key in the translation files',
        negatable: false,
      )
      ..addFlag(
        'full',
        help:
            'Run all checks including --check-features, --check-assets and --check-l10n',
        negatable: false,
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        help: 'Prompt for any missing values',
        defaultsTo: true,
      );
    return CliOptions.addOutputFlags(p);
  }

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final ui = CliUi(console);
    if (cmd['help'] == true) {
      console.line(_usage());
      return ExitCode.success.code;
    }

    final targetDir = Directory(cmd['path'] as String);
    final config = ArcleConfig.readFrom(targetDir);
    final stateInput = cmd['state'] as String?;
    final interactive = (cmd['interactive'] as bool) && !jsonMode;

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

    ui.section('Project Verify');
    ui.step('PATH    ', targetDir.path);
    if (state != null) {
      ui.step('STATE   ', state.label);
    }

    var failed = false;
    final report = <String>[];

    if (cmd['skip-analyze'] != true) {
      final passed = await _runStep(ui, 'ANALYZE ', 'flutter', const [
        'analyze',
      ], targetDir);
      failed = !passed || failed;
      report.add('Analyze: ${passed ? 'passed' : 'failed'}');
    }

    if (cmd['skip-test'] != true) {
      final testArgs = _resolveTestArgs(
        targetDir,
        includeBoilerplateTests: cmd['include-boilerplate-tests'] == true,
      );
      if (testArgs == null) {
        ui.warn('No non-boilerplate tests selected; skipping flutter test.');
      } else {
        final passed = await _runStep(
          ui,
          'TEST    ',
          'flutter',
          testArgs,
          targetDir,
        );
        failed = !passed || failed;
        report.add('Tests: ${passed ? 'passed' : 'failed'}');
      }
    }

    if (state == StateManagement.bloc && cmd['skip-codegen'] != true) {
      final passed = await _runStep(ui, 'CODEGEN ', 'dart', const [
        'run',
        'build_runner',
        'build',
        '--force-jit',
      ], targetDir);
      failed = !passed || failed;
      report.add('Code generation: ${passed ? 'passed' : 'failed'}');
    }

    final fullCheck = cmd['full'] == true;

    if (cmd['check-16kb'] == true || fullCheck) {
      final artifactPath = (cmd['artifact'] as String?)?.trim();
      final passed = await _run16KbCheck(
        ui,
        targetDir,
        artifactPath: artifactPath,
      );
      failed = !passed || failed;
      report.add('16 KB check: ${passed ? 'passed' : 'failed'}');
    }

    if ((cmd['check-features'] == true || fullCheck) && state != null) {
      final passed = _runFeatureCheck(ui, targetDir, state);
      failed = !passed || failed;
      report.add('Feature structure check: ${passed ? 'passed' : 'failed'}');
    }

    if (cmd['check-assets'] == true || fullCheck) {
      final passed = _runAssetCheck(ui, targetDir);
      failed = !passed || failed;
      report.add('Asset check: ${passed ? 'passed' : 'failed'}');
    }

    if ((cmd['check-l10n'] == true || fullCheck) && state != null) {
      final passed = _runL10nCheck(ui, targetDir, state);
      failed = !passed || failed;
      report.add('Localization check: ${passed ? 'passed' : 'failed'}');
    }

    ReportWriter.write(targetDir, 'verify', [
      'Path: `${targetDir.path}`',
      'State management: ${state?.label ?? 'unknown'}',
      ...report,
      'Summary: ${failed ? 'failed' : 'passed'}',
    ]);
    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': !failed,
        'command': 'verify',
        'path': targetDir.path,
        'state': state?.label,
        'checks': report,
        'reportFile': 'docs/${ReportWriter.filenameFor('verify')}',
      });
    } else {
      ui.success('Report saved to ${ReportWriter.filenameFor('verify')}');
      if (failed) {
        ui.error('Verification failed.');
      } else {
        ui.success('Verification passed.');
      }
    }

    return failed ? ExitCode.software.code : ExitCode.success.code;
  }

  Future<bool> _run16KbCheck(
    CliUi ui,
    Directory targetDir, {
    String? artifactPath,
  }) async {
    File? artifact;
    if (artifactPath != null && artifactPath.isNotEmpty) {
      artifact = File(
        File(artifactPath).isAbsolute
            ? artifactPath
            : _join(targetDir.path, artifactPath),
      );
      if (!artifact.existsSync()) {
        ui.error('16 KB check failed: artifact not found at ${artifact.path}.');
        return false;
      }
    } else {
      final flavor = PlatformConfigPatcher.detectDefaultReleaseFlavor(
        targetDir,
      );
      final buildArgs = <String>[
        'build',
        'apk',
        '--release',
        if (flavor != null) '--flavor=$flavor',
      ];
      ui.step('16KB    ', 'flutter ${buildArgs.join(' ')}');
      final buildResult = await _runProcess('flutter', buildArgs, targetDir);
      if (buildResult.exitCode != 0) {
        _printFailureOutput(ui, buildResult);
        ui.error('16 KB check failed because release APK build failed.');
        return false;
      }
      artifact = _findReleaseArtifact(targetDir, flavor: flavor);
      if (artifact == null) {
        ui.error('16 KB check failed: release APK/AAB was not found.');
        return false;
      }
    }

    ui.step('16KBART ', artifact.path);

    final report = const Apk16KbAnalyzer().analyze(artifact);
    for (final line in report.details) {
      ui.raw(line);
    }

    switch (report.status) {
      case SixteenKbStatus.pass:
        ui.success('16 KB static checks passed.');
        return true;
      case SixteenKbStatus.fail:
        ui.error('16 KB static checks failed.');
        return false;
      case SixteenKbStatus.unknown:
        ui.warn('16 KB static checks are inconclusive.');
        return false;
    }
  }

  Future<bool> _runStep(
    CliUi ui,
    String label,
    String executable,
    List<String> args,
    Directory targetDir,
  ) async {
    ui.step(label, '$executable ${args.join(' ')}');
    try {
      final result = await _runProcess(executable, args, targetDir);
      if (result.exitCode != 0) {
        _printFailureOutput(ui, result);
        ui.error('$executable ${args.first} failed.');
        return false;
      }
      ui.success('$executable ${args.first} passed.');
      return true;
    } catch (error) {
      ui.error('Failed to run $executable: $error');
      return false;
    }
  }

  Future<ProcessResult> _runProcess(
    String executable,
    List<String> args,
    Directory targetDir,
  ) {
    return _processRunner.run(
      executable,
      args,
      workingDirectory: targetDir.path,
      runInShell: true,
    );
  }

  void _printFailureOutput(CliUi ui, ProcessResult result) {
    final stdout = result.stdout.toString().trim();
    final stderr = result.stderr.toString().trim();
    if (stdout.isNotEmpty) {
      ui.raw(stdout);
    }
    if (stderr.isNotEmpty) {
      ui.raw(stderr);
    }
  }

  File? _findReleaseArtifact(Directory targetDir, {String? flavor}) {
    final candidates = <String>[
      if (flavor != null && flavor.isNotEmpty) ...[
        _join(
          targetDir.path,
          'build/app/outputs/flutter-apk/app-$flavor-release.apk',
        ),
        _join(
          targetDir.path,
          'build/app/outputs/flutter-apk/app-$flavor-arm64-v8a-release.apk',
        ),
        _join(
          targetDir.path,
          'build/app/outputs/flutter-apk/app-$flavor-x86_64-release.apk',
        ),
        _join(
          targetDir.path,
          'build/app/outputs/apk/$flavor/release/app-$flavor-release.apk',
        ),
        _join(
          targetDir.path,
          'build/app/outputs/bundle/${flavor}Release/app-$flavor-release.aab',
        ),
      ],
      _join(targetDir.path, 'build/app/outputs/flutter-apk/app-release.apk'),
      _join(
        targetDir.path,
        'build/app/outputs/flutter-apk/app-arm64-v8a-release.apk',
      ),
      _join(
        targetDir.path,
        'build/app/outputs/flutter-apk/app-x86_64-release.apk',
      ),
      _join(targetDir.path, 'build/app/outputs/apk/release/app-release.apk'),
      _join(targetDir.path, 'build/app/outputs/bundle/release/app-release.aab'),
    ];
    for (final path in candidates) {
      final file = File(path);
      if (file.existsSync()) return file;
    }

    final flutterApkDir = Directory(
      _join(targetDir.path, 'build/app/outputs/flutter-apk'),
    );
    if (flutterApkDir.existsSync()) {
      final matches =
          flutterApkDir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('-release.apk'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      if (matches.isNotEmpty) return matches.first;
    }
    return null;
  }

  List<String>? _resolveTestArgs(
    Directory targetDir, {
    required bool includeBoilerplateTests,
  }) {
    final testDir = Directory(_join(targetDir.path, 'test'));
    if (!testDir.existsSync()) {
      return null;
    }

    final allTests =
        testDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('_test.dart'))
            .map((file) => _relativePath(targetDir.path, file.path))
            .toList()
          ..sort();

    if (allTests.isEmpty) {
      return null;
    }

    if (includeBoilerplateTests) {
      return ['test', ...allTests];
    }

    final selectedTests = allTests
        .where((path) => !_generatedBoilerplateTests.contains(path))
        .toList();

    if (selectedTests.isEmpty) {
      return null;
    }

    return ['test', ...selectedTests];
  }

  String _relativePath(String basePath, String fullPath) {
    final normalizedBase = basePath.replaceAll('\\', '/');
    final normalizedFull = fullPath.replaceAll('\\', '/');
    final baseWithSlash = normalizedBase.endsWith('/')
        ? normalizedBase
        : '$normalizedBase/';
    if (normalizedFull.startsWith(baseWithSlash)) {
      return normalizedFull.substring(baseWithSlash.length);
    }
    return normalizedFull;
  }

  // ─── Feature structure check ───────────────────────────────────────────────

  bool _runFeatureCheck(CliUi ui, Directory targetDir, StateManagement state) {
    ui.step('FEATURES', 'Checking feature module completeness...');
    final featuresDir = Directory(_join(targetDir.path, 'lib/features'));
    if (!featuresDir.existsSync()) {
      ui.warn('lib/features not found — skipping feature check.');
      return true;
    }

    final features = featuresDir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    if (features.isEmpty) {
      ui.info('No feature modules found.');
      return true;
    }

    final customFeatures = features.where((dir) {
      final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      return name != 'auth' &&
          name != 'users' &&
          name != 'demo' &&
          name != 'settings';
    }).toList();

    if (customFeatures.isEmpty) {
      ui.info(
        'No custom feature modules found (skipped built-in auth/users/settings).',
      );
      return true;
    }

    var allPassed = true;
    for (final featureDir in customFeatures) {
      final name = featureDir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final missing = _missingFeatureFiles(featureDir, name, state);
      if (missing.isEmpty) {
        ui.success('feature/$name — complete');
      } else {
        allPassed = false;
        ui.warn('feature/$name — missing ${missing.length} file(s):');
        for (final m in missing) {
          ui.raw('       • $m');
        }
      }
    }

    if (allPassed) {
      ui.success('All feature modules are complete.');
    } else {
      ui.error('Some feature modules have missing files.');
    }
    return allPassed;
  }

  List<String> _missingFeatureFiles(
    Directory featureDir,
    String name,
    StateManagement state,
  ) {
    final required = <String>[
      'data/model/${name}_model.dart',
      'data/source/${name}_remote_source.dart',
      'data/source/${name}_local_source.dart',
      'data/repository/${name}_repository_impl.dart',
      'domain/entity/${name}_entity.dart',
      'domain/repository/${name}_repository.dart',
      'domain/usecase/${name}_usecase.dart',
      'presentation/pages/${name}_screen.dart',
    ];

    switch (state) {
      case StateManagement.bloc:
        required.addAll([
          'presentation/bloc/${name}_bloc.dart',
          'presentation/bloc/${name}_event.dart',
          'presentation/bloc/${name}_state.dart',
        ]);
        break;
      case StateManagement.getx:
        required.addAll([
          'presentation/controller/${name}_controller.dart',
          'presentation/bindings/${name}_binding.dart',
        ]);
        break;
      case StateManagement.riverpod:
        required.addAll([
          'presentation/providers/${name}_providers.dart',
          'presentation/state/${name}_state.dart',
        ]);
        break;
    }

    return required.where((rel) {
      final norm = rel.replaceAll('/', Platform.pathSeparator);
      final full = '${featureDir.path}${Platform.pathSeparator}$norm';
      return !File(full).existsSync();
    }).toList();
  }

  // ─── Asset existence check ─────────────────────────────────────────────────

  bool _runAssetCheck(CliUi ui, Directory targetDir) {
    ui.step('ASSETS  ', 'Checking pubspec.yaml asset paths...');
    final pubspecFile = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      ui.warn('pubspec.yaml not found — skipping asset check.');
      return true;
    }

    final assetPaths = _parseAssetPaths(pubspecFile.readAsStringSync());
    if (assetPaths.isEmpty) {
      ui.info('No asset paths declared in pubspec.yaml.');
      return true;
    }

    var allPassed = true;
    for (final assetPath in assetPaths) {
      final norm = assetPath.replaceAll('/', Platform.pathSeparator);
      final full = '${targetDir.path}${Platform.pathSeparator}$norm';
      final type = FileSystemEntity.typeSync(full);
      if (type == FileSystemEntityType.notFound) {
        allPassed = false;
        ui.warn('Missing asset path: $assetPath');
      }
    }

    if (allPassed) {
      ui.success(
        'All declared asset paths exist (${assetPaths.length} checked).',
      );
    } else {
      ui.error('Some declared asset paths are missing.');
    }
    return allPassed;
  }

  List<String> _parseAssetPaths(String pubspecContent) {
    final paths = <String>[];
    final lines = pubspecContent.split('\n');
    var inFlutter = false;
    var inAssets = false;

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed == 'flutter:' && !line.startsWith(' ')) {
        inFlutter = true;
        inAssets = false;
        continue;
      }
      if (inFlutter) {
        if (line.isNotEmpty && !line.startsWith(' ')) {
          inFlutter = false;
          inAssets = false;
          continue;
        }
        if (trimmed == 'assets:') {
          inAssets = true;
          continue;
        }
        if (inAssets) {
          if (trimmed.isNotEmpty &&
              !trimmed.startsWith('-') &&
              !trimmed.startsWith('#')) {
            inAssets = false;
            continue;
          }
          if (trimmed.startsWith('- ')) {
            paths.add(trimmed.substring(2).trim());
          }
        }
      }
    }

    return paths;
  }

  // ─── Localization key check ────────────────────────────────────────────────

  bool _runL10nCheck(CliUi ui, Directory targetDir, StateManagement state) {
    ui.step('L10N    ', 'Checking localization key coverage...');
    final featuresDir = Directory(_join(targetDir.path, 'lib/features'));
    if (!featuresDir.existsSync()) {
      ui.warn('lib/features not found — skipping l10n check.');
      return true;
    }

    final features =
        featuresDir
            .listSync()
            .whereType<Directory>()
            .map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last)
            .toList()
          ..sort();

    if (features.isEmpty) {
      ui.info('No feature modules found.');
      return true;
    }

    if (state == StateManagement.getx) {
      return _checkGetxL10nKeys(ui, targetDir, features);
    }
    return _checkJsonL10nKeys(ui, targetDir, features);
  }

  bool _checkJsonL10nKeys(
    CliUi ui,
    Directory targetDir,
    List<String> features,
  ) {
    final enFile = File(_join(targetDir.path, 'assets/langs/en.json'));
    if (!enFile.existsSync()) {
      ui.warn('assets/langs/en.json not found — run "arcle localization add".');
      return false;
    }

    Map<String, dynamic> enMap;
    try {
      enMap = json.decode(enFile.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {
      ui.error('Could not parse assets/langs/en.json.');
      return false;
    }

    var allPassed = true;
    for (final feature in features) {
      final key = _expectedL10nKey(feature);
      if (enMap.containsKey(key)) {
        ui.success('$feature — key "$key" found');
      } else {
        allPassed = false;
        ui.warn('$feature — missing key "$key" in en.json');
      }
    }

    if (allPassed) {
      ui.success('All feature localization keys are present.');
    } else {
      ui.error('Some features are missing localization keys.');
    }
    return allPassed;
  }

  bool _checkGetxL10nKeys(
    CliUi ui,
    Directory targetDir,
    List<String> features,
  ) {
    final getxFile = File(
      _join(targetDir.path, 'lib/core/localization/getx_localization.dart'),
    );
    if (!getxFile.existsSync()) {
      ui.warn(
        'lib/core/localization/getx_localization.dart not found — run "arcle localization add".',
      );
      return false;
    }

    final content = getxFile.readAsStringSync();
    var allPassed = true;
    for (final feature in features) {
      final key = _expectedL10nKey(feature);
      if (content.contains("'$key'")) {
        ui.success('$feature — key "$key" found');
      } else {
        allPassed = false;
        ui.warn('$feature — missing key "$key" in getx_localization.dart');
      }
    }

    if (allPassed) {
      ui.success('All feature localization keys are present.');
    } else {
      ui.error('Some features are missing localization keys.');
    }
    return allPassed;
  }

  String _expectedL10nKey(String feature) {
    switch (feature) {
      case 'auth':
      case 'demo':
        return 'login_title';
      case 'users':
        return 'user_list';
      case 'settings':
        return 'settings';
      default:
        return '${feature}_title';
    }
  }

  // ─────────────────────────────────────────────────────────────────────────

  String _join(String base, String relative) {
    final normalized = relative.replaceAll('/', Platform.pathSeparator);
    return '$base${Platform.pathSeparator}$normalized';
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle verify [options]',
      '',
      'Options:',
      parser().usage,
      '',
      'Examples:',
      '  arcle verify                        # run all verification checks',
    ].join('\n');
  }
}

const Set<String> _generatedBoilerplateTests = {
  'test/widget_test.dart',
  'test/features/auth/login_screen_test.dart',
  'test/features/settings/settings_screen_test.dart',
};
