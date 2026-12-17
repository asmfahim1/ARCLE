import 'dart:io';

import 'process_runner.dart';
import 'pubspec_editor.dart';

/// Normalizes and sorts Dart `import` directives (including multi-line
/// `show`/`hide`/`as`/conditional imports) and converts relative imports
/// targeting `lib/` into `package:<packageName>/...` imports.
class DartImportNormalizer {
  const DartImportNormalizer._();

  static final RegExp _uriInConditional = RegExp(
    r'''(if\s*\([^)]+\)\s*)(['"])([^'"]+)\2''',
  );

  /// Normalizes imports inside [content] for a file at [relativeFilePath]
  /// (POSIX path relative to the project root, e.g. `lib/app/app.dart` or
  /// `test/widget_test.dart`).
  static String normalizeContent(
    String content, {
    required String relativeFilePath,
    required String packageName,
    Directory? projectDir,
  }) {
    final usesCrlf = content.contains('\r\n');
    final normalizedInput = content.replaceAll('\r\n', '\n');
    final lines = normalizedInput.split('\n');

    final parsed = _extractImportBlocks(lines);
    if (parsed.directives.isEmpty) return content;

    final rewritten = <_ImportDirective>[];
    for (final directive in parsed.directives) {
      rewritten.add(
        _rewriteDirective(
          directive,
          relativeFilePath: relativeFilePath.replaceAll('\\', '/'),
          packageName: packageName,
          projectDir: projectDir,
        ),
      );
    }

    // Deduplicate identical import directives while preserving any attached comments.
    final unique = <String, _ImportDirective>{};
    for (final item in rewritten) {
      unique.putIfAbsent(item.key, () => item);
    }

    final sorted = unique.values.toList()..sort(_compareDirectives);
    final replacement = <String>[];
    String? previousGroup;
    for (final item in sorted) {
      final group = _importGroup(item.primaryUri);
      if (previousGroup != null && group != previousGroup) {
        replacement.add('');
      }
      replacement.addAll(item.leadingComments);
      replacement.addAll(item.statementLines);
      previousGroup = group;
    }

    final updatedLines = <String>[...lines];
    updatedLines.replaceRange(
      parsed.startIndex,
      parsed.endIndex + 1,
      replacement,
    );
    final joined = updatedLines.join('\n');
    return usesCrlf ? joined.replaceAll('\n', '\r\n') : joined;
  }

  /// Normalizes imports inside [content] while preserving an inline [marker]
  /// comment (such as `// arcle:feature_imports`) directly below the last import.
  static String normalizeContentWithMarker(
    String content, {
    required Directory projectDir,
    required String relativeFilePath,
    String marker = '// arcle:feature_imports',
  }) {
    final pubspec = File(
      '${projectDir.path}${Platform.pathSeparator}pubspec.yaml',
    );
    if (!pubspec.existsSync()) return content;
    final packageName = PubspecEditor.readValue(
      pubspec.readAsStringSync(),
      'name',
    );
    if (packageName == null || packageName.isEmpty) return content;

    final hadMarker = content.contains(marker);
    final withoutMarker = content
        .replaceFirst('\n$marker', '')
        .replaceFirst(marker, '');
    final normalized = normalizeContent(
      withoutMarker,
      relativeFilePath: relativeFilePath,
      packageName: packageName,
      projectDir: projectDir,
    );
    if (!hadMarker) return normalized;
    final lines = normalized.split('\n');
    final lastImport = lines.lastIndexWhere(
      (l) => l.trimLeft().startsWith('import '),
    );
    if (lastImport == -1) return content;
    lines.insert(lastImport + 1, marker);
    return lines.join('\n');
  }

  /// Formats `lib` and `test` inside [targetDir] using `dart format` so
  /// generated and import-normalized files pass format gates immediately.
  static Future<void> formatProjectDir(
    ProcessRunner runner,
    Directory targetDir,
  ) async {
    final sep = Platform.pathSeparator;
    final paths = <String>[
      if (Directory('${targetDir.path}${sep}lib').existsSync()) 'lib',
      if (Directory('${targetDir.path}${sep}test').existsSync()) 'test',
    ];
    if (paths.isEmpty) return;
    try {
      await runner.run(
        'dart',
        ['format', ...paths],
        workingDirectory: targetDir.path,
        runInShell: true,
      );
    } catch (_) {
      // Formatting is best-effort when running in minimal test environments.
    }
  }

  /// Removes any `import` or `export` directive referencing `features/<snake>/`.
  static String removeFeatureDirectives(String content, String snake) {
    final pattern = RegExp(
      '''\\r?\\n?^[ \\t]*(?:import|export)\\s+['"][^'"]*features/${RegExp.escape(snake)}/[^'"]*['"][^;]*;[ \\t]*''',
      multiLine: true,
    );
    return content.replaceAll(pattern, '').replaceAll(RegExp(r'^\n+'), '');
  }

