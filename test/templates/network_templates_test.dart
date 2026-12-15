import 'package:arcle/src/state_management.dart';
import 'package:arcle/src/templates/core/api_templates.dart';
import 'package:arcle/src/templates/core/di_templates.dart';
import 'package:arcle/src/templates/core/utils_templates.dart';
import 'package:test/test.dart';

void main() {
  group('Network Templates', () {
    test(
      'httpClient template uses package:http and provides ApiHttpClient',
      () {
        final code = ApiTemplates.httpClient(StateManagement.bloc);
        expect(code, contains("import 'package:http/http.dart' as http;"));
        expect(code, contains('class ApiHttpClient'));
        expect(code, contains('class ApiResponse'));
        expect(code, contains('AbortableRequest'));
        expect(code, contains('AbortableMultipartRequest'));
        expect(code, isNot(contains("package:dio")));
      },
    );

    test('dioClient template uses package:dio', () {
      final code = ApiTemplates.dioClient(StateManagement.bloc);
      expect(code, contains("import 'package:dio/dio.dart';"));
      expect(code, contains('class DioClient'));
    });

    test(
      'utilsFailure for HTTP does not import dio and catches network exceptions',
      () {
        final code = UtilsTemplates.utilsFailure(NetworkClient.http);
        expect(code, isNot(contains("package:dio")));
        expect(code, contains('ClientException'));
        expect(code, contains('SocketException'));
        expect(code, contains('TimeoutException'));
        expect(code, contains('FormatException'));
      },
    );

    test('utilsFailure for Dio imports dio and handles DioException', () {
      final code = UtilsTemplates.utilsFailure(NetworkClient.dio);
      expect(code, contains("package:dio/dio.dart"));
      expect(code, contains('DioException'));
    });

    test(
      'apiResponse for HTTP bundles BaseResponse and ResponseHandler using ApiResponse',
      () {
        final code = ApiTemplates.apiResponse(NetworkClient.http);
        expect(code, contains('class BaseResponse<T>'));
        expect(code, contains('class ResponseHandler'));
        expect(code, contains('Future<ApiResponse> Function()'));
        expect(code, isNot(contains("package:dio")));
      },
    );

    test(
      'apiResponse for Dio uses Response<dynamic> and delegates to BaseResponse.fromJson',
      () {
        final code = ApiTemplates.apiResponse(NetworkClient.dio);
        expect(code, contains('Future<Response<dynamic>> Function()'));
        expect(code, contains("package:dio/dio.dart"));
        expect(code, contains('BaseResponse<dynamic>.fromJson'));
      },
    );

    test(
      'di template registers ApiHttpClient for http and DioClient for dio',
      () {
        final httpCode = DiTemplates.di(
          StateManagement.getx,
          NetworkClient.http,
        );
        expect(httpCode, contains('ApiHttpClient'));
        expect(httpCode, isNot(contains('DioClient')));

        final dioCode = DiTemplates.di(StateManagement.getx, NetworkClient.dio);
        expect(dioCode, contains('DioClient'));
        expect(dioCode, isNot(contains('ApiHttpClient')));
      },
    );

    test('utilsLogger template includes method in AppLogger.apiCall', () {
      final code = UtilsTemplates.utilsLogger();
      expect(code, contains('static void apiCall({'));
      expect(code, contains('String? method,'));
      expect(code, contains('** Method **'));
      expect(code, contains(r'${method.toUpperCase()}'));
      expect(code, contains('_redactUrl(url)'));
    });

    test('dioClient passes method to AppLogger.apiCall', () {
      final code = ApiTemplates.dioClient(StateManagement.bloc);
      expect(code, contains('method: options.method,'));
      expect(code, contains('method: e.requestOptions.method,'));
    });

    test('httpClient passes method to AppLogger.apiCall', () {
      final code = ApiTemplates.httpClient(StateManagement.bloc);
      expect(code, contains('method: method,'));
      expect(code, contains("method: 'POST',"));
    });

    test(
      'dioClient and httpClient wire TokenRefresher, session expiry, backoff retry, and pinning',
      () {
        for (final code in [
          ApiTemplates.dioClient(StateManagement.riverpod),
          ApiTemplates.httpClient(StateManagement.riverpod),
        ]) {
          expect(code, contains('typedef TokenRefresher'));
          expect(code, contains('typedef CertificateValidator'));
          expect(code, contains('pinnedCertificates'));
          expect(code, contains('clearSession(expired: true)'));
          expect(code, contains('_backoffDelay'));
        }
      },
    );
  });
}
