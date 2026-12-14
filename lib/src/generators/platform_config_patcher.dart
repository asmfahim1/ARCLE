import 'dart:io';

import '../ui/cli_ui.dart';

/// Patches Android Gradle/Manifest/ProGuard and iOS Podfile/Info.plist
/// configuration for newly scaffolded Flutter applications.
class PlatformConfigPatcher {
  PlatformConfigPatcher({required this.ui, this.nativeFlavors = false});

  final CliUi ui;
  final bool nativeFlavors;

  /// Returns `true` when Android `productFlavors` defines [flavor].
  static bool hasAndroidFlavor(Directory projectDir, String flavor) {
    final escaped = RegExp.escape(flavor);
    for (final rel in const [
      'android/app/build.gradle',
      'android/app/build.gradle.kts',
    ]) {
      final gradleFile = File(
        '${projectDir.path}${Platform.pathSeparator}'
        '${rel.replaceAll('/', Platform.pathSeparator)}',
      );
      if (!gradleFile.existsSync()) continue;
      final content = gradleFile.readAsStringSync();
      if (!content.contains('productFlavors')) continue;
      final pattern = RegExp(
        'productFlavors\\s*\\{[\\s\\S]*?'
        '(create\\s*\\(\\s*["\\\']$escaped["\\\']\\s*\\)|\\b$escaped\\s*\\{)',
      );
      if (pattern.hasMatch(content)) return true;
    }
    return false;
  }

  /// Detects a default release flavor (`prod` if configured, or the first
  /// declared Android product flavor) or returns `null` when unflavored.
  static String? detectDefaultReleaseFlavor(Directory projectDir) {
    if (hasAndroidFlavor(projectDir, 'prod')) {
      return 'prod';
    }
    for (final rel in const [
      'android/app/build.gradle',
      'android/app/build.gradle.kts',
    ]) {
      final gradleFile = File(
        '${projectDir.path}${Platform.pathSeparator}'
        '${rel.replaceAll('/', Platform.pathSeparator)}',
      );
      if (!gradleFile.existsSync()) continue;
      final content = gradleFile.readAsStringSync();
      final blockStart = RegExp(r'productFlavors\s*\{').firstMatch(content);
      if (blockStart == null) continue;
      final tail = content.substring(blockStart.end);
      final flavorMatch = RegExp(
        r'''create\s*\(\s*["']([A-Za-z0-9_]+)["']\s*\)|([A-Za-z0-9_]+)\s*\{''',
      ).firstMatch(tail);
      final detected = flavorMatch?.group(1) ?? flavorMatch?.group(2);
      if (detected != null && detected.isNotEmpty) return detected;
    }
    return null;
  }

  void patchAll(Directory base) {
    updateAndroidGradle(base);
    updateIOSPodfile(base);
    updateIOSInfoPlist(base);
  }

  void updateAndroidGradle(Directory base) {
    final androidDir = Directory(
      '${base.path}${Platform.pathSeparator}android',
    );
    if (!androidDir.existsSync()) {
      ui.warn('Android folder not found; skipping Gradle updates.');
      return;
    }

    final versions = _resolveAndroidBuildVersions(androidDir);
    _updateSettingsGradle(androidDir, versions);
    _updateGradleWrapper(androidDir, versions);
    _updateAppBuildGradle(androidDir);
    _updateAndroidManifest(androidDir);
    _ensureProguardRules(androidDir);
  }

  void _updateSettingsGradle(
    Directory androidDir,
    _AndroidBuildVersions versions,
  ) {
    final agpVersion = versions.agpVersion;
    final kotlinVersion = versions.kotlinVersion;
    if (agpVersion == null && kotlinVersion == null) return;
    final files = [
      File('${androidDir.path}${Platform.pathSeparator}settings.gradle'),
      File('${androidDir.path}${Platform.pathSeparator}settings.gradle.kts'),
    ];

    for (final file in files) {
      if (!file.existsSync()) continue;
      final content = file.readAsStringSync();
      var updated = content;
      if (agpVersion != null) {
        updated = _replacePluginVersion(
          updated,
          'com.android.application',
          agpVersion,
        );
      }
      if (kotlinVersion != null) {
        updated = _replacePluginVersion(
          updated,
          'org.jetbrains.kotlin.android',
          kotlinVersion,
        );
      }
      if (updated == content) continue;
      file.writeAsStringSync(updated);
      ui.itemUpdated(
        'android${Platform.pathSeparator}${file.uri.pathSegments.last}',
      );
    }
  }

