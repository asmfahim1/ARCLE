/// Centralized, idempotent `pubspec.yaml` editing helpers.
///
/// Replaces duplicated YAML line-patching helpers across `AddCommand`,
/// `DeleteCommand`, `LocalizationCommand`, `UpgradeCommand`, and
/// `ProjectGenerator`.
class PubspecEditor {
  const PubspecEditor._();

  static String? readValue(String content, String key) {
    final regex = RegExp('^$key\\s*:\\s*(.+)\$', multiLine: true);
    final match = regex.firstMatch(content);
    if (match == null) return null;
    var value = match.group(1)!.trim();
    final commentIndex = value.indexOf('#');
    if (commentIndex >= 0) {
      value = value.substring(0, commentIndex).trim();
    }
    if ((value.startsWith("'") && value.endsWith("'")) ||
        (value.startsWith('"') && value.endsWith('"'))) {
      value = value.substring(1, value.length - 1);
    }
    return value.trim();
  }

  static String addDependency(String content, String name, String version) {
    return _addToSection(content, 'dependencies', name, version);
  }

  static String addSdkDependency(
    String content,
    String name, {
    String sdk = 'flutter',
  }) {
    final lines = content.split('\n');
    final sectionIdx = _findSectionIndex(lines, 'dependencies');
    if (sectionIdx == -1) return content;
    if (_hasPackageInSection(lines, sectionIdx, name)) return content;

    final indent = _detectIndent(lines, sectionIdx);
    lines.insert(sectionIdx + 1, '$indent$name:');
    lines.insert(sectionIdx + 2, '$indent  sdk: $sdk');
    return lines.join('\n');
  }

  static String addDevDependency(String content, String name, String version) {
    return _addToSection(content, 'dev_dependencies', name, version);
  }

  static String updateSdkConstraint(String content, String constraint) {
    final patterns = [
      RegExp(r'''sdk:\s*["']?>=?3\.\d+\.\d+\s*<?\s*\d+\.\d+\.\d+["']?'''),
      RegExp(r'''sdk:\s*["']?\^3\.\d+\.\d+["']?'''),
      RegExp(r'''sdk:\s*["']?>=3\.[0-9]+["']?'''),
    ];
    var updated = content;
    for (final pattern in patterns) {
      if (pattern.hasMatch(updated)) {
        updated = updated.replaceAll(pattern, 'sdk: "$constraint"');
        break;
      }
    }
    return updated;
  }

  static String replaceVersion(String content, String nextVersion) {
    final pattern = RegExp(r'^version\s*:\s*.+$', multiLine: true);
    if (!pattern.hasMatch(content)) return content;
    return content.replaceFirst(pattern, 'version: $nextVersion');
  }

