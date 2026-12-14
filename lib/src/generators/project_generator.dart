import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/templates/core/di_templates.dart';
import 'package:io/io.dart';

import '../state_management.dart';
import '../templates/project_docs_templates.dart';
import '../ui/cli_ui.dart';
import '../utils/arcle_config.dart';
import '../utils/console.dart';
import '../utils/dart_import_normalizer.dart';
import '../utils/file_writer.dart';
import '../utils/process_runner.dart';
import '../utils/pubspec_editor.dart';
import '../utils/template_manifest.dart';
import 'platform_config_patcher.dart';
import 'state/state_project_files.dart';

class ProjectGenerator {
  ProjectGenerator({
    required this.ui,
    required this.state,
    required this.stateVersion,
    required this.force,
    this.network = NetworkClient.dio,
    this.projectName = '',
    this.overwriteMain = false,
    this.overwriteWidgetTest = false,
    this.overwriteAnalysisOptions = false,
    this.nativeFlavors = false,
    this.processRunner = const SystemProcessRunner(),
  });

  final CliUi ui;
  final StateManagement state;
  final NetworkClient network;
  final String? stateVersion;
  final bool force;
  final String projectName;
  final bool overwriteMain;
  final bool overwriteWidgetTest;
  final bool overwriteAnalysisOptions;
  final bool nativeFlavors;
  final ProcessRunner processRunner;

  /// Dart package name used in `package:` imports. Prefers the `name:` from the
  /// target pubspec.yaml (always valid), then the given project name.
  String _resolvePackageName(Directory targetDir) {
    final pubspec = File(_join(targetDir.path, 'pubspec.yaml'));
    if (pubspec.existsSync()) {
      final resolved = PubspecEditor.readValue(
        pubspec.readAsStringSync(),
        'name',
      );
      if (resolved != null && resolved.isNotEmpty) return resolved;
    }
    return projectName.isEmpty ? 'my_app' : projectName;
  }

  Console get console => ui.console;

  Future<int> flutterCreate(
    String name,
    Directory baseDir, {
    String? org,
  }) async {
    ui.step('FLUTTER ', 'Creating Flutter project...');
    final args = ['create', name];
    if (org != null && org.isNotEmpty) {
      args.addAll(['--org', org]);
    }

    final result = await processRunner.run(
      'flutter',
      args,
      workingDirectory: baseDir.path,
      runInShell: true,
    );

    if (result.stdout.toString().trim().isNotEmpty) {
      ui.raw(result.stdout.toString().trim());
    }
    if (result.stderr.toString().trim().isNotEmpty) {
      ui.raw(result.stderr.toString().trim());
    }

    if (result.exitCode != 0) {
      ui.error('Flutter create failed. Please ensure:');
      ui.raw('       • Flutter is installed and on PATH');
      ui.raw('       • Run "flutter doctor" to diagnose');
      return result.exitCode;
    }

    ui.success('Flutter project initialized.');
    return ExitCode.success.code;
  }

  Future<int> pubGet(Directory targetDir) async {
    ui.step('DEPS    ', 'Installing dependencies...');
    final result = await processRunner.run(
      'flutter',
      ['pub', 'get'],
      workingDirectory: targetDir.path,
      runInShell: true,
    );

    if (result.stdout.toString().trim().isNotEmpty) {
      ui.raw(result.stdout.toString().trim());
    }
    if (result.stderr.toString().trim().isNotEmpty) {
      ui.raw(result.stderr.toString().trim());
    }
    if (result.exitCode != 0) {
      ui.error(
        'Failed to install dependencies. Run "flutter pub get" manually.',
      );
      return result.exitCode;
    }
    ui.success('All dependencies installed.');
    return result.exitCode;
  }

