import 'package:flavor/core/network/api_failure.dart';

/// Pure Dart 3 algebraic result type representing either a [Success] value
/// or an [AppFailure] without external functional-programming dependencies.
///
/// Supports both exhaustive `switch (result)` pattern matching and classic
/// `.fold(onFailure, onSuccess)` callbacks:
/// ```dart
/// final result = await getUser('123');
/// switch (result) {
///   case Success(:final value):
///     showUser(value);
///   case Failure(:final failure):
///     showError(failure.message);
/// }
/// ```
sealed class Result<T> {
  const Result();

  /// Returns `true` if this is a [Success] result.
  bool get isSuccess => this is Success<T>;

  /// Returns `true` if this is a [Failure] result.
  bool get isFailure => this is Failure<T>;

  /// Transforms either outcome into a single value [R].
  R fold<R>(
    R Function(AppFailure failure) onFailure,
    R Function(T value) onSuccess,
  ) {
    return switch (this) {
      Success<T>(:final value) => onSuccess(value),
      Failure<T>(:final failure) => onFailure(failure),
    };
  }

  /// Returns the success value or `null` on failure.
  T? get valueOrNull => switch (this) {
    Success<T>(:final value) => value,
    Failure<T>() => null,
  };

  /// Returns the failure or `null` on success.
  AppFailure? get failureOrNull => switch (this) {
    Success<T>() => null,
    Failure<T>(:final failure) => failure,
  };

  /// Returns the success value or computes a fallback from [fallback].
  T getOrElse(T Function(AppFailure failure) fallback) => switch (this) {
    Success<T>(:final value) => value,
    Failure<T>(:final failure) => fallback(failure),
  };

  /// Transforms the success value while preserving failures.
  Result<R> map<R>(R Function(T value) transform) => switch (this) {
    Success<T>(:final value) => Success<R>(transform(value)),
    Failure<T>(:final failure) => Failure<R>(failure),
  };

  /// Backwards-compatible alias for [map].
  Result<R> mapSuccess<R>(R Function(T value) transform) => map(transform);

  /// Executes side effect when this result is [Success].
  Result<T> onSuccess(void Function(T value) action) {
    if (this case Success<T>(:final value)) {
      action(value);
    }
    return this;
  }

  /// Executes side effect when this result is [Failure].
  Result<T> onFailure(void Function(AppFailure failure) action) {
    if (this case Failure<T>(:final failure)) {
      action(failure);
    }
    return this;
  }
}

/// Successful result holding [value].
final class Success<T> extends Result<T> {
  const Success(this.value);

  final T value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Success<T> &&
          runtimeType == other.runtimeType &&
          other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'Success($value)';
}

/// Failed result holding [failure].
final class Failure<T> extends Result<T> {
  const Failure(this.failure);

  final AppFailure failure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Failure<T> &&
          runtimeType == other.runtimeType &&
          other.failure == failure;

  @override
  int get hashCode => failure.hashCode;

  @override
  String toString() => 'Failure($failure)';
}

/// Factory helpers for creating [Result] instances.
class Results {
  /// Creates a successful result.
  static Result<T> success<T>(T value) => Success<T>(value);

  /// Creates a failed result.
  static Result<T> failure<T>(AppFailure failure) => Failure<T>(failure);

  /// Creates a failure from a caught exception.
  static Result<T> fromException<T>(Object error, [StackTrace? stack]) =>
      Failure<T>(AppFailure.fromException(error, stack));

  /// Runs an async operation and captures exceptions as [Failure].
  static Future<Result<T>> guard<T>(Future<T> Function() operation) async {
    try {
      return Success<T>(await operation());
    } catch (e, stack) {
      return Failure<T>(AppFailure.fromException(e, stack));
    }
  }
}