  String _replacePluginVersion(
    String content,
    String pluginId,
    String version,
  ) {
    final pattern = RegExp(
      'id\\s+["\\\']$pluginId["\\\']\\s+version\\s+["\\\']([^"\\\']+)["\\\']',
    );
    if (!pattern.hasMatch(content)) return content;
    return content.replaceAllMapped(pattern, (match) {
      return match.group(0)!.replaceAll(match.group(1)!, version);
    });
  }

  _AndroidBuildVersions _resolveAndroidBuildVersions(Directory androidDir) {
    final flutterRoot = _detectFlutterRoot();
    final templateVersions = flutterRoot == null
        ? null
        : _readFlutterTemplateVersions(flutterRoot);

    final existingAgp = _readPluginVersionFromSettings(
      androidDir,
      'com.android.application',
    );
    final existingKotlin = _readPluginVersionFromSettings(
      androidDir,
      'org.jetbrains.kotlin.android',
    );
    final existingGradle = _readGradleWrapperVersion(androidDir);

    return _AndroidBuildVersions(
      agpVersion: templateVersions?.agpVersion ?? existingAgp,
      kotlinVersion: templateVersions?.kotlinVersion ?? existingKotlin,
      gradleVersion: templateVersions?.gradleVersion ?? existingGradle,
    );
  }

  String? _detectFlutterRoot() {
    final envRoot = Platform.environment['FLUTTER_ROOT'];
    if (envRoot != null && envRoot.isNotEmpty) {
      final dir = Directory(envRoot);
      if (dir.existsSync()) return dir.path;
    }

    try {
      final isWindows = Platform.isWindows;
      final result = Process.runSync(isWindows ? 'where' : 'which', [
        'flutter',
      ], runInShell: true);
      if (result.exitCode != 0) return null;
      final output = result.stdout.toString().trim();
      if (output.isEmpty) return null;
      final firstLine = output.split(RegExp(r'\r?\n')).first.trim();
      if (firstLine.isEmpty) return null;
      final flutterFile = File(firstLine);
      final binDir = flutterFile.parent;
      final rootDir = binDir.parent;
      if (rootDir.existsSync()) return rootDir.path;
    } catch (_) {
      return null;
    }
    return null;
  }

  _AndroidBuildVersions? _readFlutterTemplateVersions(String flutterRoot) {
    final templatesDir = Directory(
      _join(flutterRoot, 'packages/flutter_tools/templates'),
    );
    if (!templatesDir.existsSync()) return null;

    final settingsFile = _findTemplateFile(
      templatesDir,
      [
        'app/android.tmpl/settings.gradle',
        'app/android.tmpl/settings.gradle.kts',
        'app/android-kotlin.tmpl/settings.gradle',
        'app/android-kotlin.tmpl/settings.gradle.kts',
        'app/android-java.tmpl/settings.gradle',
        'app/android-java.tmpl/settings.gradle.kts',
      ],
      {'settings.gradle', 'settings.gradle.kts'},
    );

    String? agpVersion;
    String? kotlinVersion;
    if (settingsFile != null) {
      final content = settingsFile.readAsStringSync();
      agpVersion = _extractPluginVersion(content, 'com.android.application');
      kotlinVersion = _extractPluginVersion(
        content,
        'org.jetbrains.kotlin.android',
      );
    }

    final gradleWrapperFile = _findTemplateFile(
      templatesDir,
      [
        'app/android.tmpl/gradle/wrapper/gradle-wrapper.properties',
        'app/android-kotlin.tmpl/gradle/wrapper/gradle-wrapper.properties',
        'app/android-java.tmpl/gradle/wrapper/gradle-wrapper.properties',
      ],
      {'gradle-wrapper.properties'},
    );

    String? gradleVersion;
    if (gradleWrapperFile != null) {
      final content = gradleWrapperFile.readAsStringSync();
      gradleVersion = _extractGradleVersion(content);
    }

    if (agpVersion == null && kotlinVersion == null && gradleVersion == null) {
      return null;
    }
    return _AndroidBuildVersions(
      agpVersion: agpVersion,
      kotlinVersion: kotlinVersion,
      gradleVersion: gradleVersion,
    );
  }

