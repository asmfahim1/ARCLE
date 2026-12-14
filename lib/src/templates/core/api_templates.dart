import '../../state_management.dart';

class ApiTemplates {
  static String dioClient(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@lazySingleton\n'
        : '';
    final ignoreAnno = state == StateManagement.bloc ? '@ignoreParam ' : '';
    return '''
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
$injectableImport
import '../env/env_factory.dart';
import '../services/session_manager.dart';
import '../utils/logger.dart';

/// Callback used to refresh an expired access token.
typedef TokenRefresher = Future<bool> Function(String refreshToken);

/// Custom TLS certificate pinning / validation hook.
typedef CertificateValidator = bool Function(
  X509Certificate cert,
  String host,
  int port,
);

/// Production HTTP client with auth injection, single-flight 401 refresh,
/// idempotent transient retry with jittered backoff, and optional TLS pinning.
$injectableAnno
class DioClient {
  DioClient(
    this._sessionManager, [
    ${ignoreAnno}TokenRefresher? onRefreshToken,
    ${ignoreAnno}String refreshPath = '/auth/refresh',
    ${ignoreAnno}int maxRetries = 2,
    ${ignoreAnno}Duration retryBaseDelay = const Duration(milliseconds: 300),
    ${ignoreAnno}CertificateValidator? certificateValidator,
    ${ignoreAnno}List<List<int>> pinnedCertificates = const [],
    ${ignoreAnno}Dio? dio,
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
              options.headers['Authorization'] = 'Bearer \$token';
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
    options.headers['Authorization'] = 'Bearer \$token';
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
''';
  }

