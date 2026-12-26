import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import '../core/app_navigator.dart';
import '../firebase_options.dart';
import '../screens/orders_screen.dart';
import 'api_client.dart';
import 'auth_service.dart';

typedef ApiRequestCallback =
    Future<http.Response> Function(
      String path, {
      Map<String, dynamic>? body,
      bool useAuth,
    });

/// Top-level handler invoked by Firebase Messaging in a background isolate.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    try {
      if (!kIsWeb && Platform.isAndroid) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
      } else {
        await Firebase.initializeApp();
      }
    } catch (e) {
      debugPrint('FCMService: background Firebase init skipped ($e)');
      return;
    }
  }
  debugPrint(
    'FCMService: background message received (id=${message.messageId ?? 'none'})',
  );
}

/// Manages Firebase Cloud Messaging (FCM) initialization, local foreground
/// presentation on Android, backend device token registration/cleanup, and
/// order deep-linking on notification taps.
class FCMService {
  static final FCMService instance = FCMService._internal();
  factory FCMService() => instance;
  FCMService._internal();

  static const String ordersChannelId = 'fastgo_orders';
  static const String ordersChannelName = 'Pedidos FastGo';
  static const String ordersChannelDescription =
      'Actualizaciones de tus pedidos en tiempo real';

  static const String _deviceTokensEndpoint =
      '/api/notifications/device-tokens';
  static const Duration _unregisterTimeout = Duration(seconds: 4);

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _ready = false;
  String? _lastRegisteredToken;
  String? _pendingOrderId;
  Future<void>? _initFuture;
  Future<void>? _syncInFlight;

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSub;
  StreamSubscription<String>? _onTokenRefreshSub;

  // Test hooks (kept null in production).
  ApiRequestCallback? _postOverride;
  ApiRequestCallback? _deleteOverride;
  Future<AuthorizationStatus> Function()? _requestPermissionOverride;
  Future<String?> Function()? _getApnsTokenOverride;
  Future<String?> Function()? _getTokenOverride;
  String Function()? _platformOverride;
  String Function()? _deviceNameOverride;
  void Function(String orderId)? _openOrderOverride;

  /// Whether Firebase Messaging initialized cleanly and is active.
  bool get isReady => _ready;

  /// Last FCM token successfully synced with the backend during this session.
  @visibleForTesting
  String? get lastRegisteredToken => _lastRegisteredToken;

  /// Order ID queued from a notification tap before navigation/auth was ready.
  @visibleForTesting
  String? get pendingOrderId => _pendingOrderId;

  /// Extracts a non-empty order ID from a push notification `data` payload.
  static String? extractOrderId(Map<String, dynamic> data) {
    final raw = data['order_id'] ?? data['orderId'];
    if (raw == null) return null;
    final trimmed = '$raw'.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Backward-compatible alias for [initialize].
  Future<void> init() => initialize();

  /// Initializes Firebase, local notification channels, and FCM listeners.
  ///
  /// Never throws: if `GoogleService-Info.plist` is missing on iOS or the app
  /// is running under `flutter test`/web, push notifications degrade cleanly
  /// to a disabled state.
  Future<void> initialize() {
    if (_initialized) return _initFuture ?? Future.value();
    _initialized = true;
    return _initFuture = _initialize();
  }

  Future<void> _initialize() async {
    if (kIsWeb || _isFlutterTestEnvironment()) {
      _ready = false;
      return;
    }

    if (!Platform.isAndroid && !Platform.isIOS) {
      _ready = false;
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        if (Platform.isAndroid) {
          await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
        } else {
          // On iOS, let Firebase read ios/Runner/GoogleService-Info.plist natively.
          await Firebase.initializeApp();
        }
      }
    } catch (_) {
      debugPrint(
        'FCMService: Firebase not configured for ${Platform.operatingSystem} '
        '(missing native config); push notifications disabled.',
      );
      _ready = false;
      return;
    }

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await _initializeLocalNotifications();

      if (Platform.isIOS) {
        await FirebaseMessaging.instance
            .setForegroundNotificationPresentationOptions(
              alert: true,
              badge: true,
              sound: true,
            );
      }

      _onMessageSub = FirebaseMessaging.onMessage.listen(
        _handleForegroundMessage,
      );
      _onMessageOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleNotificationOpen,
      );
      _onTokenRefreshSub = FirebaseMessaging.instance.onTokenRefresh.listen(
        (token) => unawaited(_handleTokenRefresh(token)),
      );

