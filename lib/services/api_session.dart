import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// One authenticated identity: its tokens (persisted in secure storage under
/// its own keys), its refresh endpoint, and HTTP helpers that attach the
/// bearer token and transparently refresh it on 401.
///
/// app_backend issues and refreshes both sessions; the login response's
/// `user.role` says which one a sign-in opens. The [customer] session talks
/// to app_backend and the [rider] session to BackendAdminweb's rider portal,
/// which accepts the rider-scoped tokens app_backend signs.
class ApiSession {
  ApiSession({
    required String Function() baseUrl,
    required String Function() refreshUrl,
    required String accessTokenKey,
    required String refreshTokenKey,
  }) : _baseUrl = baseUrl,
       _refreshUrl = refreshUrl,
       _keyAccessToken = accessTokenKey,
       _keyRefreshToken = refreshTokenKey;

  /// Customer session against app_backend (`/api` prefix).
  static final ApiSession customer = ApiSession(
    baseUrl: () => AppConfig.apiBaseUrl,
    refreshUrl: _appBackendRefreshUrl,
    accessTokenKey: 'access_token',
    refreshTokenKey: 'refresh_token',
  );

  /// Rider session against BackendAdminweb's rider portal (no global
  /// prefix); its rider-scoped tokens still rotate on app_backend.
  static final ApiSession rider = ApiSession(
    baseUrl: () => AppConfig.adminApiBaseUrl,
    refreshUrl: _appBackendRefreshUrl,
    accessTokenKey: 'rider_access_token',
    refreshTokenKey: 'rider_refresh_token',
  );

  /// The identity the visible app runs as: the rider console takes over the
  /// whole UI while a rider is signed in, so shared services (e.g. street
  /// routing on app_backend, which accepts both tokens) use that session.
  static ApiSession get active => rider.hasAccessToken ? rider : customer;

  static String _appBackendRefreshUrl() =>
      '${AppConfig.apiBaseUrl}/api/auth/refresh';

