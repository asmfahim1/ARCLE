import 'dart:convert';
import 'dart:io';

import '../state_management.dart';
import '../templates/core/analysis_templates.dart';
import '../templates/core/dimensions_templates.dart';
import '../templates/core/route_templates.dart';
import '../templates/core/services_templates.dart';
import '../templates/core/utils_templates.dart';
import 'dart_import_normalizer.dart';
import 'pubspec_editor.dart';
import 'version.dart' as cli_version;

/// Tracks hashes of ARCLE-managed core files in `.arcle/manifest.json` so
/// `arcle upgrade --upgrade-core` can safely update unmodified files while
/// preserving developer customizations.
class CoreTemplateManifest {
  CoreTemplateManifest({
    required this.arcleVersion,
    required this.state,
    required this.network,
    required this.updatedAt,
    required this.files,
  });

  static const String relativePath = '.arcle/manifest.json';

  final String arcleVersion;
  final StateManagement state;
  final NetworkClient network;
  final String updatedAt;
  final Map<String, String> files;

  /// Deterministic, line-ending-normalized hash requiring no external packages.
  static String digest(String content) {
    final normalized = content.replaceAll('\r\n', '\n');
    final bytes = utf8.encode(normalized);
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (final byte in bytes) {
      h1 ^= byte;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 = ((h2 << 5) + h2 + byte) & 0xFFFFFFFF;
    }
    return '${bytes.length.toRadixString(16)}:'
        '${h1.toRadixString(16).padLeft(8, '0')}'
        '${h2.toRadixString(16).padLeft(8, '0')}';
  }

  /// Returns the normalized map of core files managed by ARCLE upgrades.
  static Map<String, String> managedFiles({
    required StateManagement state,
    required NetworkClient network,
    required Directory projectDir,
    String? packageName,
  }) {
    final resolvedPkg = packageName ?? _readPackageName(projectDir) ?? 'my_app';
    final raw = <String, String>{
      'analysis_options.yaml': AnalysisTemplates.analysisOptions(),
      'lib/core/theme_manager/dimensions.dart':
          DimensionsTemplates.dimensions(),
      'lib/core/network/result.dart': UtilsTemplates.utilsResult(),
      'lib/core/network/api_failure.dart': UtilsTemplates.utilsFailure(network),
      'lib/core/services/secure_storage_service.dart':
          ServicesTemplates.secureStorageService(state),
      'lib/core/services/session_manager.dart':
          ServicesTemplates.sessionManager(state),
      'lib/core/services/error_reporter.dart':
          ServicesTemplates.errorReporter(),
      'lib/core/route_handler/app_navigator.dart': RouteTemplates.navigator(
        state,
      ),
      'lib/core/route_handler/app_route_observer.dart':
          RouteTemplates.observer(),
    };
    return {
      for (final entry in raw.entries)
        entry.key: entry.key.endsWith('.dart')
            ? DartImportNormalizer.normalizeContent(
                entry.value,
                relativeFilePath: entry.key,
                packageName: resolvedPkg,
                projectDir: projectDir,
              )
            : entry.value,
    };
  }