  static String ensureAssets(String content, List<String> assetPaths) {
    final lines = content.split('\n');
    final flutterIndex = lines.indexWhere(
      (line) => line.trim() == 'flutter:' && !line.startsWith(' '),
    );
    if (flutterIndex == -1) return content;

    // Remove Flutter's default commented asset block to avoid misplaced entries.
    final cleaned = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('# To add assets') ||
          trimmed == '# assets:' ||
          trimmed.startsWith('#   - images/')) {
        continue;
      }
      cleaned.add(line);
    }

    final updatedLines = <String>[...cleaned];
    final updatedFlutterIndex = updatedLines.indexWhere(
      (line) => line.trim() == 'flutter:' && !line.startsWith(' '),
    );
    if (updatedFlutterIndex == -1) return content;

    var assetsIndex = -1;
    for (var i = updatedFlutterIndex + 1; i < updatedLines.length; i++) {
      final line = updatedLines[i];
      if (line.isNotEmpty && !line.startsWith(' ')) break;
      if (line.trimLeft().startsWith('assets:')) {
        assetsIndex = i;
        break;
      }
    }

    const flutterIndent = '  ';
    const assetIndent = '    ';

    if (assetsIndex == -1) {
      var insertIndex = updatedFlutterIndex + 1;
      for (var i = updatedFlutterIndex + 1; i < updatedLines.length; i++) {
        final line = updatedLines[i];
        if (line.isNotEmpty && !line.startsWith(' ')) break;
        if (line.trimLeft().startsWith('uses-material-design:')) {
          insertIndex = i + 1;
          break;
        }
      }
      updatedLines.insertAll(insertIndex, [
        '${flutterIndent}assets:',
        for (final path in assetPaths) '$assetIndent- $path',
      ]);
      return updatedLines.join('\n');
    }

    var insertAfter = assetsIndex + 1;
    final existing = <String>{};
    for (var i = assetsIndex + 1; i < updatedLines.length; i++) {
      final line = updatedLines[i];
      if (line.isNotEmpty && !line.startsWith(' ')) break;
      final trimmedLeft = line.trimLeft();
      if (trimmedLeft.isNotEmpty &&
          !trimmedLeft.startsWith('-') &&
          !trimmedLeft.startsWith('#') &&
          (line.length - trimmedLeft.length) <= 2) {
        break;
      }
      if (trimmedLeft.startsWith('-')) {
        existing.add(trimmedLeft.substring(1).trim());
        insertAfter = i + 1;
      } else if (trimmedLeft.isEmpty) {
        continue;
      } else {
        insertAfter = i + 1;
      }
    }

    final toAdd = assetPaths.where((p) => !existing.contains(p)).toList();
    if (toAdd.isEmpty) return updatedLines.join('\n');

    updatedLines.insertAll(insertAfter, [
      for (final path in toAdd) '$assetIndent- $path',
    ]);
    return updatedLines.join('\n');
  }

  static String removeAsset(String content, String assetPath) {
    final lines = content.split('\n');
    final filtered = lines.where((line) {
      final t = line.trim();
      return t != '- $assetPath' && t != '-$assetPath';
    }).toList();
    return filtered.length < lines.length ? filtered.join('\n') : content;
  }

  static String _addToSection(
    String content,
    String sectionName,
    String name,
    String version,
  ) {
    final lines = content.split('\n');
    final sectionIdx = _findSectionIndex(lines, sectionName);
    if (sectionIdx == -1) return content;
    if (_hasPackageInSection(lines, sectionIdx, name)) return content;

    final indent = _detectIndent(lines, sectionIdx);
    if (version == 'sdk:flutter') {
      lines.insert(sectionIdx + 1, '$indent$name:');
      lines.insert(sectionIdx + 2, '$indent  sdk: flutter');
      return lines.join('\n');
    }
    final formattedVersion = _formatYamlScalarVersion(version);
    lines.insert(sectionIdx + 1, '$indent$name: $formattedVersion');
    return lines.join('\n');
  }

  static String _formatYamlScalarVersion(String version) {
    final trimmed = version.trim();
    final alreadyQuoted =
        (trimmed.startsWith('"') && trimmed.endsWith('"')) ||
        (trimmed.startsWith("'") && trimmed.endsWith("'"));
    if (alreadyQuoted) return trimmed;
    if (trimmed.contains('>') ||
        trimmed.contains('<') ||
        trimmed.contains(' ')) {
      return '"$trimmed"';
    }
    return trimmed;
  }

  static int _findSectionIndex(List<String> lines, String sectionName) {
    return lines.indexWhere(
      (line) => line.trim() == '$sectionName:' && !line.startsWith(' '),
    );
  }

  static bool _hasPackageInSection(
    List<String> lines,
    int sectionIdx,
    String packageName,
  ) {
    for (var i = sectionIdx + 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.isNotEmpty && !line.startsWith(' ') && !line.startsWith('#')) {
        break;
      }
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('$packageName:') &&
          (line.length - trimmed.length) <= 4) {
        return true;
      }
    }
    return false;
  }

  static String _detectIndent(List<String> lines, int sectionIdx) {
    for (var i = sectionIdx + 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty || line.trim().startsWith('#')) continue;
      final leading = line.length - line.trimLeft().length;
      if (leading > 0) return line.substring(0, leading);
      break;
    }
    return '  ';
  }
}
