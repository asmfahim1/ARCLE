import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Professional-grade logger with structured output and log levels.
///
/// Features:
/// - Color-coded output in debug mode
/// - Structured log format with timestamps
/// - Stack trace support for errors
/// - Production-safe (no console output in release)
///
/// Usage:
/// ```dart
/// AppLogger.info('User logged in', tag: 'AUTH');
/// AppLogger.error('API failed', error: e, stackTrace: stack);
/// ```
class AppLogger {
  static const String _defaultTag = 'APP';

  static bool _enableLogging = kDebugMode;

  /// Enable or disable logging globally
  static void setEnabled(bool enabled) => _enableLogging = enabled;

  /// Log informational messages
  static void info(String message, {String? tag}) {
    _log(LogLevel.info, message, tag: tag);
  }

  /// Log debug messages (development only)
  static void debug(String message, {String? tag, Object? data}) {
    _log(LogLevel.debug, message, tag: tag, data: data);
  }

  /// Log warning messages
  static void warning(String message, {String? tag, Object? data}) {
    _log(LogLevel.warning, message, tag: tag, data: data);
  }

  /// Log error messages with optional exception and stack trace
  static void error(
    String message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    _log(
      LogLevel.error,
      message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// Log API requests/responses
  static void network(String message, {String? tag, Object? data}) {
    _log(LogLevel.network, message, tag: tag ?? 'NETWORK', data: data);
  }

  static const Set<String> _sensitiveKeys = {
    'password',
    'token',
    'access_token',
    'refresh_token',
    'authorization',
    'secret',
    'api_key',
    'apikey',
    'otp',
    'pin',
    'cvv',
    'card_number',
  };

  static Object? _redact(Object? value) {
    if (value == null) return null;
    if (value is Map) {
      return value.map((k, v) {
        final keyStr = k.toString().toLowerCase();
        if (_sensitiveKeys.contains(keyStr) ||
            keyStr.contains('password') ||
            keyStr.contains('token') ||
            keyStr.contains('secret')) {
          return MapEntry(k, '***REDACTED***');
        }
        return MapEntry(k, _redact(v));
      });
    }
    if (value is List) {
      return value.map(_redact).toList();
    }
    if (value is String) {
      return value.replaceAll(
        RegExp(r'Bearer\s+[A-Za-z0-9._~+/-]+=*', caseSensitive: false),
        'Bearer ***REDACTED***',
      );
    }
    return value;
  }

  static String _redactUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.queryParameters.isEmpty) {
      return rawUrl;
    }
    final sanitized = <String, String>{};
    for (final entry in uri.queryParameters.entries) {
      final lower = entry.key.toLowerCase();
      final isSensitive =
          _sensitiveKeys.contains(lower) ||
          lower.contains('password') ||
          lower.contains('token') ||
          lower.contains('secret') ||
          lower.contains('key');
      sanitized[entry.key] = isSensitive ? '***REDACTED***' : entry.value;
    }
    return uri.replace(queryParameters: sanitized).toString();
  }

  /// Print the complete API exchange using only the fields useful for debugging.
  static void apiCall({
    String? method,
    required String url,
    required String endpoint,
    Object? requestBody,
    Object? responseBody,
  }) {
    if (!kDebugMode || !_enableLogging) return;
    const color = '\x1B[36m';
    const reset = '\x1B[0m';
    final safeUrl = _redactUrl(url);
    final safeRequest = _redact(requestBody);
    final safeResponse = _redact(responseBody);
    final buffer = StringBuffer()..writeln('========== API CALL ==========');
    if (method != null && method.isNotEmpty) {
      buffer.writeln('$color** Method **$reset ${method.toUpperCase()}');
    }
    buffer
      ..writeln('$color** URL **$reset $safeUrl')
      ..writeln('$color** Endpoint **$reset $endpoint')
      ..writeln('$color** Request Body **$reset $safeRequest')
      ..writeln('$color** Response Body **$reset $safeResponse')
      ..writeln('==============================');
    // ignore: avoid_print
    print(buffer.toString());
  }

  static void _log(
    LogLevel level,
    String message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
    Object? data,
  }) {
    if (!kDebugMode || !_enableLogging) return;

    final timestamp = DateTime.now().toIso8601String().substring(11, 23);
    final logTag = tag ?? _defaultTag;
    final prefix = '${level.emoji} [$timestamp] [$logTag]';
    final safeData = _redact(data);

    final buffer = StringBuffer();
    buffer.writeln('$prefix $message');

    if (safeData != null) {
      buffer.writeln('  └─ Data: $safeData');
    }

    if (error != null) {
      buffer.writeln('  └─ Error: $error');
    }

    if (stackTrace != null) {
      buffer.writeln('  └─ StackTrace:');
      final frames = stackTrace.toString().split('\n').take(5);
      for (final frame in frames) {
        buffer.writeln('       $frame');
      }
    }

    developer.log(
      buffer.toString(),
      name: logTag,
      level: level.value,
      error: error,
      stackTrace: stackTrace,
    );

    // ignore: avoid_print
    print('${level.color}${buffer.toString()}\x1B[0m');
  }
}

/// Log level constants
enum LogLevel {
  debug(500, '💬', '\x1B[37m'), // White
  info(800, 'ℹ️', '\x1B[34m'), // Blue
  warning(900, '⚠️', '\x1B[33m'), // Yellow
  error(1000, '❌', '\x1B[31m'), // Red
  network(700, '🌐', '\x1B[36m'); // Cyan

  const LogLevel(this.value, this.emoji, this.color);
  final int value;
  final String emoji;
  final String color;
}