  File? _findTemplateFile(
    Directory templatesDir,
    List<String> relativePaths,
    Set<String> fallbackNames,
  ) {
    for (final relativePath in relativePaths) {
      final candidate = File(_join(templatesDir.path, relativePath));
      if (candidate.existsSync()) return candidate;
    }

    try {
      for (final entity in templatesDir.listSync(recursive: true)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (fallbackNames.contains(name)) {
          return entity;
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  String? _extractPluginVersion(String content, String pluginId) {
    final pattern = RegExp(
      'id\\s+["\\\']$pluginId["\\\']\\s+version\\s+["\\\']([^"\\\']+)["\\\']',
    );
    final match = pattern.firstMatch(content);
    return match?.group(1);
  }

  String? _extractGradleVersion(String content) {
    final distributionPattern = RegExp(r'distributionUrl=.*');
    final distributionMatch = distributionPattern.firstMatch(content);
    if (distributionMatch == null) return null;
    final versionPattern = RegExp(r'gradle-([0-9.]+)-');
    final versionMatch = versionPattern.firstMatch(distributionMatch.group(0)!);
    return versionMatch?.group(1);
  }

  String? _readPluginVersionFromSettings(
    Directory androidDir,
    String pluginId,
  ) {
    final files = [
      File('${androidDir.path}${Platform.pathSeparator}settings.gradle'),
      File('${androidDir.path}${Platform.pathSeparator}settings.gradle.kts'),
    ];
    for (final file in files) {
      if (!file.existsSync()) continue;
      final content = file.readAsStringSync();
      final version = _extractPluginVersion(content, pluginId);
      if (version != null) return version;
    }
    return null;
  }

  String? _readGradleWrapperVersion(Directory androidDir) {
    final file = File(
      '${androidDir.path}${Platform.pathSeparator}gradle'
      '${Platform.pathSeparator}wrapper'
      '${Platform.pathSeparator}gradle-wrapper.properties',
    );
    if (!file.existsSync()) return null;
    final content = file.readAsStringSync();
    return _extractGradleVersion(content);
  }

  void _updateGradleWrapper(
    Directory androidDir,
    _AndroidBuildVersions versions,
  ) {
    final file = File(
      '${androidDir.path}${Platform.pathSeparator}gradle'
      '${Platform.pathSeparator}wrapper'
      '${Platform.pathSeparator}gradle-wrapper.properties',
    );
    if (!file.existsSync()) return;
    final gradleVersion = versions.gradleVersion;
    if (gradleVersion == null) return;
    final content = file.readAsStringSync();
    final pattern = RegExp(r'distributionUrl=.*');
    final replacement =
        'distributionUrl=https\\://services.gradle.org/distributions/gradle-$gradleVersion-all.zip';
    final updated = pattern.hasMatch(content)
        ? content.replaceFirst(pattern, replacement)
        : content;
    if (updated == content) return;
    file.writeAsStringSync(updated);
    ui.itemUpdated(
      'android${Platform.pathSeparator}gradle${Platform.pathSeparator}wrapper'
      '${Platform.pathSeparator}gradle-wrapper.properties',
    );
  }

  void _updateAppBuildGradle(Directory androidDir) {
    final groovyFile = File(
      '${androidDir.path}${Platform.pathSeparator}app'
      '${Platform.pathSeparator}build.gradle',
    );
    final kotlinFile = File(
      '${androidDir.path}${Platform.pathSeparator}app'
      '${Platform.pathSeparator}build.gradle.kts',
    );

    if (groovyFile.existsSync()) {
      _updateAppBuildGradleGroovy(groovyFile);
    } else if (kotlinFile.existsSync()) {
      _updateAppBuildGradleKotlin(kotlinFile);
    }
  }

  void _updateAppBuildGradleGroovy(File file) {
    final content = file.readAsStringSync();
    final lines = content.split('\n');
    var changed = false;

    changed = _ensureAndroidSdkVersionsGroovy(lines) || changed;

    if (!_containsLine(lines, 'coreLibraryDesugaringEnabled true')) {
      changed = _ensureCoreLibraryDesugaringEnabled(lines) || changed;
    }

    if (!_containsLine(
      lines,
      "coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'",
    )) {
      changed = _ensureCoreLibraryDesugaringDependency(lines) || changed;
    }

    if (!_containsLine(lines, 'proguard-rules.pro')) {
      changed = _ensureProguardInAppBuildGradleGroovy(lines) || changed;
    }

    if (nativeFlavors && !_containsLinePattern(lines, r'productFlavors\s*\{')) {
      changed = _ensureNativeFlavorsGroovy(lines) || changed;
    }

    if (!_containsLine(lines, 'flutter {')) {
      lines.add('');
      lines.add('flutter {');
      lines.add('  source = "../.."');
      lines.add('}');
      changed = true;
    } else if (!_containsLine(lines, 'source = "../.."')) {
      changed = _ensureFlutterSource(lines) || changed;
    }

    if (!changed) return;
    file.writeAsStringSync(lines.join('\n'));
    ui.itemUpdated(
      'android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle',
    );
  }

  void _updateAppBuildGradleKotlin(File file) {
    final content = file.readAsStringSync();
    final lines = content.split('\n');
    var changed = false;

    changed = _ensureAndroidSdkVersionsKotlin(lines) || changed;

    if (!_containsLinePattern(
      lines,
      r'isCoreLibraryDesugaringEnabled\s*=\s*true',
    )) {
      changed = _ensureCoreLibraryDesugaringEnabledKotlin(lines) || changed;
    }

    if (!_containsLinePattern(lines, r'coreLibraryDesugaring\s*\(')) {
      changed = _ensureCoreLibraryDesugaringDependencyKotlin(lines) || changed;
    }

    if (!_containsLine(lines, 'proguard-rules.pro')) {
      changed = _ensureProguardInAppBuildGradleKotlin(lines) || changed;
    }

    if (nativeFlavors && !_containsLinePattern(lines, r'productFlavors\s*\{')) {
      changed = _ensureNativeFlavorsKotlin(lines) || changed;
    }

    if (!_containsLine(lines, 'flutter {')) {
      lines.add('');
      lines.add('flutter {');
      lines.add('    source = "../.."');
      lines.add('}');
      changed = true;
    } else if (!_containsLinePattern(lines, r'source\s*=\s*"\.\./\.\."')) {
      changed = _ensureFlutterSourceKotlin(lines) || changed;
    }

    if (!changed) return;
    file.writeAsStringSync(lines.join('\n'));
    ui.itemUpdated(
      'android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle.kts',
    );
  }

  bool _ensureNativeFlavorsGroovy(List<String> lines) {
    return _insertBeforeBlockEnd(
      lines,
      'android {',
      (indent) => [
        '$indent    flavorDimensions "default"',
        '$indent    productFlavors {',
        '$indent        stag {',
        '$indent            dimension "default"',
        '$indent            applicationIdSuffix ".stag"',
        '$indent            versionNameSuffix "-stag"',
        '$indent        }',
        '$indent        prod {',
        '$indent            dimension "default"',
        '$indent        }',
        '$indent    }',
      ],
    );
  }

  bool _ensureNativeFlavorsKotlin(List<String> lines) {
    return _insertBeforeBlockEnd(
      lines,
      'android {',
      (indent) => [
        '$indent    flavorDimensions += "default"',
        '$indent    productFlavors {',
        '$indent        create("stag") {',
        '$indent            dimension = "default"',
        '$indent            applicationIdSuffix = ".stag"',
        '$indent            versionNameSuffix = "-stag"',
        '$indent        }',
        '$indent        create("prod") {',
        '$indent            dimension = "default"',
        '$indent        }',
        '$indent    }',
      ],
    );
  }

  bool _insertBeforeBlockEnd(
    List<String> lines,
    String blockPrefix,
    List<String> Function(String indent) buildAdditions,
  ) {
    final startIndex = lines.indexWhere(
      (line) => line.trim().startsWith(blockPrefix),
    );
    if (startIndex == -1) return false;
    var depth = 0;
    for (var i = startIndex; i < lines.length; i++) {
      final line = lines[i];
      for (var c = 0; c < line.length; c++) {
        if (line[c] == '{') {
          depth++;
        } else if (line[c] == '}') {
          depth--;
          if (depth == 0) {
            final indent = _leadingWhitespace(lines[startIndex]);
            lines.insertAll(i, buildAdditions(indent));
            return true;
          }
        }
      }
    }
    return false;
  }

  bool _ensureAndroidSdkVersionsGroovy(List<String> lines) {
    var changed = false;
    changed =
        _replaceOrInsertAndroidLine(
          lines,
          patterns: [r'^\s*compileSdk\s+\S+', r'^\s*compileSdkVersion\s+\S+'],
          replacement: 'compileSdk 35',
        ) ||
        changed;
    changed =
        _replaceOrInsertDefaultConfigLine(
          lines,
          patterns: [r'^\s*minSdk\s+\S+', r'^\s*minSdkVersion\s+\S+'],
          replacement: 'minSdk 21',
        ) ||
        changed;
    changed =
        _replaceOrInsertDefaultConfigLine(
          lines,
          patterns: [r'^\s*targetSdk\s+\S+', r'^\s*targetSdkVersion\s+\S+'],
          replacement: 'targetSdk 35',
        ) ||
        changed;
    return changed;
  }

  bool _ensureAndroidSdkVersionsKotlin(List<String> lines) {
    var changed = false;
    changed =
        _replaceOrInsertAndroidLine(
          lines,
          patterns: [r'^\s*compileSdk\s*=\s*\S+', r'^\s*compileSdk\s+\S+'],
          replacement: 'compileSdk = 35',
        ) ||
        changed;
    changed =
        _replaceOrInsertDefaultConfigLine(
          lines,
          patterns: [
            r'^\s*minSdk\s*=\s*\S+',
            r'^\s*minSdk\s+\S+',
            r'^\s*minSdkVersion\s*\(\s*\S+\s*\)',
          ],
          replacement: 'minSdk = 21',
        ) ||
        changed;
    changed =
        _replaceOrInsertDefaultConfigLine(
          lines,
          patterns: [
            r'^\s*targetSdk\s*=\s*\S+',
            r'^\s*targetSdk\s+\S+',
            r'^\s*targetSdkVersion\s*\(\s*\S+\s*\)',
          ],
          replacement: 'targetSdk = 35',
        ) ||
        changed;
    return changed;
  }

  bool _replaceOrInsertAndroidLine(
    List<String> lines, {
    required List<String> patterns,
    required String replacement,
  }) {
    if (_replaceMatchingLine(lines, patterns, replacement)) {
      return true;
    }

    final androidIndex = lines.indexWhere(
      (line) => line.trim().startsWith('android {'),
    );
    if (androidIndex == -1) return false;
    final indent = _leadingWhitespace(lines[androidIndex]);
    lines.insert(androidIndex + 1, '$indent  $replacement');
    return true;
  }

  bool _replaceOrInsertDefaultConfigLine(
    List<String> lines, {
    required List<String> patterns,
    required String replacement,
  }) {
    if (_replaceMatchingLine(lines, patterns, replacement)) {
      return true;
    }

    final defaultConfigIndex = lines.indexWhere(
      (line) => line.trim().startsWith('defaultConfig {'),
    );
    if (defaultConfigIndex != -1) {
      final indent = _leadingWhitespace(lines[defaultConfigIndex]);
      lines.insert(defaultConfigIndex + 1, '$indent    $replacement');
      return true;
    }

    final androidIndex = lines.indexWhere(
      (line) => line.trim().startsWith('android {'),
    );
    if (androidIndex == -1) return false;
    final indent = _leadingWhitespace(lines[androidIndex]);
    lines.insertAll(androidIndex + 1, [
      '$indent  defaultConfig {',
      '$indent    $replacement',
      '$indent  }',
    ]);
    return true;
  }

  bool _replaceMatchingLine(
    List<String> lines,
    List<String> patterns,
    String replacement,
  ) {
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      for (final pattern in patterns) {
        final regex = RegExp(pattern);
        if (!regex.hasMatch(line)) continue;
        final indent = _leadingWhitespace(line);
        final updatedLine = '$indent$replacement';
        if (lines[i] == updatedLine) return false;
        lines[i] = updatedLine;
        return true;
      }
    }
    return false;
  }

  bool _ensureCoreLibraryDesugaringEnabledKotlin(List<String> lines) {
    final compileIndex = lines.indexWhere(
      (line) => line.trim().startsWith('compileOptions {'),
    );
    if (compileIndex != -1) {
      final indent = _leadingWhitespace(lines[compileIndex]);
      lines.insert(
        compileIndex + 1,
        '$indent    isCoreLibraryDesugaringEnabled = true',
      );
      return true;
    }

    final androidIndex = lines.indexWhere(
      (line) => line.trim().startsWith('android {'),
    );
    if (androidIndex == -1) return false;
    final indent = _leadingWhitespace(lines[androidIndex]);
    lines.insertAll(androidIndex + 1, [
      '$indent    compileOptions {',
      '$indent        isCoreLibraryDesugaringEnabled = true',
      '$indent    }',
    ]);
    return true;
  }

  bool _ensureCoreLibraryDesugaringDependencyKotlin(List<String> lines) {
    final depsIndex = lines.indexWhere(
      (line) => line.trim().startsWith('dependencies {'),
    );
    if (depsIndex == -1) {
      lines.add('');
      lines.add('dependencies {');
      lines.add(
        '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")',
      );
      lines.add('}');
      return true;
    }
    final indent = _leadingWhitespace(lines[depsIndex]);
    lines.insert(
      depsIndex + 1,
      '$indent    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")',
    );
    return true;
  }

  bool _ensureFlutterSourceKotlin(List<String> lines) {
    final flutterIndex = lines.indexWhere(
      (line) => line.trim().startsWith('flutter {'),
    );
    if (flutterIndex == -1) return false;
    final indent = _leadingWhitespace(lines[flutterIndex]);
    lines.insert(flutterIndex + 1, '$indent    source = "../.."');
    return true;
  }

  bool _containsLinePattern(List<String> lines, String pattern) {
    final regex = RegExp(pattern);
    return lines.any((line) => regex.hasMatch(line));
  }

  bool _ensureCoreLibraryDesugaringEnabled(List<String> lines) {
    final compileIndex = lines.indexWhere(
      (line) => line.trim().startsWith('compileOptions {'),
    );
    if (compileIndex != -1) {
      final indent = _leadingWhitespace(lines[compileIndex]);
      lines.insert(
        compileIndex + 1,
        '$indent  coreLibraryDesugaringEnabled true',
      );
      return true;
    }

    final androidIndex = lines.indexWhere(
      (line) => line.trim().startsWith('android {'),
    );
    if (androidIndex == -1) return false;
    final indent = _leadingWhitespace(lines[androidIndex]);
    lines.insertAll(androidIndex + 1, [
      '$indent  compileOptions {',
      '$indent    coreLibraryDesugaringEnabled true',
      '$indent  }',
    ]);
    return true;
  }

  bool _ensureCoreLibraryDesugaringDependency(List<String> lines) {
    final depsIndex = lines.indexWhere(
      (line) => line.trim().startsWith('dependencies {'),
    );
    if (depsIndex == -1) {
      lines.add('');
      lines.add('dependencies {');
      lines.add(
        "  coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'",
      );
      lines.add('}');
      return true;
    }
    final indent = _leadingWhitespace(lines[depsIndex]);
    lines.insert(
      depsIndex + 1,
      "$indent  coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'",
    );
    return true;
  }

  bool _ensureFlutterSource(List<String> lines) {
    final flutterIndex = lines.indexWhere(
      (line) => line.trim().startsWith('flutter {'),
    );
    if (flutterIndex == -1) return false;
    final indent = _leadingWhitespace(lines[flutterIndex]);
    lines.insert(flutterIndex + 1, '$indent  source = "../.."');
    return true;
  }

  bool _ensureProguardInAppBuildGradleGroovy(List<String> lines) {
    final releaseIndex = lines.indexWhere(
      (line) => line.trim().startsWith('release {'),
    );
    if (releaseIndex == -1) return false;
    final indent = _leadingWhitespace(lines[releaseIndex]);
    final additions = <String>[
      if (!_containsLinePattern(lines, r'^\s*minifyEnabled\s+true'))
        '$indent        minifyEnabled true',
      if (!_containsLinePattern(lines, r'^\s*shrinkResources\s+true'))
        '$indent        shrinkResources true',
      "$indent        proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'",
    ];
    lines.insertAll(releaseIndex + 1, additions);
    return true;
  }

  bool _ensureProguardInAppBuildGradleKotlin(List<String> lines) {
    final releaseIndex = lines.indexWhere(
      (line) =>
          line.trim().startsWith('release {') ||
          line.trim().startsWith('getByName("release") {'),
    );
    if (releaseIndex == -1) return false;
    final indent = _leadingWhitespace(lines[releaseIndex]);
    final additions = <String>[
      if (!_containsLinePattern(lines, r'^\s*isMinifyEnabled\s*=\s*true'))
        '$indent        isMinifyEnabled = true',
      if (!_containsLinePattern(lines, r'^\s*isShrinkResources\s*=\s*true'))
        '$indent        isShrinkResources = true',
      '$indent        proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
    ];
    lines.insertAll(releaseIndex + 1, additions);
    return true;
  }

  void _updateAndroidManifest(Directory androidDir) {
    final manifest = File(
      '${androidDir.path}${Platform.pathSeparator}app${Platform.pathSeparator}src${Platform.pathSeparator}main${Platform.pathSeparator}AndroidManifest.xml',
    );
    if (!manifest.existsSync()) return;
    final original = manifest.readAsStringSync();
    if (original.contains('android:allowBackup=')) return;
    final updated = original.replaceFirstMapped(
      RegExp(r'<application\b([^>]*)>'),
      (match) =>
          '<application\n        android:allowBackup="false"${match.group(1)}>',
    );
    if (updated == original) return;
    manifest.writeAsStringSync(updated);
    ui.itemUpdated(
      'android${Platform.pathSeparator}app${Platform.pathSeparator}src${Platform.pathSeparator}main${Platform.pathSeparator}AndroidManifest.xml',
    );
  }

  void _ensureProguardRules(Directory androidDir) {
    final appDir = Directory('${androidDir.path}${Platform.pathSeparator}app');
    if (!appDir.existsSync()) return;

    final proguardFile = File(
      '${appDir.path}${Platform.pathSeparator}proguard-rules.pro',
    );
    if (!proguardFile.existsSync()) {
      const proguardContent = '''
# ARCLE ProGuard Rules for Android Release Builds

# Flutter wrapper rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.**  { *; }

# Prevent obfuscation of serializable / model classes if using reflection
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes InnerClasses
-keepattributes EnclosingMethod

# Suppress ProGuard warnings for missing references from plugins
-dontwarn io.flutter.embedding.**
''';
      proguardFile.writeAsStringSync(proguardContent);
      ui.itemCreated(
        'android${Platform.pathSeparator}app${Platform.pathSeparator}proguard-rules.pro',
      );
    }
  }

  void updateIOSPodfile(Directory base) {
    final iosDir = Directory('${base.path}${Platform.pathSeparator}ios');
    if (!iosDir.existsSync()) {
      ui.warn('iOS folder not found; skipping Podfile updates.');
      return;
    }

    final podfile = File('${iosDir.path}${Platform.pathSeparator}Podfile');
    if (!podfile.existsSync()) {
      ui.warn('Podfile not found; skipping iOS configuration.');
      return;
    }

    var content = podfile.readAsStringSync();
    var changed = false;

    if (!content.contains('platform :ios')) {
      final lines = content.split('\n');
      var insertIndex = 0;
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].trim().startsWith('#') && lines[i].trim().isNotEmpty) {
          insertIndex = i;
          break;
        }
      }
      lines.insert(insertIndex, "platform :ios, '13.0'\n");
      content = lines.join('\n');
      changed = true;
    } else if (content.contains("platform :ios, '")) {
      content = content.replaceAllMapped(
        RegExp(r"platform :ios, '(\d+\.\d+)'"),
        (match) {
          final currentVersion = match.group(1)!;
          final major = int.parse(currentVersion.split('.')[0]);
          if (major < 13) {
            return "platform :ios, '13.0'";
          }
          return match.group(0)!;
        },
      );
      if (content != podfile.readAsStringSync()) {
        changed = true;
      }
    }

    if (!content.contains('post_install do |installer|')) {
      content += '''

post_install do |installer|
  installer.pods_project.targets.each do |target|
    installer.pods_project.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '13.0'
    end
  end
end
''';
      changed = true;
    }

    if (!changed) {
      ui.info('iOS Podfile already configured.');
      return;
    }

    podfile.writeAsStringSync(content);
    ui.itemUpdated('ios${Platform.pathSeparator}Podfile');
  }