  /// Shared encrypted storage across customer and rider sessions.
  ///
  /// Uses `first_unlock` on iOS Keychain so sessions survive app updates and
  /// remain readable after unlock, and `encryptedSharedPreferences` on Android
  /// so sessions survive APK upgrades with the same signing key.
  static const FlutterSecureStorage secureStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock,
    ),
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
  );

  static final http.Client _http = http.Client();
  static const Duration _timeout = Duration(seconds: 15);

  final String Function() _baseUrl;
  final String Function() _refreshUrl;
  final String _keyAccessToken;
  final String _keyRefreshToken;

  String? _accessToken;
  String? _refreshToken;
  bool _loaded = false;
  Future<bool>? _refreshFuture;

  /// Invoked when the refresh token is rejected so auth state can sign out.
  VoidCallback? onSessionExpired;

  String get baseUrl => _baseUrl();

  /// Whether an access token is held in memory. Call [restore] first after a
  /// cold start; it is `false` until stored tokens have been loaded.
  bool get hasAccessToken => (_accessToken ?? '').isNotEmpty;

  /// Current access token, loading it from secure storage when needed.
  Future<String?> get accessToken async {
    await restore();
    return _accessToken;
  }

  /// Loads persisted tokens once. Returns whether an access token exists.
  Future<bool> restore() async {
    if (!_loaded) {
      _accessToken ??= await secureStorage.read(key: _keyAccessToken);
      _refreshToken ??= await secureStorage.read(key: _keyRefreshToken);
      _loaded = true;
    }
    return hasAccessToken;
  }

  /// Persists a freshly issued token pair (login or refresh).
  Future<void> saveTokens(String access, String? refresh) async {
    _accessToken = access;
    _refreshToken = refresh ?? _refreshToken;
    _loaded = true;
    await secureStorage.write(key: _keyAccessToken, value: access);
    if (refresh != null) {
      await secureStorage.write(key: _keyRefreshToken, value: refresh);
    }
  }

  /// Forgets the tokens in memory and in secure storage.
  Future<void> clear() async {
    _accessToken = null;
    _refreshToken = null;
    _loaded = true;
    try {
      await secureStorage.delete(key: _keyAccessToken);
      await secureStorage.delete(key: _keyRefreshToken);
    } catch (_) {}
  }

  /// Refreshes the access token using the stored refresh token.
  ///
  /// Concurrent callers coalesce onto a single in-flight request. Only expires
  /// the local session when the server explicitly rejects the refresh token
  /// with HTTP 401/403 (or when no refresh token is stored); transient network
  /// or 5xx errors return `false` without signing the user out.
  Future<bool> refreshAccessToken() {
    final inFlight = _refreshFuture;
    if (inFlight != null) return inFlight;
    final future = _doRefreshAccessToken().whenComplete(() {
      _refreshFuture = null;
    });
    _refreshFuture = future;
    return future;
  }

  static Map<String, String> _headers({String? bearerToken}) {
    return <String, String>{
      'Content-Type': 'application/json',
      if (AppConfig.useNgrok) ...{
        'ngrok-skip-browser-warning': '69420',
        'User-Agent': 'FastGo-App/1.0',
      },
      if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
    };
  }

  Future<bool> _doRefreshAccessToken() async {
    await restore();
    final refresh = _refreshToken;
    if (refresh == null || refresh.isEmpty) {
      await _expire();
      return false;
    }

    try {
      final response = await _http
          .post(
            Uri.parse(_refreshUrl()),
            headers: _headers(),
            body: jsonEncode({'refresh_token': refresh}),
          )
          .timeout(_timeout);

      if (response.statusCode == 401 || response.statusCode == 403) {
        await _expire();
        return false;
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final data = decoded['data'] as Map<String, dynamic>? ?? decoded;
          final access = data['access_token'] as String?;
          if (access != null && access.isNotEmpty) {
            await saveTokens(access, data['refresh_token'] as String?);
            return true;
          }
        }
      }
    } catch (_) {
      // Preserve the local session on transient network, timeout, or parse errors.
    }
    return false;
  }

  Future<void> _expire() async {
    await clear();
    onSessionExpired?.call();
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
    String? baseUrl,
  }) async {
    if (useAuth) await restore();
    final uri = Uri.parse('${baseUrl ?? this.baseUrl}$path');
    final encodedBody = body != null ? jsonEncode(body) : null;
    final usedToken = useAuth ? _accessToken : null;

    Future<http.Response> execute(String? token) {
      final headers = _headers(bearerToken: useAuth ? token : null);
      switch (method) {
        case 'GET':
          return _http.get(uri, headers: headers).timeout(_timeout);
        case 'POST':
          return _http
              .post(uri, headers: headers, body: encodedBody)
              .timeout(_timeout);
        case 'PATCH':
          return _http
              .patch(uri, headers: headers, body: encodedBody)
              .timeout(_timeout);
        case 'DELETE':
          return _http
              .delete(uri, headers: headers, body: encodedBody)
              .timeout(_timeout);
        default:
          throw UnsupportedError('Unsupported HTTP method: $method');
      }
    }

    var response = await execute(usedToken);

    if (response.statusCode == 401 && useAuth) {
      // Another concurrent request may have already rotated the token.
      if (_accessToken != null && _accessToken != usedToken) {
        response = await execute(_accessToken);
      } else if (await refreshAccessToken()) {
        response = await execute(_accessToken);
      }
    }

    return response;
  }

  /// GET against [baseUrl] (or this session's backend) with optional auth.
  Future<http.Response> get(
    String path, {
    bool useAuth = false,
    String? baseUrl,
  }) => _send('GET', path, useAuth: useAuth, baseUrl: baseUrl);

  /// POST against [baseUrl] (or this session's backend) with optional auth.
  Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
    String? baseUrl,
  }) => _send('POST', path, body: body, useAuth: useAuth, baseUrl: baseUrl);

  /// PATCH against [baseUrl] (or this session's backend) with optional auth.
  Future<http.Response> patch(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
    String? baseUrl,
  }) => _send('PATCH', path, body: body, useAuth: useAuth, baseUrl: baseUrl);

  /// DELETE against [baseUrl] (or this session's backend) with optional auth.
  Future<http.Response> delete(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
    String? baseUrl,
  }) => _send('DELETE', path, body: body, useAuth: useAuth, baseUrl: baseUrl);

  /// Safely extracts a human-readable error message from a NestJS/JSON body,
  /// handling `message` as either `String` or `List` (validation errors).
  static String extractErrorMessage(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final message = decoded['message'];
        if (message is String && message.trim().isNotEmpty) {
          return message.trim();
        }
        if (message is List) {
          final joined = message
              .where((e) => e != null && '$e'.trim().isNotEmpty)
              .map((e) => '$e'.trim())
              .join('\n');
          if (joined.isNotEmpty) return joined;
        }
        final error = decoded['error'];
        if (error is String && error.trim().isNotEmpty) {
          return error.trim();
        }
      }
    } catch (_) {}
    return fallback;
  }
}