  Future<int> buildRunner(Directory targetDir) async {
    ui.step('CODEGEN', 'Running code generation...');
    final process = await processRunner.start(
      'dart',
      ['run', 'build_runner', 'build', '--force-jit'],
      workingDirectory: targetDir.path,
      runInShell: true,
    );

    final stdoutFuture = process.stdout.transform(utf8.decoder).join();
    final stderrFuture = process.stderr.transform(utf8.decoder).join();

    const progressSteps = [30, 60, 90];
    const progressMessages = [
      'Analyzing dependencies...',
      'Generating injection code...',
      'Writing output files...',
    ];
    var progressIndex = 0;
    ui.progress(
      'CODEGEN',
      progressSteps[progressIndex],
      message: progressMessages[progressIndex],
    );

    Timer? timer;
    timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (progressIndex >= progressSteps.length - 1) {
        timer?.cancel();
        return;
      }
      progressIndex += 1;
      ui.progress(
        'CODEGEN',
        progressSteps[progressIndex],
        message: progressMessages[progressIndex],
      );
    });

    final exitCode = await process.exitCode;
    timer.cancel();
    ui.progress('CODEGEN', 100, message: 'Complete!');

    final stdoutContent = await stdoutFuture;
    final stderrContent = await stderrFuture;
    if (stdoutContent.trim().isNotEmpty) {
      ui.raw(stdoutContent.trim());
    }
    if (stderrContent.trim().isNotEmpty) {
      ui.raw(stderrContent.trim());
    }
    if (exitCode != 0) {
      ui.error('Code generation failed. Check build_runner output above.');
      return exitCode;
    }
    ui.success('⚡ Code generation complete - DI is wired up!');
    return exitCode;
  }

  Future<void> scaffold(Directory targetDir) async {
    ui.step('SCAFFOLD', 'Setting up clean architecture...');
    console.line('');

    if (!targetDir.existsSync()) {
      ui.error('Target directory does not exist: ${targetDir.path}');
      return;
    }

    final writer = FileWriter(
      force: force,
      onWrite: (path) => ui.itemCreated(path),
      onSkip: (path) => ui.itemSkipped(path),
    );

    final files = _buildFiles(targetDir);
    for (final entry in files.entries) {
      if (overwriteMain && entry.key == 'lib/main.dart') {
        final file = File(_join(targetDir.path, entry.key));
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(entry.value);
        ui.itemCreated(entry.key);
        continue;
      }
      if (overwriteWidgetTest && entry.key == 'test/widget_test.dart') {
        final file = File(_join(targetDir.path, entry.key));
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(entry.value);
        ui.itemCreated(entry.key);
        continue;
      }
      if (overwriteAnalysisOptions && entry.key == 'analysis_options.yaml') {
        final file = File(_join(targetDir.path, entry.key));
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(entry.value);
        ui.itemCreated(entry.key);
        continue;
      }
      writer.write(targetDir, entry.key, entry.value);
    }

    _updatePubspec(targetDir);
    _updateDevDependencies(targetDir);
    _writeConfig(targetDir);
    _updateSdkConstraint(targetDir);
    _updateGitIgnore(targetDir);
    PlatformConfigPatcher(
      ui: ui,
      nativeFlavors: nativeFlavors,
    ).patchAll(targetDir);
    CoreTemplateManifest.writeForProject(
      targetDir,
      state: state,
      network: network,
    );
    ui.itemCreated(CoreTemplateManifest.relativePath);
    console.line('');
    ui.success('🏗️  Architecture scaffold complete!');
  }

  /// Runs `dart format` on generated `lib` and `test` directories when `dart`
  /// is available so freshly created projects pass format checks cleanly.
  Future<void> formatProject(Directory targetDir) async {
    await DartImportNormalizer.formatProjectDir(processRunner, targetDir);
    CoreTemplateManifest.refreshTrackedHashes(targetDir);
  }

  bool updateDependencies(Directory targetDir) {
    final depsChanged = _updatePubspec(targetDir);
    final devDepsChanged = _updateDevDependencies(targetDir);
    return depsChanged || devDepsChanged;
  }

  Future<int> scaffoldDi(Directory targetDir) async {
    ui.step('DI      ', 'Updating dependency injection files...');
    console.line('');
    final packageName = _resolvePackageName(targetDir);
    var writtenCount = 0;
    final writer = FileWriter(
      force: force,
      onWrite: (path) {
        writtenCount += 1;
        ui.itemUpdated(path);
      },
      onSkip: (_) {},
    );

    void writeDiFile(String relativePath, String content) {
      final normalized = _normalizeDartFile(
        relativePath,
        content,
        packageName,
        targetDir,
      );
      writer.write(targetDir, relativePath, normalized);
    }

    writeDiFile('lib/core/di/app_di.dart', DiTemplates.di(state, network));
    if (state == StateManagement.riverpod) {
      writeDiFile(
        'lib/core/di/providers.dart',
        DiTemplates.riverpodProviders(),
      );
    }
    if (state == StateManagement.bloc) {
      writeDiFile('lib/core/di/injection.dart', DiTemplates.blocInjection());
      writeDiFile(
        'lib/core/di/injectable_module.dart',
        DiTemplates.blocInjectableModule(),
      );
      writeDiFile(
        'lib/core/di/injection.config.dart',
        DiTemplates.blocInjectionConfig(network),
      );
    }
    console.line('');
    ui.success('DI files updated.');
    return writtenCount;
  }

  Map<String, String> _buildFiles(Directory targetDir) {
    final packageName = _resolvePackageName(targetDir);
    final files = buildProjectFiles(
      state,
      projectName: packageName,
      network: network,
    );
    final docsName = projectName.isEmpty ? 'my_app' : projectName;
    files.putIfAbsent(
      'docs/PLAN.md',
      () => ProjectDocsTemplates.rootPlan(docsName),
    );
    files.putIfAbsent(
      'docs/HISTORY.md',
      () => ProjectDocsTemplates.rootHistory(docsName),
    );
    return {
      for (final entry in files.entries)
        entry.key: _normalizeDartFile(
          entry.key,
          entry.value,
          packageName,
          targetDir,
        ),
    };
  }

  String _normalizeDartFile(
    String relativePath,
    String content,
    String packageName,
    Directory projectDir,
  ) {
    if (!relativePath.endsWith('.dart')) return content;
    return DartImportNormalizer.normalizeContent(
      content,
      relativeFilePath: relativePath,
      packageName: packageName,
      projectDir: projectDir,
    );
  }

  void _writeConfig(Directory base) {
    final configFile = File(
      '${base.path}${Platform.pathSeparator}${ArcleConfig.filename}',
    );
    if (configFile.existsSync() && !force) return;
    final config = ArcleConfig(
      state: state,
      createdAt: DateTime.now(),
      network: network,
    ).toYaml();
    configFile.writeAsStringSync(config);
    ui.itemCreated(ArcleConfig.filename);
  }

  bool _updatePubspec(Directory base) {
    final pubspecFile = File(_join(base.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      ui.warn('pubspec.yaml not found; skipping dependency update.');
      return false;
    }

    final content = pubspecFile.readAsStringSync();
    if (!content.contains('dependencies:')) {
      ui.warn('pubspec.yaml has no dependencies section; skipping.');
      return false;
    }

    var updated = content;
    for (final dep in _dependencies()) {
      updated = dep.version == 'sdk:flutter'
          ? PubspecEditor.addSdkDependency(updated, dep.name)
          : PubspecEditor.addDependency(updated, dep.name, dep.version);
    }
    updated = PubspecEditor.ensureAssets(updated, const [
      'assets/images/',
      'assets/icons/',
      'assets/langs/',
    ]);

    if (updated == content) {
      ui.info('Dependencies already present.');
      return false;
    }

    pubspecFile.writeAsStringSync(updated);
    ui.itemUpdated('pubspec.yaml dependencies');
    return true;
  }

  bool _updateDevDependencies(Directory base) {
    final pubspecFile = File(_join(base.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      return false;
    }
    final content = pubspecFile.readAsStringSync();
    if (!content.contains('dev_dependencies:')) {
      return false;
    }

    var updated = content;
    if (state == StateManagement.bloc) {
      updated = PubspecEditor.addDevDependency(
        updated,
        'build_runner',
        '^2.15.1',
      );
      updated = PubspecEditor.addDevDependency(
        updated,
        'injectable_generator',
        '^3.0.2',
      );
    }
    updated = PubspecEditor.addDevDependency(updated, 'mocktail', '^1.0.4');

    if (updated == content) {
      return false;
    }
    pubspecFile.writeAsStringSync(updated);
    ui.itemUpdated('pubspec.yaml dev_dependencies');
    return true;
  }

  void _updateGitIgnore(Directory base) {
    final gitIgnoreFile = File(
      '${base.path}${Platform.pathSeparator}.gitignore',
    );
    const rules = '''

# ARCLE Environment configuration
.env
.env.*
!.env.example
''';
    if (!gitIgnoreFile.existsSync()) {
      gitIgnoreFile.writeAsStringSync(rules.trimLeft());
      ui.itemCreated('.gitignore');
      return;
    }

    final content = gitIgnoreFile.readAsStringSync();
    if (content.contains('.env')) {
      return;
    }

    gitIgnoreFile.writeAsStringSync('$content$rules');
    ui.itemUpdated('.gitignore');
  }

  List<_Dependency> _dependencies() {
    final overrideVersion = (stateVersion == null || stateVersion!.isEmpty)
        ? null
        : stateVersion!;
    final deps = <_Dependency>[
      network.isHttp
          ? _Dependency('http', '^1.2.2')
          : _Dependency('dio', '^5.7.0'),
      _Dependency('flutter_secure_storage', '^10.0.0'),
      _Dependency('permission_handler', '^11.3.0'),
      _Dependency('flutter_local_notifications', '18.0.1'),
      _Dependency('timezone', '^0.10.0'),
      _Dependency('intl', '>=0.19.0 <0.21.0'),
      _Dependency('google_fonts', '^6.2.1'),
      _Dependency('flutter_svg', '^2.0.17'),
      _Dependency.sdk('flutter_localizations'),
    ];
    switch (state) {
      case StateManagement.bloc:
        deps.add(_Dependency('get_it', '^9.0.0'));
        deps.add(_Dependency('injectable', '^3.0.0'));
        deps.add(_Dependency('equatable', '^2.0.7'));
        deps.add(_Dependency('flutter_bloc', overrideVersion ?? '^9.0.0'));
        break;
      case StateManagement.getx:
        deps.add(_Dependency('get', overrideVersion ?? '^4.6.6'));
        break;
      case StateManagement.riverpod:
        deps.add(_Dependency('flutter_riverpod', overrideVersion ?? '^3.0.0'));
        deps.add(_Dependency('equatable', '^2.0.7'));
        break;
    }
    return deps;
  }

  String _join(String base, String relative) {
    final normalized = relative.replaceAll('/', Platform.pathSeparator);
    return '$base${Platform.pathSeparator}$normalized';
  }

  void _updateSdkConstraint(Directory base) {
    final pubspecFile = File(_join(base.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) return;
    final content = pubspecFile.readAsStringSync();
    final updated = PubspecEditor.updateSdkConstraint(
      content,
      '>=3.10.0 <4.0.0',
    );
    if (updated == content) return;
    pubspecFile.writeAsStringSync(updated);
    ui.itemUpdated('pubspec.yaml (SDK constraint)');
  }
}

class _Dependency {
  _Dependency(this.name, this.version);
  _Dependency.sdk(String name) : this(name, 'sdk:flutter');

  final String name;
  final String version;
}