  static String apiResponse([NetworkClient network = NetworkClient.dio]) {
    final clientImport = network.isHttp
        ? "import 'http_client.dart';"
        : "import 'package:dio/dio.dart';";
    final responseType = network.isHttp ? 'ApiResponse' : 'Response<dynamic>';
    final catchClause = network.isHttp
        ? '''    } catch (e, stack) {
      return Results.failure(AppFailure.fromException(e, stack));
    }'''
        : '''    } on DioException catch (e) {
      return Results.failure(AppFailure.fromDioException(e));
    } catch (e, stack) {
      return Results.failure(AppFailure.fromException(e, stack));
    }''';

    return '''
$clientImport

import 'api_failure.dart';
import 'result.dart';

/// Generic base response wrapper for API responses.
///
/// Handles common response patterns:
/// ```json
/// { "success": true, "message": "OK", "data": {...} }
/// { "status": "success", "data": [...] }
/// { "result": {...} }
/// ```
///
/// This is the ONLY place that interprets a raw backend envelope shape.
/// [ResponseHandler] below consumes [BaseResponse] rather than re-parsing
/// the raw JSON itself, so response-shape detection lives in one place.
class BaseResponse<T> {
  const BaseResponse({
    required this.success,
    required this.message,
    this.data,
    this.statusCode,
    this.errors,
  });

  factory BaseResponse.fromJson(
    Map<String, dynamic> json,
    T Function(dynamic)? fromJsonT,
  ) {
    final rawSuccess = json['success'];
    final isSuccess = rawSuccess is bool
        ? rawSuccess
        : (json['status']?.toString().toLowerCase() == 'success' ||
            _asInt(json['code']) == 200);
    final rawErrors = json['errors'];
    final parsedErrors = rawErrors is Map<String, dynamic>
        ? rawErrors
        : rawErrors is Map
            ? rawErrors.map(
                (key, value) => MapEntry(key.toString(), value),
              )
            : null;
    final rawData = json['data'] ?? json['result'] ?? json['payload'];

    return BaseResponse(
      success: isSuccess,
      message: _asString(json['message']) ?? _asString(json['msg']) ?? '',
      statusCode: _asInt(json['code']) ?? _asInt(json['status_code']),
      errors: parsedErrors,
      data: (rawData != null && fromJsonT != null)
          ? fromJsonT(rawData)
          : null,
    );
  }

  /// Create a successful response
  factory BaseResponse.success(T data, {String message = 'Success'}) {
    return BaseResponse(success: true, message: message, data: data);
  }

  /// Create a failed response
  factory BaseResponse.failure(String message, {int? statusCode}) {
    return BaseResponse(success: false, message: message, statusCode: statusCode);
  }

  final bool success;
  final String message;
  final T? data;
  final int? statusCode;
  final Map<String, dynamic>? errors;
  
  /// Check if response has validation errors
  bool get hasValidationErrors => errors != null && errors!.isNotEmpty;
  
  /// Get first validation error message
  String? get firstError {
    if (errors == null || errors!.isEmpty) return null;
    final firstField = errors!.values.first;
    if (firstField is List && firstField.isNotEmpty) {
      return firstField.first.toString();
    }
    return firstField.toString();
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static String? _asString(dynamic value) {
    if (value is String) return value;
    if (value is num || value is bool) return value.toString();
    return null;
  }
}

/// Centralized response handler for API calls.
///
/// Converts a raw request into a [BaseResponse] (via [BaseResponse.fromJson])
/// and derives a [Result] from it, so no caller re-implements envelope
/// detection on its own.
///
/// Usage:
/// ```dart
/// final result = await ResponseHandler.handle(
///   request: () => apiService.get('/users'),
///   fromJson: (json) => User.fromJson(json),
/// );
///
/// result.fold(
///   (failure) => showError(failure.message),
///   (user) => showUser(user),
/// );
/// ```
class ResponseHandler {
  static bool _isSuccessStatus(int? statusCode) {
    if (statusCode == null) return false;
    return statusCode >= 200 && statusCode < 300;
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, val) => MapEntry(key.toString(), val));
    }
    return null;
  }

  static BaseResponse<dynamic> _toBaseResponse(dynamic rawData) {
    final map = _asMap(rawData);
    if (map == null) return BaseResponse<dynamic>.success(rawData);
    return BaseResponse<dynamic>.fromJson(map, (d) => d);
  }

  /// Handle a single object response
  static Future<Result<T>> handle<T>({
    required Future<$responseType> Function() request,
    required T Function(Map<String, dynamic>) fromJson,
    String? tag,
  }) async {
    try {
      final response = await request();
      if (!_isSuccessStatus(response.statusCode)) {
        return Results.failure(AppFailure.fromResponse(response));
      }
      final rawData = response.data;
      if (rawData == null) {
        return Results.failure(const ServerFailure('Empty response'));
      }

      final baseResponse = _toBaseResponse(rawData);
      if (!baseResponse.success) {
        return Results.failure(AppFailure.fromResponse(response));
      }

      final payloadMap = _asMap(baseResponse.data) ?? _asMap(rawData);
      if (payloadMap == null) {
        return Results.failure(const ServerFailure('Invalid response format'));
      }

      return Results.success(fromJson(payloadMap));
$catchClause
  }

  /// Handle a list response
  static Future<Result<List<T>>> handleList<T>({
    required Future<$responseType> Function() request,
    required T Function(Map<String, dynamic>) fromJson,
    String? tag,
  }) async {
    try {
      final response = await request();
      if (!_isSuccessStatus(response.statusCode)) {
        return Results.failure(AppFailure.fromResponse(response));
      }
      final rawData = response.data;
      if (rawData == null) {
        return Results.success([]);
      }

      List<dynamic> rawItems;
      if (rawData is List) {
        rawItems = rawData;
      } else {
        final baseResponse = _toBaseResponse(rawData);
        if (!baseResponse.success) {
          return Results.failure(AppFailure.fromResponse(response));
        }
        final payload = baseResponse.data;
        if (payload is List) {
          rawItems = payload;
        } else {
          final payloadMap = _asMap(payload);
          final nested = payloadMap?['items'] ?? payloadMap?['results'];
          rawItems = nested is List ? nested : const <dynamic>[];
        }
      }

      final items = rawItems
          .map(_asMap)
          .whereType<Map<String, dynamic>>()
          .map(fromJson)
          .toList();

      return Results.success(items);
$catchClause
  }

  /// Handle paginated response
  static Future<Result<PaginatedResponse<T>>> handlePaginated<T>({
    required Future<$responseType> Function() request,
    required T Function(Map<String, dynamic>) fromJson,
    String? tag,
  }) async {
    try {
      final response = await request();
      if (!_isSuccessStatus(response.statusCode)) {
        return Results.failure(AppFailure.fromResponse(response));
      }
      final rawData = _asMap(response.data);
      if (rawData == null) {
        return Results.success(PaginatedResponse.empty());
      }

      final baseResponse = BaseResponse<dynamic>.fromJson(rawData, (d) => d);
      if (!baseResponse.success) {
        return Results.failure(AppFailure.fromResponse(response));
      }

      return Results.success(PaginatedResponse.fromJson(rawData, fromJson));
$catchClause
  }

  /// Handle void response (no data expected)
  static Future<Result<void>> handleVoid({
    required Future<$responseType> Function() request,
    String? tag,
  }) async {
    try {
      final response = await request();
      if (!_isSuccessStatus(response.statusCode)) {
        return Results.failure(AppFailure.fromResponse(response));
      }
      final rawData = _asMap(response.data);

      if (rawData != null) {
        final baseResponse = BaseResponse<dynamic>.fromJson(rawData, (d) => d);
        if (!baseResponse.success) {
          return Results.failure(AppFailure.fromResponse(response));
        }
      }

      return Results.success(null);
$catchClause
  }
}

/// Model for paginated API responses
class PaginatedResponse<T> {
  const PaginatedResponse({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.totalItems,
    required this.hasMore,
  });

  factory PaginatedResponse.empty() => const PaginatedResponse(
    items: [],
    page: 1,
    totalPages: 1,
    totalItems: 0,
    hasMore: false,
  );

  factory PaginatedResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final data = _asMap(json['data']) ?? json;
    final rawItemsDynamic = data['items'] ?? data['results'] ?? data['data'];
    final rawItems = rawItemsDynamic is List ? rawItemsDynamic : <dynamic>[];
    final meta = _asMap(json['meta']) ?? _asMap(json['pagination']) ?? json;

    final page = _asInt(meta['page']) ?? _asInt(meta['current_page']) ?? 1;
    final totalPages =
        _asInt(meta['total_pages']) ?? _asInt(meta['last_page']) ?? 1;
    final totalItems =
        _asInt(meta['total']) ?? _asInt(meta['total_items']) ?? rawItems.length;

    return PaginatedResponse(
      items: rawItems
          .map(_asMap)
          .whereType<Map<String, dynamic>>()
          .map(fromJson)
          .toList(),
      page: page,
      totalPages: totalPages,
      totalItems: totalItems,
      hasMore: page < totalPages,
    );
  }

  final List<T> items;
  final int page;
  final int totalPages;
  final int totalItems;
  final bool hasMore;

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, val) => MapEntry(key.toString(), val));
    }
    return null;
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
''';
  }

