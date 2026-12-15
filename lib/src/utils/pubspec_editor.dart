/// Centralized, idempotent `pubspec.yaml` editing helpers.
///
/// Replaces duplicated YAML line-patching helpers across `AddCommand`,
/// `DeleteCommand`, `LocalizationCommand`, `UpgradeCommand`, and
/// `ProjectGenerator`.
class PubspecEditor {
  const PubspecEditor._();

  static String? readValue(String content, String key) {
    final normalized = content.replaceAll('\r\n', '\n');
    final regex = RegExp('^$key\\s*:\\s*(.+)\$', multiLine: true);
    final match = regex.firstMatch(normalized);
    if (match == null) return null;
    var value = match.group(1)!.trim();
    value = _stripInlineComment(value);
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
    return _addToSection(content, 'dependencies', name, 'sdk:$sdk');
  }

  static String addDevDependency(String content, String name, String version) {
    return _addToSection(content, 'dev_dependencies', name, version);
  }

  static String updateSdkConstraint(String content, String constraint) {
    final eol = content.contains('\r\n') ? '\r\n' : '\n';
    final normalized = content.replaceAll('\r\n', '\n');
    final patterns = [
      RegExp(r'''sdk:\s*["']?>=?3\.\d+\.\d+\s*<?\s*\d+\.\d+\.\d+["']?'''),
      RegExp(r'''sdk:\s*["']?\^3\.\d+\.\d+["']?'''),
      RegExp(r'''sdk:\s*["']?>=3\.[0-9]+["']?'''),
    ];
    var updated = normalized;
    for (final pattern in patterns) {
      if (pattern.hasMatch(updated)) {
        updated = updated.replaceAll(pattern, 'sdk: "$constraint"');
        break;
      }
    }
    return _restoreEol(updated, eol);
  }

  static String replaceVersion(String content, String nextVersion) {
    final eol = content.contains('\r\n') ? '\r\n' : '\n';
    final normalized = content.replaceAll('\r\n', '\n');
    final pattern = RegExp(r'^version\s*:\s*.+$', multiLine: true);
    if (!pattern.hasMatch(normalized)) return content;
    final updated = normalized.replaceFirst(pattern, 'version: $nextVersion');
    return _restoreEol(updated, eol);
  }

  static String ensureAssets(String content, List<String> assetPaths) {
    final eol = content.contains('\r\n') ? '\r\n' : '\n';
    final normalized = content.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    final flutterIndex = lines.indexWhere(
      (line) => _isTopLevelSectionHeader(line, 'flutter'),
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
      (line) => _isTopLevelSectionHeader(line, 'flutter'),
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
      return _restoreEol(updatedLines.join('\n'), eol);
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
        existing.add(_stripInlineComment(trimmedLeft.substring(1).trim()));
        insertAfter = i + 1;
      } else if (trimmedLeft.isEmpty) {
        continue;
      } else {
        insertAfter = i + 1;
      }
    }

    final toAdd = assetPaths.where((p) => !existing.contains(p)).toList();
    if (toAdd.isEmpty) return content;