  /// Removes `features/<snake>/` imports and injectable registration calls from
  /// `lib/core/di/injection.config.dart`.
  static String removeBlocInjectionFeatureRegistrations(
    String content,
    String snake,
    String className,
  ) {
    final aliasPattern = RegExp(
      '''^[ \\t]*import\\s+['"][^'"]*features/${RegExp.escape(snake)}/[^'"]*['"]\\s+as\\s+(_i\\d+)\\s*;''',
      multiLine: true,
    );
    final aliases = aliasPattern
        .allMatches(content)
        .map((m) => m.group(1)!)
        .toSet();

    var updated = removeFeatureDirectives(content, snake);

    final escapedClass = RegExp.escape(className);
    final classAlternation =
        '(?:Get)?$escapedClass(?:LocalSource|RemoteSource|RemoteDataSource|RepositoryImpl|Repository|UseCase|Bloc)';
    final targets = <String>[
      for (final alias in aliases) '${RegExp.escape(alias)}\\.',
      '\\b$classAlternation\\b',
    ];
    if (targets.isNotEmpty) {
      final regPattern = RegExp(
        '(?:gh\\.)?(?:factory|lazySingleton|singleton|singletonAsync|registerFactory|registerLazySingleton|registerSingleton|registerSingletonAsync)<[^>]*?(?:${targets.join('|')})[^>]*>\\s*\\(',
      );
      updated = removeBalancedCall(updated, regPattern, consumeSemicolon: true);
    }

    return updated;
  }

  /// Removes a parenthesized call (such as `GetPage(...)` or `BlocProvider<X>(...)`)
  /// matching [startPattern] up to its balanced closing `)` and optional `,` or `;`.
  static String removeBalancedCall(
    String content,
    RegExp startPattern, {
    bool consumeSemicolon = false,
  }) {
    var updated = content;
    while (true) {
      final match = startPattern.firstMatch(updated);
      if (match == null) break;
      final openParen = updated.indexOf('(', match.start);
      if (openParen == -1) break;
      var depth = 0;
      var end = -1;
      for (var i = openParen; i < updated.length; i++) {
        final ch = updated[i];
        if (ch == '(') {
          depth++;
        } else if (ch == ')') {
          depth--;
          if (depth == 0) {
            end = i + 1;
            break;
          }
        }
      }
      if (end == -1) break;
      while (end < updated.length &&
          (updated[end] == ' ' || updated[end] == '\t')) {
        end++;
      }
      if (end < updated.length && updated[end] == ',') {
        end++;
      } else if (consumeSemicolon &&
          end < updated.length &&
          updated[end] == ';') {
        end++;
      }
      var lineStart = match.start;
      while (lineStart > 0 &&
          (updated[lineStart - 1] == ' ' || updated[lineStart - 1] == '\t')) {
        lineStart--;
      }
      if (end < updated.length && updated[end] == '\r') end++;
      if (end < updated.length && updated[end] == '\n') end++;
      updated = updated.replaceRange(lineStart, end, '');
    }
    return updated;
  }

  static _ParsedImports _extractImportBlocks(List<String> lines) {
    final directives = <_ImportDirective>[];
    var startIndex = -1;
    var endIndex = -1;
    var index = 0;
    var sawImport = false;
    var pendingComments = <String>[];

    while (index < lines.length) {
      final line = lines[index];
      final trimmed = line.trim();

      // Allow `library` / leading comments before the first import.
      if (!sawImport) {
        if (trimmed.isEmpty ||
            trimmed.startsWith('//') ||
            trimmed.startsWith('library') ||
            trimmed.startsWith('/*')) {
          if (trimmed.startsWith('//')) {
            pendingComments.add(line);
          } else {
            pendingComments.clear();
          }
          index++;
          continue;
        }
      }

      if (_startsImport(trimmed)) {
        sawImport = true;
        final directiveStart = pendingComments.isNotEmpty
            ? index - pendingComments.length
            : index;
        if (startIndex == -1) {
          startIndex = directiveStart;
        }

        final stmtLines = <String>[line];
        var j = index;
        while (!_endsStatement(stmtLines.last) && j + 1 < lines.length) {
          j++;
          stmtLines.add(lines[j]);
        }

        // Only handle standard single/multi-line imports cleanly terminated by `;`.
        if (_endsStatement(stmtLines.last)) {
          directives.add(
            _ImportDirective(
              leadingComments: List<String>.from(pendingComments),
              statementLines: stmtLines,
            ),
          );
          pendingComments.clear();
          endIndex = j;
          index = j + 1;
          continue;
        }
      }

      if (sawImport) {
        if (trimmed.isEmpty) {
          endIndex = index;
          index++;
          continue;
        }
        if (trimmed.startsWith('//')) {
          // Look ahead to check if another import follows this comment.
          var lookahead = index + 1;
          while (lookahead < lines.length &&
              (lines[lookahead].trim().isEmpty ||
                  lines[lookahead].trim().startsWith('//'))) {
            lookahead++;
          }
          if (lookahead < lines.length &&
              _startsImport(lines[lookahead].trim())) {
            pendingComments.add(line);
            index++;
            continue;
          }
        }
        break;
      }

      break;
    }

    // Trim trailing blank lines from replacement span so existing spacing below stays intact.
    while (endIndex > startIndex &&
        endIndex >= 0 &&
        lines[endIndex].trim().isEmpty) {
      endIndex--;
    }

    return _ParsedImports(
      startIndex: startIndex,
      endIndex: endIndex,
      directives: directives,
    );
  }

