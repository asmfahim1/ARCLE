import 'dart:io';

/// Validates Dart package names, feature names, and safe target paths.
class IdentifierValidator {
  const IdentifierValidator._();

  static final RegExp _dartIdentPattern = RegExp(r'^[a-z][a-z0-9_]*$');

  static const Set<String> _dartKeywords = {
    'abstract',
    'as',
    'assert',
    'async',
    'await',
    'base',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'covariant',
    'default',
    'deferred',
    'do',
    'dynamic',
    'else',
    'enum',
    'export',
    'extends',
    'extension',
    'external',
    'factory',
    'false',
    'final',
    'finally',
    'for',
    'function',
    'get',
    'hide',
    'if',
    'implements',
    'import',
    'in',
    'interface',
    'is',
    'late',
    'library',
    'mixin',
    'new',
    'null',
    'of',
    'on',
    'operator',
    'part',
    'required',
    'rethrow',
    'return',
    'sealed',
    'set',
    'show',
    'static',
    'super',
    'switch',
    'sync',
    'this',
    'throw',
    'true',
    'try',
    'type',
    'typedef',
    'var',
    'void',
    'when',
    'while',
    'with',
    'yield',
  };

  /// Returns `null` when [name] is a valid Dart package / project identifier,
  /// or an actionable error message otherwise.
  static String? validatePackageName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) {
      return 'Project name cannot be empty.';
    }
    if (name.contains('..') || name.contains('/') || name.contains('\\')) {
      return 'Project name "$name" must not contain path separators or "..".';
    }
    if (!_dartIdentPattern.hasMatch(name)) {
      return 'Invalid project name "$name". Use lowercase letters, digits, '
          'and underscores starting with a letter (e.g. my_awesome_app).';
    }
    if (_dartKeywords.contains(name)) {
      return 'Invalid project name "$name": "$name" is a reserved Dart keyword.';
    }
    return null;
  }

  /// Returns `null` when [normalizedSnake] is safe for Dart files/classes,
  /// or an actionable error message otherwise.
  static String? validateFeatureName(String raw, String normalizedSnake) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Feature name cannot be empty.';
    }
    if (trimmed.contains('..') ||
        trimmed.contains('/') ||
        trimmed.contains('\\')) {
      return 'Feature name "$trimmed" must not contain path separators or "..".';
    }
    if (normalizedSnake.isEmpty ||
        !_dartIdentPattern.hasMatch(normalizedSnake)) {
      return 'Invalid feature name "$trimmed". Start with a letter and use '
          'letters, digits, underscores, hyphens, or spaces.';
    }
    if (_dartKeywords.contains(normalizedSnake)) {
      return 'Invalid feature name "$trimmed": "$normalizedSnake" is a reserved Dart keyword.';
    }
    return null;
  }

  /// Ensures [target] resolves inside [base] (or equals [base]).
  static bool isWithinBase(Directory base, Directory target) {
    final baseNorm = _normalizeAbsolute(base.absolute.path);
    final targetNorm = _normalizeAbsolute(target.absolute.path);
    if (targetNorm == baseNorm) return true;
    return targetNorm.startsWith('$baseNorm/');
  }

  static String _normalizeAbsolute(String path) {
    var norm = Uri.file(
      path,
    ).normalizePath().toFilePath().replaceAll('\\', '/');
    while (norm.length > 1 && norm.endsWith('/')) {
      norm = norm.substring(0, norm.length - 1);
    }
    return Platform.isWindows ? norm.toLowerCase() : norm;
  }
}