    updatedLines.insertAll(insertAfter, [
      for (final path in toAdd) '$assetIndent- $path',
    ]);
    return _restoreEol(updatedLines.join('\n'), eol);
  }

  static String removeAsset(String content, String assetPath) {
    final eol = content.contains('\r\n') ? '\r\n' : '\n';
    final normalized = content.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    final filtered = lines.where((line) {
      final t = line.trim();
      return t != '- $assetPath' && t != '-$assetPath';
    }).toList();
    return filtered.length < lines.length
        ? _restoreEol(filtered.join('\n'), eol)
        : content;
  }

  static String _addToSection(
    String content,
    String sectionName,
    String name,
    String version,
  ) {
    final eol = content.contains('\r\n') ? '\r\n' : '\n';
    final normalized = content.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    final sectionIdx = _findSectionIndex(lines, sectionName);
    if (sectionIdx == -1) return content;

    final inlineExpanded = _expandInlineMapSection(
      lines,
      sectionIdx,
      sectionName,
    );
    if (_hasPackageInSection(lines, sectionIdx, name)) {
      return inlineExpanded ? _restoreEol(lines.join('\n'), eol) : content;
    }

    final indent = _detectIndent(lines, sectionIdx);
    if (version.startsWith('sdk:')) {
      final sdk = version.substring(4);
      lines.insert(sectionIdx + 1, '$indent$name:');
      lines.insert(sectionIdx + 2, '$indent  sdk: $sdk');
      return _restoreEol(lines.join('\n'), eol);
    }
    final formattedVersion = _formatYamlScalarVersion(version);
    lines.insert(sectionIdx + 1, '$indent$name: $formattedVersion');
    return _restoreEol(lines.join('\n'), eol);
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
      (line) => _isTopLevelSectionHeader(line, sectionName),
    );
  }

  static bool _isTopLevelSectionHeader(String line, String sectionName) {
    if (line.startsWith(' ') || line.startsWith('\t')) return false;
    final clean = _stripInlineComment(line).trim();
    return clean == '$sectionName:' ||
        clean.startsWith('$sectionName: {') ||
        clean.startsWith('$sectionName:{');
  }

  static bool _expandInlineMapSection(
    List<String> lines,
    int sectionIdx,
    String sectionName,
  ) {
    final header = _stripInlineComment(lines[sectionIdx]).trim();
    final braceStart = header.indexOf('{');
    final braceEnd = header.lastIndexOf('}');
    if (braceStart == -1 || braceEnd <= braceStart) return false;

    final inner = header.substring(braceStart + 1, braceEnd).trim();
    lines[sectionIdx] = '$sectionName:';
    if (inner.isEmpty) return true;

    final entries = _splitTopLevelYamlEntries(inner);
    for (var i = entries.length - 1; i >= 0; i--) {
      lines.insert(sectionIdx + 1, '  ${entries[i]}');
    }
    return true;
  }

  static List<String> _splitTopLevelYamlEntries(String inner) {
    final entries = <String>[];
    var start = 0;
    var braceDepth = 0;
    var bracketDepth = 0;
    var inSingle = false;
    var inDouble = false;

    for (var i = 0; i < inner.length; i++) {
      final ch = inner[i];
      if (ch == "'" && !inDouble) {
        inSingle = !inSingle;
      } else if (ch == '"' && !inSingle) {
        inDouble = !inDouble;
      } else if (!inSingle && !inDouble) {
        if (ch == '{') {
          braceDepth++;
        } else if (ch == '}' && braceDepth > 0) {
          braceDepth--;
        } else if (ch == '[') {
          bracketDepth++;
        } else if (ch == ']' && bracketDepth > 0) {
          bracketDepth--;
        } else if (ch == ',' && braceDepth == 0 && bracketDepth == 0) {
          final part = inner.substring(start, i).trim();
          if (part.isNotEmpty) entries.add(part);
          start = i + 1;
        }
      }
    }
    final tail = inner.substring(start).trim();
    if (tail.isNotEmpty) entries.add(tail);
    return entries;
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
      if (RegExp('^${RegExp.escape(packageName)}\\s*:').hasMatch(trimmed) &&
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

  static String _stripInlineComment(String value) {
    var inSingle = false;
    var inDouble = false;
    for (var i = 0; i < value.length; i++) {
      final ch = value[i];
      if (ch == "'" && !inDouble) {
        inSingle = !inSingle;
      } else if (ch == '"' && !inSingle) {
        inDouble = !inDouble;
      } else if (ch == '#' && !inSingle && !inDouble) {
        if (i == 0 || value[i - 1] == ' ' || value[i - 1] == '\t') {
          return value.substring(0, i).trimRight();
        }
      }
    }
    return value;
  }

  static String _restoreEol(String content, String eol) {
    return eol == '\r\n' ? content.replaceAll('\n', '\r\n') : content;
  }
}
