import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flavor/core/network/dio_client.dart';
import 'package:flavor/core/services/secure_storage_service.dart';
import 'package:flavor/core/services/session_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._handler);

  final ResponseBody Function(RequestOptions options) _handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return _handler(options);
  }
}

void main() {
  test('DioClient refreshes expired token on 401 and retries once', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final storage = SecureStorageService();
    await storage.init();
    final sessionManager = SessionManager(storage);
    addTearDown(sessionManager.dispose);
    await sessionManager.saveSession(
      accessToken: 'old_token',
      refreshToken: 'refresh_token_1',
    );

    var protectedCalls = 0;
    var refreshCalls = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    dio.httpClientAdapter = _StubAdapter((options) {
      if (options.path == '/auth/refresh') {
        refreshCalls++;
        return ResponseBody.fromString(
          jsonEncode({
            'access_token': 'new_token',
            'refresh_token': 'refresh_token_2',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      protectedCalls++;
      if (protectedCalls == 1) {
        return ResponseBody.fromString('{"error":"unauthorized"}', 401);
      }
      expect(options.headers['Authorization'], 'Bearer new_token');
      return ResponseBody.fromString(
        '{"ok":true}',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final dioClient = DioClient(
      sessionManager,
      null,
      '/auth/refresh',
      0,
      Duration.zero,
      null,
      const [],
      dio,
    );
    final response = await dioClient.instance.get<dynamic>('/items');

    expect(response.statusCode, 200);
    expect(refreshCalls, 1);
    expect(protectedCalls, 2);
    expect(await sessionManager.getToken(), 'new_token');
  });

  test(
    'DioClient clears session and emits expiry when refresh fails',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = SecureStorageService();
      await storage.init();
      final sessionManager = SessionManager(storage);
      addTearDown(sessionManager.dispose);
      await sessionManager.saveSession(
        accessToken: 'old_token',
        refreshToken: 'refresh_token_1',
      );

      final expired = Completer<void>();
      final sub = sessionManager.onSessionExpired.listen((_) {
        if (!expired.isCompleted) expired.complete();
      });
      addTearDown(sub.cancel);

      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _StubAdapter((options) {
        return ResponseBody.fromString('{"error":"unauthorized"}', 401);
      });

      final dioClient = DioClient(
        sessionManager,
        null,
        '/auth/refresh',
        0,
        Duration.zero,
        null,
        const [],
        dio,
      );
      await expectLater(
        dioClient.instance.get<dynamic>('/items'),
        throwsA(isA<DioException>()),
      );
      await expired.future;
      expect(await sessionManager.getToken(), isNull);
    },
  );
}