  static bool _startsImport(String trimmed) {
    return RegExp(r'''^import\s+['"]''').hasMatch(trimmed);
  }

  static bool _endsStatement(String line) {
    final withoutLineComment = line
        .replaceFirst(RegExp(r'//.*$'), '')
        .trimRight();
    return withoutLineComment.endsWith(';');
  }

  static _ImportDirective _rewriteDirective(
    _ImportDirective directive, {
    required String relativeFilePath,
    required String packageName,
    Directory? projectDir,
  }) {
    final full = directive.statementLines.join('\n');
    final uriMatch = RegExp(
      r'''^(\s*import\s+)(['"])([^'"]+)\2''',
    ).firstMatch(full);
    if (uriMatch == null) return directive;

    final rawUri = uriMatch.group(3)!;
    final convertedPrimary = _convertUri(
      rawUri,
      relativeFilePath: relativeFilePath,
      packageName: packageName,
      projectDir: projectDir,
    );

    var updated = full.replaceRange(
      uriMatch.start,
      uriMatch.end,
      "${uriMatch.group(1)}'$convertedPrimary'",
    );

    updated = updated.replaceAllMapped(_uriInConditional, (match) {
      final condPrefix = match.group(1)!;
      final condUri = match.group(3)!;
      final convertedCond = _convertUri(
        condUri,
        relativeFilePath: relativeFilePath,
        packageName: packageName,
        projectDir: projectDir,
      );
      return "$condPrefix'$convertedCond'";
    });

    return _ImportDirective(
      leadingComments: directive.leadingComments,
      statementLines: updated.split('\n'),
      primaryUri: convertedPrimary,
    );
  }

  static String _convertUri(
    String uri, {
    required String relativeFilePath,
    required String packageName,
    Directory? projectDir,
  }) {
    if (uri.startsWith('dart:')) return uri;
    if (uri.startsWith('package:')) {
      return _repairPackageUri(uri, packageName, projectDir);
    }

    final resolved = Uri.parse(relativeFilePath).resolve(uri).path;
    final normalized = resolved.startsWith('/')
        ? resolved.substring(1)
        : resolved;
    if (normalized.startsWith('lib/') && normalized.length > 4) {
      return 'package:$packageName/${normalized.substring(4)}';
    }
    return uri;
  }

  static String _repairPackageUri(
    String uri,
    String packageName,
    Directory? projectDir,
  ) {
    if (projectDir == null) return uri;
    final prefix = 'package:$packageName/';
    if (!uri.startsWith(prefix)) return uri;
    final packagePath = uri.substring(prefix.length);
    final sep = Platform.pathSeparator;
    final expected = File(
      '${projectDir.path}${sep}lib$sep${packagePath.replaceAll('/', sep)}',
    );
    if (expected.existsSync()) return uri;

    final libDir = Directory('${projectDir.path}${sep}lib');
    if (!libDir.existsSync()) return uri;

    final matches = <String>[];
    final suffix = '/$packagePath';
    for (final entity in libDir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final normalized = entity.path.replaceAll('\\', '/');
      if (normalized.endsWith(suffix)) {
        final marker = normalized.indexOf('/lib/');
        if (marker >= 0) matches.add(normalized.substring(marker + 5));
      }
    }
    if (matches.length != 1) return uri;
    return 'package:$packageName/${matches.single}';
  }

  static int _compareDirectives(_ImportDirective a, _ImportDirective b) {
    final groupCompare = _importGroup(
      a.primaryUri,
    ).compareTo(_importGroup(b.primaryUri));
    if (groupCompare != 0) return groupCompare;
    return a.primaryUri.compareTo(b.primaryUri);
  }

  static String _importGroup(String uri) {
    if (uri.startsWith('dart:')) return '0';
    if (uri.startsWith('package:')) return '1';
    return '2';
  }
}

class _ParsedImports {
  const _ParsedImports({
    required this.startIndex,
    required this.endIndex,
    required this.directives,
  });

  final int startIndex;
  final int endIndex;
  final List<_ImportDirective> directives;
}

class _ImportDirective {
  _ImportDirective({
    required this.leadingComments,
    required this.statementLines,
    String? primaryUri,
  }) : primaryUri = primaryUri ?? _extractPrimaryUri(statementLines.join('\n'));

  final List<String> leadingComments;
  final List<String> statementLines;
  final String primaryUri;

  String get key => statementLines.join('\n');

  static String _extractPrimaryUri(String source) {
    final match = RegExp(r'''import\s+['"]([^'"]+)['"]''').firstMatch(source);
    return match?.group(1) ?? source;
  }
}
