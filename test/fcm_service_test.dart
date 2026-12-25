import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_application/services/fcm_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  final fcm = FCMService.instance;

  setUp(() {
    fcm.resetForTesting();
  });

  tearDown(() {
    fcm.resetForTesting();
  });

  group('FCMService.extractOrderId', () {
    test('extracts snake_case order_id and trims whitespace', () {
      expect(
        FCMService.extractOrderId({'order_id': '  ord-123  '}),
        equals('ord-123'),
      );
    });

    test('falls back to camelCase orderId', () {
      expect(
        FCMService.extractOrderId({'orderId': 'ord-456'}),
        equals('ord-456'),
      );
    });

    test('converts non-string ids cleanly', () {
      expect(FCMService.extractOrderId({'order_id': 9876}), equals('9876'));
    });

    test('returns null for missing, empty, or blank values', () {
      expect(FCMService.extractOrderId({}), isNull);
      expect(FCMService.extractOrderId({'order_id': ''}), isNull);
      expect(FCMService.extractOrderId({'order_id': '   '}), isNull);
      expect(
        FCMService.extractOrderId({'type': 'order_status_changed'}),
        isNull,
      );
    });
  });

  group('FCMService uninitialized safety', () {
    test('initialize skips cleanly in flutter test environment', () async {
      await fcm.initialize();
      expect(fcm.isReady, isFalse);
    });

    test('syncTokenWithBackend is a safe no-op when not ready', () async {
      var permissionCalled = false;
      var postCalled = false;

      fcm.configureForTesting(
        ready: false,
        requestPermissionOverride: () async {
          permissionCalled = true;
          return AuthorizationStatus.authorized;
        },
        postOverride: (path, {body, useAuth = false}) async {
          postCalled = true;
          return http.Response('{"registered":true}', 201);
        },
      );

      await fcm.syncTokenWithBackend();

      expect(permissionCalled, isFalse);
      expect(postCalled, isFalse);
      expect(fcm.lastRegisteredToken, isNull);
    });

    test(
      'unregisterFromBackend is a safe no-op when no token is stored',
      () async {
        var deleteCalled = false;

        fcm.configureForTesting(
          ready: false,
          deleteOverride: (path, {body, useAuth = false}) async {
            deleteCalled = true;
            return http.Response('{"unregistered":true}', 200);
          },
        );

        await fcm.unregisterFromBackend();
        expect(deleteCalled, isFalse);
      },
    );
  });

  group('FCMService token registration and cleanup', () {
    test('registers Android device token with expected payload', () async {
      String? capturedPath;
      Map<String, dynamic>? capturedBody;
      bool? capturedUseAuth;

      fcm.configureForTesting(
        ready: true,
        initialized: true,
        platformOverride: () => 'android',
        deviceNameOverride: () => 'android',
        requestPermissionOverride: () async => AuthorizationStatus.authorized,
        getTokenOverride: () async => 'fcm-token-android-1',
        postOverride: (path, {body, useAuth = false}) async {
          capturedPath = path;
          capturedBody = body;
          capturedUseAuth = useAuth;
          return http.Response('{"registered":true}', 201);
        },
      );

      await fcm.syncTokenWithBackend();

      expect(capturedPath, equals('/api/notifications/device-tokens'));
      expect(capturedUseAuth, isTrue);
      expect(
        capturedBody,
        equals({
          'token': 'fcm-token-android-1',
          'platform': 'android',
          'device_name': 'android',
        }),
      );
      expect(fcm.lastRegisteredToken, equals('fcm-token-android-1'));
    });

    test('registers iOS device token when APNs token is available', () async {
      Map<String, dynamic>? capturedBody;

      fcm.configureForTesting(
        ready: true,
        initialized: true,
        platformOverride: () => 'ios',
        deviceNameOverride: () => 'ios',
        requestPermissionOverride: () async => AuthorizationStatus.authorized,
        getApnsTokenOverride: () async => 'apns-token-valid',
        getTokenOverride: () async => 'fcm-token-ios-1',
        postOverride: (path, {body, useAuth = false}) async {
          capturedBody = body;
          return http.Response('{"registered":true}', 201);
        },
      );

      await fcm.syncTokenWithBackend();

      expect(
        capturedBody,
        equals({
          'token': 'fcm-token-ios-1',
          'platform': 'ios',
          'device_name': 'ios',
        }),
      );
      expect(fcm.lastRegisteredToken, equals('fcm-token-ios-1'));
    });

    test(
      'skips token sync quietly on iOS simulator when APNs token is null',
      () async {
        var getTokenCalled = false;
        var postCalled = false;

        fcm.configureForTesting(
          ready: true,
          initialized: true,
          platformOverride: () => 'ios',
          requestPermissionOverride: () async => AuthorizationStatus.authorized,
          getApnsTokenOverride: () async => null,
          getTokenOverride: () async {
            getTokenCalled = true;
            return 'should-not-be-fetched';
          },
          postOverride: (path, {body, useAuth = false}) async {
            postCalled = true;
            return http.Response('{"registered":true}', 201);
          },
        );

        await fcm.syncTokenWithBackend();

        expect(getTokenCalled, isFalse);
        expect(postCalled, isFalse);
        expect(fcm.lastRegisteredToken, isNull);
      },
    );

    test('skips token sync when notification permission is denied', () async {
      var postCalled = false;

      fcm.configureForTesting(
        ready: true,
        initialized: true,
        platformOverride: () => 'android',
        requestPermissionOverride: () async => AuthorizationStatus.denied,
        getTokenOverride: () async => 'token-unused',
        postOverride: (path, {body, useAuth = false}) async {
          postCalled = true;
          return http.Response('{"registered":true}', 201);
        },
      );

      await fcm.syncTokenWithBackend();

      expect(postCalled, isFalse);
      expect(fcm.lastRegisteredToken, isNull);
    });

    test(
      'flushes pending order deep-link during syncTokenWithBackend',
      () async {
        String? openedOrderId;

        fcm.configureForTesting(
          ready: true,
          initialized: true,
          pendingOrderId: 'ord-deep-99',
          platformOverride: () => 'android',
          requestPermissionOverride: () async => AuthorizationStatus.denied,
          openOrderOverride: (orderId) => openedOrderId = orderId,
        );

        await fcm.syncTokenWithBackend();

        expect(openedOrderId, equals('ord-deep-99'));
        expect(fcm.pendingOrderId, isNull);
      },
    );

    test(
      'unregisters stored device token with DELETE body and clears local state',
      () async {
        String? capturedPath;
        Map<String, dynamic>? capturedBody;
        bool? capturedUseAuth;

        fcm.configureForTesting(
          ready: true,
          initialized: true,
          lastRegisteredToken: 'fcm-token-to-remove',
          deleteOverride: (path, {body, useAuth = false}) async {
            capturedPath = path;
            capturedBody = body;
            capturedUseAuth = useAuth;
            return http.Response('{"unregistered":true}', 200);
          },
        );

        await fcm.unregisterFromBackend();

        expect(capturedPath, equals('/api/notifications/device-tokens'));
        expect(capturedUseAuth, isTrue);
        expect(capturedBody, equals({'token': 'fcm-token-to-remove'}));
        expect(fcm.lastRegisteredToken, isNull);
      },
    );

    test(
      'unregisterFromBackend swallows errors and still clears local token',
      () async {
        fcm.configureForTesting(
          ready: true,
          initialized: true,
          lastRegisteredToken: 'fcm-token-fail',
          deleteOverride: (path, {body, useAuth = false}) async {
            throw Exception('network offline');
          },
        );

        await fcm.unregisterFromBackend();
        expect(fcm.lastRegisteredToken, isNull);
      },
    );

    test(
      'clearLocalToken clears token and pending order without network calls',
      () async {
        var deleteCalled = false;

        fcm.configureForTesting(
          ready: true,
          initialized: true,
          lastRegisteredToken: 'fcm-token-expired',
          pendingOrderId: 'ord-stale',
          deleteOverride: (path, {body, useAuth = false}) async {
            deleteCalled = true;
            return http.Response('{}', 200);
          },
        );

        fcm.clearLocalToken();
        await fcm.unregisterFromBackend();

        expect(deleteCalled, isFalse);
        expect(fcm.lastRegisteredToken, isNull);
        expect(fcm.pendingOrderId, isNull);
      },
    );
  });
}
