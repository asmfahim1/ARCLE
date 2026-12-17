import 'package:flavor/core/utils/logger.dart';
import 'package:flutter/foundation.dart';

/// Abstraction for reporting runtime and Flutter framework errors.
///
/// Ships with a zero-dependency [DebugErrorReporter] so apps avoid telemetry
/// lock-in until ready; replace the binding in DI to integrate Crashlytics/Sentry.
abstract interface class ErrorReporter {
  /// Records an unhandled async or platform error with optional context.
  void recordError(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    Map<String, Object?>? context,
    bool fatal = false,
  });

  /// Records a Flutter framework or widget build error.
  void recordFlutterError(FlutterErrorDetails details);

  /// Records a diagnostic breadcrumb for tracing user flows.
  void logBreadcrumb(String message, {Map<String, Object?>? data});
}

/// Default console-backed [ErrorReporter] routed through [AppLogger].
class DebugErrorReporter implements ErrorReporter {
  const DebugErrorReporter();

  @override
  void recordError(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    Map<String, Object?>? context,
    bool fatal = false,
  }) {
    final prefix = fatal ? '[FATAL] ' : '';
    final ctx = context == null || context.isEmpty ? '' : ' context=$context';
    AppLogger.error(
      '$prefix${reason ?? 'Unhandled error'}$ctx',
      error: error,
      stackTrace: stackTrace,
      tag: 'ErrorReporter',
    );
  }

  @override
  void recordFlutterError(FlutterErrorDetails details) {
    FlutterError.presentError(details);
    AppLogger.error(
      'FlutterError: ${details.exceptionAsString()}',
      error: details.exception,
      stackTrace: details.stack,
      tag: 'ErrorReporter',
    );
  }

  @override
  void logBreadcrumb(String message, {Map<String, Object?>? data}) {
    AppLogger.debug(message, tag: 'Breadcrumb', data: data);
  }
}