      final initialMessage = await FirebaseMessaging.instance
          .getInitialMessage();
      // Launch taps are queued, not opened: the splash replaces whatever route
      // is on top. [syncTokenWithBackend] opens them once the shell is up.
      if (initialMessage != null) {
        _pendingOrderId = extractOrderId(initialMessage.data);
      } else {
        final launchDetails = await _localNotifications
            .getNotificationAppLaunchDetails();
        final payload = launchDetails?.notificationResponse?.payload;
        if (launchDetails?.didNotificationLaunchApp == true &&
            payload != null &&
            payload.trim().isNotEmpty) {
          _pendingOrderId = payload.trim();
        }
      }

      _ready = true;
    } catch (e) {
      debugPrint('FCMService: initialization failed; push disabled ($e)');
      _ready = false;
    }
  }

  /// Requests push permission, fetches the device FCM token, and registers it
  /// with `POST /api/notifications/device-tokens`.
  ///
  /// Also flushes any pending order deep-link once the user is authenticated.
  Future<void> syncTokenWithBackend() {
    final inFlight = _syncInFlight;
    if (inFlight != null) return inFlight;

    final future = _doSyncTokenWithBackend().whenComplete(() {
      _syncInFlight = null;
    });
    _syncInFlight = future;
    return future;
  }

  Future<void> _doSyncTokenWithBackend() async {
    await _initFuture;
    if (!_ready) return;

    await _flushPendingNavigation();

    try {
      final status = await _requestPermission();
      if (status == AuthorizationStatus.denied) {
        return;
      }

      final platform = _currentPlatform();
      if (platform == 'ios') {
        final apnsToken = await _getApnsToken();
        if (apnsToken == null || apnsToken.isEmpty) {
          // iOS Simulator does not provide an APNs token; exit quietly.
          return;
        }
      }

      final token = await _getFcmToken();
      if (token == null || token.trim().isEmpty) {
        return;
      }

      await _registerTokenWithBackend(token.trim());
    } catch (e) {
      debugPrint('FCMService: token sync skipped ($e)');
    }
  }

  /// Deactivates the currently registered FCM token on the backend before
  /// signing out. Always clears the local token and never throws or hangs.
  Future<void> unregisterFromBackend() async {
    final token = _lastRegisteredToken;
    _lastRegisteredToken = null;
    _pendingOrderId = null;

    if (token == null || token.isEmpty) return;

    try {
      final deleteFn = _deleteOverride ?? ApiClient.delete;
      await deleteFn(
        _deviceTokensEndpoint,
        body: {'token': token},
        useAuth: true,
      ).timeout(_unregisterTimeout);
    } catch (e) {
      debugPrint('FCMService: device token unregister skipped ($e)');
    }
  }

  /// Clears locally tracked push token and any pending deep-link without
  /// issuing a network call (used when the session has already expired).
  void clearLocalToken() {
    _lastRegisteredToken = null;
    _pendingOrderId = null;
  }

  /// Triggers navigation for an order ID extracted from a notification payload.
  @visibleForTesting
  Future<void> handleOrderDeepLink(String? orderId) => _openOrder(orderId);

  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _localNotifications.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _handleLocalNotificationTap,
    );

    const channel = AndroidNotificationChannel(
      ordersChannelId,
      ordersChannelName,
      description: ordersChannelDescription,
      importance: Importance.high,
      playSound: true,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    // iOS already renders foreground alerts natively via
    // setForegroundNotificationPresentationOptions; only display a local
    // notification on Android to avoid duplicates.
    if (kIsWeb || !Platform.isAndroid) return;

    final notification = message.notification;
    final title = notification?.title;
    final body = notification?.body;
    if (title == null && body == null) return;

    final notificationId =
        (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch) &
        0x7fffffff;
    final orderId = extractOrderId(message.data);

    try {
      await _localNotifications.show(
        id: notificationId,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            ordersChannelId,
            ordersChannelName,
            channelDescription: ordersChannelDescription,
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        payload: orderId,
      );
    } catch (e) {
      debugPrint('FCMService: failed to show local notification ($e)');
    }
  }

  void _handleLocalNotificationTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.trim().isEmpty) return;
    unawaited(_openOrder(payload));
  }

  Future<void> _handleNotificationOpen(RemoteMessage message) async {
    final orderId = extractOrderId(message.data);
    await _openOrder(orderId);
  }

  Future<void> _handleTokenRefresh(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return;

    try {
      final accessToken = await AuthService.accessToken;
      if (accessToken == null || accessToken.isEmpty) return;
      await _registerTokenWithBackend(trimmed);
    } catch (e) {
      debugPrint('FCMService: token refresh sync skipped ($e)');
    }
  }

  Future<void> _registerTokenWithBackend(String token) async {
    final postFn = _postOverride ?? ApiClient.post;
    final response = await postFn(
      _deviceTokensEndpoint,
      body: {
        'token': token,
        'platform': _currentPlatform(),
        'device_name': _currentDeviceName(),
      },
      useAuth: true,
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      _lastRegisteredToken = token;
    } else {
      debugPrint(
        'FCMService: backend rejected device token registration '
        '(status=${response.statusCode})',
      );
    }
  }

  Future<void> _openOrder(String? orderId) async {
    final normalized = orderId?.trim();
    if (normalized == null || normalized.isEmpty) return;

    if (_openOrderOverride != null) {
      _pendingOrderId = null;
      _openOrderOverride!(normalized);
      return;
    }

    final navigator = appNavigatorKey.currentState;
    final loggedIn = await AuthService.isLoggedIn;
    if (navigator == null || !loggedIn) {
      _pendingOrderId = normalized;
      return;
    }

    _pendingOrderId = null;
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => OrderDetailScreen(orderId: normalized),
      ),
    );
  }

  Future<void> _flushPendingNavigation() async {
    final pending = _pendingOrderId;
    if (pending == null || pending.isEmpty) return;

    if (_openOrderOverride != null) {
      _pendingOrderId = null;
      _openOrderOverride!(pending);
      return;
    }

    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;

    _pendingOrderId = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      appNavigatorKey.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => OrderDetailScreen(orderId: pending),
        ),
      );
    });
  }

  Future<AuthorizationStatus> _requestPermission() async {
    final override = _requestPermissionOverride;
    if (override != null) return override();

    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return settings.authorizationStatus;
  }

  Future<String?> _getApnsToken() async {
    final override = _getApnsTokenOverride;
    if (override != null) return override();
    return FirebaseMessaging.instance.getAPNSToken();
  }

  Future<String?> _getFcmToken() async {
    final override = _getTokenOverride;
    if (override != null) return override();
    return FirebaseMessaging.instance.getToken();
  }

  String _currentPlatform() {
    final override = _platformOverride;
    if (override != null) return override();
    return Platform.isIOS ? 'ios' : 'android';
  }

  String _currentDeviceName() {
    final override = _deviceNameOverride;
    if (override != null) return override();
    return Platform.operatingSystem;
  }

  bool _isFlutterTestEnvironment() {
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  /// Configures injectable hooks for deterministic unit tests.
  @visibleForTesting
  void configureForTesting({
    bool ready = false,
    bool initialized = false,
    String? lastRegisteredToken,
    String? pendingOrderId,
    ApiRequestCallback? postOverride,
    ApiRequestCallback? deleteOverride,
    Future<AuthorizationStatus> Function()? requestPermissionOverride,
    Future<String?> Function()? getApnsTokenOverride,
    Future<String?> Function()? getTokenOverride,
    String Function()? platformOverride,
    String Function()? deviceNameOverride,
    void Function(String orderId)? openOrderOverride,
  }) {
    _onMessageSub?.cancel();
    _onMessageOpenedAppSub?.cancel();
    _onTokenRefreshSub?.cancel();
    _onMessageSub = null;
    _onMessageOpenedAppSub = null;
    _onTokenRefreshSub = null;

    _ready = ready;
    _initialized = initialized;
    _lastRegisteredToken = lastRegisteredToken;
    _pendingOrderId = pendingOrderId;
    _initFuture = null;
    _syncInFlight = null;

    _postOverride = postOverride;
    _deleteOverride = deleteOverride;
    _requestPermissionOverride = requestPermissionOverride;
    _getApnsTokenOverride = getApnsTokenOverride;
    _getTokenOverride = getTokenOverride;
    _platformOverride = platformOverride;
    _deviceNameOverride = deviceNameOverride;
    _openOrderOverride = openOrderOverride;
  }

  /// Resets all state and hooks after a unit test.
  @visibleForTesting
  void resetForTesting() {
    configureForTesting();
  }
}
