import 'dart:async';

import 'package:flavor/core/services/secure_storage_service.dart';
import 'package:flavor/core/services/session_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'SessionManager stores tokens securely and emits expiry on clearSession',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = SecureStorageService();
      await storage.init();
      final sessionManager = SessionManager(storage);
      addTearDown(sessionManager.dispose);

      await sessionManager.saveSession(
        accessToken: 'access-123',
        refreshToken: 'refresh-456',
        userId: 'u-1',
      );

      expect(await sessionManager.getToken(), 'access-123');
      expect(await sessionManager.getRefreshToken(), 'refresh-456');
      expect(sessionManager.isAuthenticated, isTrue);

      final expired = Completer<void>();
      final sub = sessionManager.onSessionExpired.listen((_) {
        if (!expired.isCompleted) expired.complete();
      });
      addTearDown(sub.cancel);

      await sessionManager.clearSession(expired: true);
      await expired.future;

      expect(await sessionManager.getToken(), isNull);
      expect(sessionManager.isAuthenticated, isFalse);
    },
  );
}