  static String httpClient(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@lazySingleton\n'
        : '';
    final ignoreAnno = state == StateManagement.bloc ? '@ignoreParam ' : '';
    return '''
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
$injectableImport
import '../env/env_factory.dart';
import '../services/session_manager.dart';
import '../utils/logger.dart';

/// Callback used to refresh an expired access token.
typedef TokenRefresher = Future<bool> Function(String refreshToken);

/// Custom TLS certificate pinning / validation hook.
typedef CertificateValidator = bool Function(
  X509Certificate cert,
  String host,
  int port,
);

/// Lightweight, structured response object returned by HTTP operations.
class ApiResponse {
  const ApiResponse({
    required this.statusCode,
    this.data,
    this.headers = const {},
  });

  final int statusCode;
  final dynamic data;
  final Map<String, String> headers;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

/// Robust HTTP client based on package:http with auth injection, single-flight
/// 401 refresh, idempotent transient retry with backoff, and optional TLS pinning.
$injectableAnno
class ApiHttpClient {
  ApiHttpClient(
    this._sessionManager, [
    ${ignoreAnno}http.Client? client,
    ${ignoreAnno}TokenRefresher? onRefreshToken,
    ${ignoreAnno}String refreshPath = '/auth/refresh',
    ${ignoreAnno}int maxRetries = 2,
    ${ignoreAnno}Duration retryBaseDelay = const Duration(milliseconds: 300),
    ${ignoreAnno}CertificateValidator? certificateValidator,
    ${ignoreAnno}List<List<int>> pinnedCertificates = const [],
  ]) : _innerClient =
           client ??
           _buildClient(
             certificateValidator: certificateValidator,
             pinnedCertificates: pinnedCertificates,
           ),
       _onRefreshToken = onRefreshToken,
       _refreshPath = refreshPath,
       _maxRetries = maxRetries < 0 ? 0 : maxRetries,
       _retryBaseDelay = retryBaseDelay;

  final SessionManager _sessionManager;
  final http.Client _innerClient;
  final TokenRefresher? _onRefreshToken;
  final String _refreshPath;
  final int _maxRetries;
  final Duration _retryBaseDelay;
  final Random _random = Random();
  final Map<String, Completer<void>> _cancelTokens = {};
  Completer<bool>? _refreshCompleter;

  static http.Client _buildClient({
    CertificateValidator? certificateValidator,
    required List<List<int>> pinnedCertificates,
  }) {
    if (certificateValidator == null && pinnedCertificates.isEmpty) {
      return http.Client();
    }
    final ioClient = HttpClient();
    ioClient.badCertificateCallback = (cert, host, port) {
      if (pinnedCertificates.isNotEmpty &&
          !pinnedCertificates.any((pin) => _bytesEqual(cert.der, pin))) {
        return false;
      }
      if (certificateValidator != null) {
        return certificateValidator(cert, host, port);
      }
      return true;
    };
    return IOClient(ioClient);
  }

  String get baseUrl => EnvFactory.current().apiBaseUrl;

  Uri buildUri(String path, [Map<String, dynamic>? query]) {
    final base =
        baseUrl.endsWith('/')
            ? baseUrl.substring(0, baseUrl.length - 1)
            : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/\$path';
    final queryString =
        (query != null && query.isNotEmpty)
            ? query.map((k, v) => MapEntry(k, v?.toString() ?? ''))
            : null;
    return Uri.parse('\$base\$normalizedPath').replace(queryParameters: queryString);
  }

  Future<Map<String, String>> _headers([Map<String, dynamic>? customHeaders]) async {
    final headers = <String, String>{
      HttpHeaders.acceptHeader: 'application/json',
      HttpHeaders.contentTypeHeader: 'application/json',
    };
    final token = await _sessionManager.getToken();
    if (token != null && token.isNotEmpty) {
      headers[HttpHeaders.authorizationHeader] = 'Bearer \$token';
    }
    if (customHeaders != null) {
      for (final entry in customHeaders.entries) {
        if (entry.value != null) {
          headers[entry.key] = entry.value.toString();
        }
      }
    }
    return headers;
  }

  Future<ApiResponse> send({
    required String method,
    required String path,
    Map<String, dynamic>? query,
    dynamic data,
    Map<String, dynamic>? headers,
    String? cancelKey,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final uri = buildUri(path, query);
    final requestHeaders = await _headers(headers);

    Future<http.Response> execute() async {
      Completer<void>? cancelCompleter;
      if (cancelKey != null) {
        cancelCompleter = Completer<void>();
        _cancelTokens[cancelKey] = cancelCompleter;
      }

      final request = http.AbortableRequest(
        method,
        uri,
        abortTrigger: cancelCompleter?.future,
      );
      request.headers.addAll(requestHeaders);

      if (data != null) {
        if (data is String) {
          request.body = data;
        } else if (data is List || data is Map) {
          request.body = jsonEncode(data);
        } else {
          request.body = data.toString();
        }
      }

      final streamed = await _innerClient.send(request).timeout(timeout);
      return http.Response.fromStream(streamed);
    }

    try {
      var attempt = 0;
      late http.Response response;
      while (true) {
        try {
          response = await execute();
          if (_isRetryable(method, response.statusCode) &&
              attempt < _maxRetries &&
              !(_cancelTokens[cancelKey]?.isCompleted ?? false)) {
            await Future<void>.delayed(_backoffDelay(attempt));
            attempt++;
            continue;
          }
          break;
        } on TimeoutException {
          if (_isIdempotent(method) &&
              attempt < _maxRetries &&
              !(_cancelTokens[cancelKey]?.isCompleted ?? false)) {
            await Future<void>.delayed(_backoffDelay(attempt));
            attempt++;
            continue;
          }
          rethrow;
        } on SocketException {
          if (_isIdempotent(method) &&
              attempt < _maxRetries &&
              !(_cancelTokens[cancelKey]?.isCompleted ?? false)) {
            await Future<void>.delayed(_backoffDelay(attempt));
            attempt++;
            continue;
          }
          rethrow;
        }
      }

      AppLogger.apiCall(
        method: method,
        url: uri.toString(),
        endpoint: path,
        requestBody: data,
        responseBody: response.body,
      );

      if (response.statusCode == 401) {
        final refreshed = await _attemptTokenRefresh();
        if (refreshed) {
          final retryHeaders = await _headers(headers);
          requestHeaders.addAll(retryHeaders);
          response = await execute();
        } else {
          await _sessionManager.clearSession(expired: true);
        }
      }

      final parsedData = _decodeBody(response.body);
      return ApiResponse(
        statusCode: response.statusCode,
        data: parsedData,
        headers: response.headers,
      );
    } finally {
      if (cancelKey != null) {
        _cancelTokens.remove(cancelKey);
      }
    }
  }

  Future<ApiResponse> upload({
    required String path,
    required Map<String, dynamic> data,
    void Function(int sent, int total)? onProgress,
    String? cancelKey,
  }) async {
    final uri = buildUri(path);
    final requestHeaders = await _headers();

    Completer<void>? cancelCompleter;
    if (cancelKey != null) {
      cancelCompleter = Completer<void>();
      _cancelTokens[cancelKey] = cancelCompleter;
    }

    try {
      final request = http.AbortableMultipartRequest(
        'POST',
        uri,
        abortTrigger: cancelCompleter?.future,
      );
      request.headers.addAll(requestHeaders);

      final filesToUpload = <MapEntry<String, File>>[];
      for (final entry in data.entries) {
        final val = entry.value;
        if (val is File) {
          filesToUpload.add(MapEntry(entry.key, val));
        } else if (val is List<File>) {
          for (final f in val) {
            filesToUpload.add(MapEntry(entry.key, f));
          }
        } else if (val != null) {
          request.fields[entry.key] = val.toString();
        }
      }

      if (filesToUpload.isNotEmpty) {
        final lengths = <int>[];
        var totalBytes = 0;
        for (final entry in filesToUpload) {
          final len = await entry.value.length();
          lengths.add(len);
          totalBytes += len;
        }
        var sentBytes = 0;
        for (var i = 0; i < filesToUpload.length; i++) {
          final entry = filesToUpload[i];
          final file = entry.value;
          final fileLength = lengths[i];
          final stream = onProgress == null
              ? file.openRead()
              : file.openRead().transform(
                  StreamTransformer<List<int>, List<int>>.fromHandlers(
                    handleData: (chunk, sink) {
                      sentBytes += chunk.length;
                      onProgress(sentBytes, totalBytes);
                      sink.add(chunk);
                    },
                  ),
                );
          request.files.add(
            http.MultipartFile(
              entry.key,
              stream,
              fileLength,
              filename: file.path.split(Platform.pathSeparator).last,
            ),
          );
        }
      }

      final streamed = await _innerClient.send(request);
      final response = await http.Response.fromStream(streamed);

      AppLogger.apiCall(
        method: 'POST',
        url: uri.toString(),
        endpoint: path,
        requestBody: '[Multipart: \${data.keys.join(", ")}]',
        responseBody: response.body,
      );

      final parsed = _decodeBody(response.body);
      return ApiResponse(
        statusCode: response.statusCode,
        data: parsed,
        headers: response.headers,
      );
    } finally {
      if (cancelKey != null) {
        _cancelTokens.remove(cancelKey);
      }
    }
  }

  Future<ApiResponse> download({
    required String path,
    required String savePath,
    void Function(int received, int total)? onProgress,
    String? cancelKey,
  }) async {
    final uri = buildUri(path);
    final requestHeaders = await _headers();

    Completer<void>? cancelCompleter;
    if (cancelKey != null) {
      cancelCompleter = Completer<void>();
      _cancelTokens[cancelKey] = cancelCompleter;
    }

    try {
      final request = http.AbortableRequest(
        'GET',
        uri,
        abortTrigger: cancelCompleter?.future,
      );
      request.headers.addAll(requestHeaders);

      final streamed = await _innerClient.send(request);
      final total = streamed.contentLength ?? -1;
      var received = 0;

      final file = File(savePath);
      await file.parent.create(recursive: true);
      final sink = file.openWrite();

      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.flush();
      await sink.close();

      return ApiResponse(
        statusCode: streamed.statusCode,
        data: savePath,
        headers: streamed.headers,
      );
    } finally {
      if (cancelKey != null) {
        _cancelTokens.remove(cancelKey);
      }
    }
  }

  dynamic _decodeBody(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return body;
    }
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

      final refreshResponse = await _innerClient
          .post(
            buildUri(_refreshPath),
            headers: const {
              HttpHeaders.acceptHeader: 'application/json',
              HttpHeaders.contentTypeHeader: 'application/json',
            },
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 30));

      if (refreshResponse.statusCode < 200 ||
          refreshResponse.statusCode >= 300) {
        completer.complete(false);
        return false;
      }

      final raw = _decodeBody(refreshResponse.body);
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

  bool _isIdempotent(String method) {
    final upper = method.toUpperCase();
    return upper == 'GET' || upper == 'HEAD' || upper == 'OPTIONS';
  }

  bool _isRetryable(String method, int statusCode) {
    return _isIdempotent(method) &&
        (statusCode == 429 ||
            statusCode == 502 ||
            statusCode == 503 ||
            statusCode == 504);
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

  void cancelRequest(String key) {
    final completer = _cancelTokens.remove(key);
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void cancelAllRequests() {
    for (final completer in _cancelTokens.values) {
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
    _cancelTokens.clear();
  }

  http.Client get client => _innerClient;
}
''';
  }