  static CoreTemplateManifest? readFrom(Directory projectDir) {
    final file = File(_join(projectDir.path, relativePath));
    if (!file.existsSync()) return null;
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return null;
      final state =
          StateManagement.fromId(decoded['state']?.toString() ?? '') ??
          StateManagement.bloc;
      final network =
          NetworkClient.fromId(decoded['network']?.toString()) ??
          NetworkClient.defaultClient;
      final rawFiles = decoded['files'];
      final files = <String, String>{};
      if (rawFiles is Map) {
        for (final entry in rawFiles.entries) {
          files[entry.key.toString()] = entry.value.toString();
        }
      }
      return CoreTemplateManifest(
        arcleVersion:
            decoded['arcleVersion']?.toString() ?? cli_version.arcleVersion,
        state: state,
        network: network,
        updatedAt: decoded['updatedAt']?.toString() ?? '',
        files: files,
      );
    } catch (_) {
      return null;
    }
  }

  /// Writes initial `.arcle/manifest.json` capturing current on-disk or generated
  /// managed core hashes.
  static void writeForProject(
    Directory projectDir, {
    required StateManagement state,
    required NetworkClient network,
    Map<String, String>? precomputedFiles,
  }) {
    final files =
        precomputedFiles ??
        managedFiles(state: state, network: network, projectDir: projectDir);
    final hashes = <String, String>{};
    for (final entry in files.entries) {
      final diskFile = File(_join(projectDir.path, entry.key));
      final source = diskFile.existsSync()
          ? diskFile.readAsStringSync()
          : entry.value;
      hashes[entry.key] = digest(source);
    }
    _writeJson(
      projectDir,
      CoreTemplateManifest(
        arcleVersion: cli_version.arcleVersion,
        state: state,
        network: network,
        updatedAt: DateTime.now().toIso8601String(),
        files: hashes,
      ),
    );
  }

  /// Recomputes manifest digests from formatted files on disk when tracked.
  static void refreshTrackedHashes(Directory projectDir) {
    final existing = readFrom(projectDir);
    if (existing == null) return;
    final updated = <String, String>{};
    for (final entry in existing.files.entries) {
      final diskFile = File(_join(projectDir.path, entry.key));
      updated[entry.key] = diskFile.existsSync()
          ? digest(diskFile.readAsStringSync())
          : entry.value;
    }
    _writeJson(
      projectDir,
      CoreTemplateManifest(
        arcleVersion: cli_version.arcleVersion,
        state: existing.state,
        network: existing.network,
        updatedAt: DateTime.now().toIso8601String(),
        files: updated,
      ),
    );
  }

  /// Safely upgrades unmodified managed core files and writes updated manifest.
  static CoreUpgradeResult upgradeCoreFiles(
    Directory projectDir, {
    required StateManagement state,
    required NetworkClient network,
    bool force = false,
  }) {
    final existingManifest = readFrom(projectDir);
    final rawDesiredFiles = managedFiles(
      state: state,
      network: network,
      projectDir: projectDir,
    );
    final desiredFiles = _formatManagedDartFiles(rawDesiredFiles);
    final updatedHashes = <String, String>{...?existingManifest?.files};

    final created = <String>[];
    final updated = <String>[];
    final unchanged = <String>[];
    final skippedModified = <String>[];

    for (final entry in desiredFiles.entries) {
      final relPath = entry.key;
      final desiredContent = entry.value;
      final desiredHash = digest(desiredContent);
      final diskFile = File(_join(projectDir.path, relPath));

      if (!diskFile.existsSync()) {
        diskFile.parent.createSync(recursive: true);
        diskFile.writeAsStringSync(desiredContent);
        created.add(relPath);
        updatedHashes[relPath] = desiredHash;
        continue;
      }

      final diskContent = diskFile.readAsStringSync();
      final diskHash = digest(diskContent);
      if (diskHash == desiredHash) {
        unchanged.add(relPath);
        updatedHashes[relPath] = desiredHash;
        continue;
      }

      final baselineHash = existingManifest?.files[relPath];
      final isUnmodified = baselineHash != null && baselineHash == diskHash;
      if (isUnmodified || force) {
        diskFile.writeAsStringSync(desiredContent);
        updated.add(relPath);
        updatedHashes[relPath] = desiredHash;
      } else {
        skippedModified.add(relPath);
      }
    }

    _writeJson(
      projectDir,
      CoreTemplateManifest(
        arcleVersion: cli_version.arcleVersion,
        state: state,
        network: network,
        updatedAt: DateTime.now().toIso8601String(),
        files: updatedHashes,
      ),
    );

    return CoreUpgradeResult(
      created: created,
      updated: updated,
      unchanged: unchanged,
      skippedModified: skippedModified,
    );
  }

  static Map<String, String> _formatManagedDartFiles(
    Map<String, String> files,
  ) {
    final dartKeys = files.keys.where((k) => k.endsWith('.dart')).toList();
    if (dartKeys.isEmpty) return files;

    Directory? stagingDir;
    try {
      stagingDir = Directory.systemTemp.createTempSync('arcle_manifest_fmt_');
      for (final rel in dartKeys) {
        final outFile = File(_join(stagingDir.path, rel));
        outFile.parent.createSync(recursive: true);
        outFile.writeAsStringSync(files[rel]!);
      }
      final res = Process.runSync(
        'dart',
        const ['format', '.'],
        workingDirectory: stagingDir.path,
        runInShell: true,
      );
      if (res.exitCode != 0) return files;

      final formatted = Map<String, String>.from(files);
      for (final rel in dartKeys) {
        final formattedFile = File(_join(stagingDir.path, rel));
        if (formattedFile.existsSync()) {
          formatted[rel] = formattedFile.readAsStringSync();
        }
      }
      return formatted;
    } catch (_) {
      return files;
    } finally {
      try {
        stagingDir?.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  static void _writeJson(Directory projectDir, CoreTemplateManifest manifest) {
    final file = File(_join(projectDir.path, relativePath));
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync(
      '${encoder.convert({'arcleVersion': manifest.arcleVersion, 'state': manifest.state.id, 'network': manifest.network.id, 'updatedAt': manifest.updatedAt, 'files': manifest.files})}\n',
    );
  }

  static String? _readPackageName(Directory projectDir) {
    final pubspec = File(_join(projectDir.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final name = PubspecEditor.readValue(pubspec.readAsStringSync(), 'name');
    return (name == null || name.isEmpty) ? null : name;
  }

  static String _join(String base, String relative) {
    final norm = relative.replaceAll('/', Platform.pathSeparator);
    return '$base${Platform.pathSeparator}$norm';
  }
}

class CoreUpgradeResult {
  const CoreUpgradeResult({
    this.created = const [],
    this.updated = const [],
    this.unchanged = const [],
    this.skippedModified = const [],
  });

  final List<String> created;
  final List<String> updated;
  final List<String> unchanged;
  final List<String> skippedModified;
}
