import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flavor/core/env/env_factory.dart';
import 'package:flavor/core/services/session_manager.dart';
import 'package:flavor/core/utils/logger.dart';

/// Callback used to refresh an expired access token.
typedef TokenRefresher = Future<bool> Function(String refreshToken);

/// Custom TLS certificate pinning / validation hook.
typedef CertificateValidator =
    bool Function(X509Certificate cert, String host, int port);

/// Production HTTP client with auth injection, single-flight 401 refresh,
/// idempotent transient retry with jittered backoff, and optional TLS pinning.

class DioClient {
  DioClient(
    this._sessionManager, [
    TokenRefresher? onRefreshToken,
    String refreshPath = '/auth/refresh',
    int maxRetries = 2,
    Duration retryBaseDelay = const Duration(milliseconds: 300),
    CertificateValidator? certificateValidator,
    List<List<int>> pinnedCertificates = const [],
    Dio? dio,
  ]) : _onRefreshToken = onRefreshToken,
       _refreshPath = refreshPath,
       _maxRetries = maxRetries < 0 ? 0 : maxRetries,
       _retryBaseDelay = retryBaseDelay {
    _dio = dio ?? Dio(_baseOptions);
    if (certificateValidator != null || pinnedCertificates.isNotEmpty) {
      _configurePinning(
        certificateValidator: certificateValidator,
        pinnedCertificates: pinnedCertificates,
      );
    }
    _addInterceptors();
  }

  final SessionManager _sessionManager;
  final TokenRefresher? _onRefreshToken;
  final String _refreshPath;
  final int _maxRetries;
  final Duration _retryBaseDelay;
  final Random _random = Random();
  late final Dio _dio;
  final Map<String, CancelToken> _cancelTokens = {};
  Completer<bool>? _refreshCompleter;

  BaseOptions get _baseOptions => BaseOptions(
    baseUrl: EnvFactory.current().apiBaseUrl,
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 30),
    sendTimeout: const Duration(seconds: 30),
    responseType: ResponseType.json,
    headers: {
      HttpHeaders.acceptHeader: 'application/json',
      HttpHeaders.contentTypeHeader: 'application/json',
    },
    validateStatus: (status) => status != null && status < 400,
  );

  void _configurePinning({
    CertificateValidator? certificateValidator,
    required List<List<int>> pinnedCertificates,
  }) {
    _dio.httpClientAdapter = IOHttpClientAdapter(
      validateCertificate: (cert, host, port) {
        if (cert == null) return false;
        if (pinnedCertificates.isNotEmpty &&
            !pinnedCertificates.any((pin) => _bytesEqual(cert.der, pin))) {
          return false;
        }
        if (certificateValidator != null) {
          return certificateValidator(cert, host, port);
        }
        return true;
      },
    );
  }

  void _addInterceptors() {
    _dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.extra['_skipAuth'] != true) {
            final token = await _sessionManager.getToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          return handler.next(options);
        },
        onResponse: (response, handler) {
          final options = response.requestOptions;
          AppLogger.apiCall(
            method: options.method,
            url: options.uri.toString(),
            endpoint: options.path,
            requestBody: options.data,
            responseBody: response.data,
          );
          return handler.next(response);
        },
        onError: (DioException e, handler) async {
          AppLogger.apiCall(
            method: e.requestOptions.method,
            url: e.requestOptions.uri.toString(),
            endpoint: e.requestOptions.path,
            requestBody: e.requestOptions.data,
            responseBody: e.response?.data,
          );

          final options = e.requestOptions;
          if (e.response?.statusCode == 401 &&
              options.extra['_skipAuth'] != true &&
              options.extra['_retried'] != true) {
            final refreshed = await _attemptTokenRefresh();
            if (refreshed) {
              try {
                final retryResponse = await _retry(options);
                return handler.resolve(retryResponse);
              } catch (_) {
                return handler.next(e);
              }
            } else {
              await _sessionManager.clearSession(expired: true);
            }
          }

          if (_shouldRetryError(e)) {
            final attempt = (options.extra['_retryCount'] as int?) ?? 0;
            if (attempt < _maxRetries) {
              await Future<void>.delayed(_backoffDelay(attempt));
              if (options.cancelToken?.isCancelled == true) {
                return handler.next(e);
              }
              try {
                options.extra['_retryCount'] = attempt + 1;
                final retryResponse = await _dio.fetch<dynamic>(options);
                return handler.resolve(retryResponse);
              } on DioException catch (retryErr) {
                return handler.next(retryErr);
              }
            }
          }

          return handler.next(e);
        },
      ),
    );
  }

  Future<bool> _attemptTokenRefresh() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    final completer = Completer<bool>();
    _refreshCompleter = completer;
    try {
      final refreshToken = await _sessionManager.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        completer.complete(false);
        return false;
      }

      if (_onRefreshToken != null) {
        final ok = await _onRefreshToken(refreshToken);
        completer.complete(ok);
        return ok;
      }

      if (_refreshPath.isEmpty) {
        completer.complete(false);
        return false;
      }

      final refreshDio = Dio(_dio.options)
        ..httpClientAdapter = _dio.httpClientAdapter;
      final response = await refreshDio.post<dynamic>(
        _refreshPath,
        data: {'refresh_token': refreshToken},
        options: Options(extra: const {'_skipAuth': true}),
      );
      final raw = response.data;
      final payload = (raw is Map<String, dynamic> && raw['data'] is Map)
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map<String, dynamic> ? raw : const <String, dynamic>{});
      final nextAccess = payload['access_token']?.toString();
      final nextRefresh = payload['refresh_token']?.toString();
      if (nextAccess == null || nextAccess.isEmpty) {
        completer.complete(false);
        return false;
      }

      await _sessionManager.updateTokens(
        accessToken: nextAccess,
        refreshToken: (nextRefresh != null && nextRefresh.isNotEmpty)
            ? nextRefresh
            : null,
      );
      completer.complete(true);
      return true;
    } catch (_) {
      completer.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  bool _shouldRetryError(DioException e) {
    if (CancelToken.isCancel(e)) return false;
    final method = e.requestOptions.method.toUpperCase();
    if (method != 'GET' && method != 'HEAD' && method != 'OPTIONS') {
      return false;
    }
    final status = e.response?.statusCode;
    if (status == 429 || status == 502 || status == 503 || status == 504) {
      return true;
    }
    return e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError;
  }

  Duration _backoffDelay(int attempt) {
    final baseMs = _retryBaseDelay.inMilliseconds;
    if (baseMs <= 0) return Duration.zero;
    final jitter = _random.nextInt((baseMs ~/ 2) + 1);
    return Duration(milliseconds: (baseMs * (1 << attempt)) + jitter);
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  Future<Response<dynamic>> _retry(RequestOptions options) async {
    final token = await _sessionManager.getToken();
    options.headers['Authorization'] = 'Bearer $token';
    options.extra['_retried'] = true;
    return _dio.fetch(options);
  }

  /// Get a cancel token for a specific request
  CancelToken getCancelToken(String key) {
    _cancelTokens[key]?.cancel();
    _cancelTokens[key] = CancelToken();
    return _cancelTokens[key]!;
  }

  /// Cancel a specific request
  void cancelRequest(String key) {
    _cancelTokens[key]?.cancel('Request cancelled by user');
    _cancelTokens.remove(key);
  }

  /// Cancel all pending requests
  void cancelAllRequests() {
    for (final token in _cancelTokens.values) {
      token.cancel('All requests cancelled');
    }
    _cancelTokens.clear();
  }

  Dio get instance => _dio;
}