  static String apiService(
    StateManagement state, [
    NetworkClient network = NetworkClient.dio,
  ]) {
    if (network.isHttp) {
      return _httpApiService(state);
    }
    return _dioApiService(state);
  }

  static String _httpApiService(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@lazySingleton\n'
        : '';
    return '''
$injectableImport
import 'http_client.dart';

/// Centralized API service for all HTTP operations using package:http.
$injectableAnno
class ApiService {
  ApiService(this._client);

  final ApiHttpClient _client;

  /// GET request
  Future<ApiResponse> get(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
    String? cancelKey,
  }) async {
    return _client.send(
      method: 'GET',
      path: path,
      query: query,
      headers: headers,
      cancelKey: cancelKey,
    );
  }

  /// POST request
  Future<ApiResponse> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
    String? cancelKey,
  }) async {
    return _client.send(
      method: 'POST',
      path: path,
      data: data,
      query: query,
      headers: headers,
      cancelKey: cancelKey,
    );
  }

  /// PUT request
  Future<ApiResponse> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
  }) async {
    return _client.send(
      method: 'PUT',
      path: path,
      data: data,
      query: query,
      headers: headers,
    );
  }

  /// PATCH request
  Future<ApiResponse> patch(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
  }) async {
    return _client.send(
      method: 'PATCH',
      path: path,
      data: data,
      query: query,
      headers: headers,
    );
  }

  /// DELETE request
  Future<ApiResponse> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
  }) async {
    return _client.send(
      method: 'DELETE',
      path: path,
      data: data,
      query: query,
      headers: headers,
    );
  }

  /// Upload file(s) with multipart form data
  Future<ApiResponse> upload(
    String path,
    Map<String, dynamic> data, {
    void Function(int sent, int total)? onProgress,
    String? cancelKey,
  }) async {
    return _client.upload(
      path: path,
      data: data,
      onProgress: onProgress,
      cancelKey: cancelKey,
    );
  }

  /// Download file
  Future<ApiResponse> download(
    String path,
    String savePath, {
    void Function(int received, int total)? onProgress,
    String? cancelKey,
  }) async {
    return _client.download(
      path: path,
      savePath: savePath,
      onProgress: onProgress,
      cancelKey: cancelKey,
    );
  }

  /// Cancel a specific request
  void cancel(String key) => _client.cancelRequest(key);

  /// Cancel all pending requests
  void cancelAll() => _client.cancelAllRequests();
}
''';
  }