  void updateIOSInfoPlist(Directory base) {
    final iosDir = Directory('${base.path}${Platform.pathSeparator}ios');
    if (!iosDir.existsSync()) {
      return;
    }

    final infoPlistPath =
        '${iosDir.path}${Platform.pathSeparator}Runner${Platform.pathSeparator}Info.plist';
    final infoPlist = File(infoPlistPath);
    if (!infoPlist.existsSync()) {
      ui.warn('Info.plist not found; skipping permission descriptions.');
      return;
    }

    var content = infoPlist.readAsStringSync();
    var changed = false;

    final permissionDescriptions = {
      'NSCameraUsageDescription':
          'This app needs camera access to take photos and videos.',
      'NSPhotoLibraryUsageDescription':
          'This app needs access to your photo library.',
      'NSPhotoLibraryAddUsageDescription':
          'This app needs permission to save photos to your photo library.',
      'NSMicrophoneUsageDescription':
          'This app needs microphone access for audio recording.',
      'NSLocationWhenInUseUsageDescription':
          'This app needs your location when in use.',
      'NSLocationAlwaysAndWhenInUseUsageDescription':
          'This app needs your location for better service.',
      'NSContactsUsageDescription': 'This app needs access to your contacts.',
      'NSCalendarsUsageDescription': 'This app needs access to your calendar.',
    };

    for (final entry in permissionDescriptions.entries) {
      final key = entry.key;
      final value = entry.value;

      if (content.contains('<key>$key</key>')) {
        continue;
      }

      final insertPoint = content.lastIndexOf('</dict>');
      if (insertPoint != -1) {
        final permissionEntry =
            '\t<key>$key</key>\n\t<string>$value</string>\n';
        content =
            content.substring(0, insertPoint) +
            permissionEntry +
            content.substring(insertPoint);
        changed = true;
      }
    }

    if (!changed) {
      ui.info('iOS Info.plist permissions already configured.');
      return;
    }

    infoPlist.writeAsStringSync(content);
    ui.itemUpdated(
      'ios${Platform.pathSeparator}Runner${Platform.pathSeparator}Info.plist',
    );
  }

  bool _containsLine(List<String> lines, String match) {
    return lines.any((line) => line.trim() == match);
  }

  String _leadingWhitespace(String line) {
    return line.substring(0, line.length - line.trimLeft().length);
  }

  String _join(String base, String relative) {
    final normalized = relative.replaceAll('/', Platform.pathSeparator);
    return '$base${Platform.pathSeparator}$normalized';
  }
}

class _AndroidBuildVersions {
  const _AndroidBuildVersions({
    this.agpVersion,
    this.kotlinVersion,
    this.gradleVersion,
  });

  final String? agpVersion;
  final String? kotlinVersion;
  final String? gradleVersion;
}