  static String _dioApiService(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@lazySingleton\n'
        : '';
    return '''
import 'dart:io';
import 'package:dio/dio.dart';
$injectableImport
import 'dio_client.dart';

/// Centralized API service for all HTTP operations using Dio.
$injectableAnno
class ApiService {
  ApiService(this._client);

  final DioClient _client;
  
  Dio get _dio => _client.instance;

  /// GET request
  Future<Response<dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
    String? cancelKey,
  }) async {
    return _dio.get(
      path,
      queryParameters: query,
      options: Options(headers: headers),
      cancelToken: cancelKey != null ? _client.getCancelToken(cancelKey) : null,
    );
  }

  /// POST request
  Future<Response<dynamic>> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
    String? cancelKey,
  }) async {
    return _dio.post(
      path,
      data: data,
      queryParameters: query,
      options: Options(headers: headers),
      cancelToken: cancelKey != null ? _client.getCancelToken(cancelKey) : null,
    );
  }

  /// PUT request
  Future<Response<dynamic>> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
  }) async {
    return _dio.put(
      path,
      data: data,
      queryParameters: query,
      options: Options(headers: headers),
    );
  }
  
  /// PATCH request
  Future<Response<dynamic>> patch(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
  }) async {
    return _dio.patch(
      path,
      data: data,
      queryParameters: query,
      options: Options(headers: headers),
    );
  }

  /// DELETE request
  Future<Response<dynamic>> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
  }) async {
    return _dio.delete(
      path,
      data: data,
      queryParameters: query,
      options: Options(headers: headers),
    );
  }

  /// Upload file(s) with multipart form data
  Future<Response<dynamic>> upload(
    String path,
    Map<String, dynamic> data, {
    void Function(int sent, int total)? onProgress,
    String? cancelKey,
  }) async {
    final formMap = <String, dynamic>{};
    
    for (final entry in data.entries) {
      if (entry.value is File) {
        final file = entry.value as File;
        formMap[entry.key] = await MultipartFile.fromFile(
          file.path,
          filename: file.path.split(Platform.pathSeparator).last,
        );
      } else if (entry.value is List<File>) {
        formMap[entry.key] = await Future.wait(
          (entry.value as List<File>).map((file) async {
            return MultipartFile.fromFile(
              file.path,
              filename: file.path.split(Platform.pathSeparator).last,
            );
          }),
        );
      } else {
        formMap[entry.key] = entry.value;
      }
    }

    final formData = FormData.fromMap(formMap);
    
    return _dio.post(
      path,
      data: formData,
      onSendProgress: onProgress,
      cancelToken: cancelKey != null ? _client.getCancelToken(cancelKey) : null,
    );
  }
  
  /// Download file
  Future<Response<dynamic>> download(
    String path,
    String savePath, {
    void Function(int received, int total)? onProgress,
    String? cancelKey,
  }) async {
    return _dio.download(
      path,
      savePath,
      onReceiveProgress: onProgress,
      cancelToken: cancelKey != null ? _client.getCancelToken(cancelKey) : null,
    );
  }
  
  /// Cancel a specific request
  void cancel(String key) => _client.cancelRequest(key);
  
  /// Cancel all pending requests
  void cancelAll() => _client.cancelAllRequests();
}
''';
  }
}
