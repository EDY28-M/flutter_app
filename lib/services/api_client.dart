import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

/// Cliente HTTP reutilizable con timeout y refresh token automático.
class ApiClient {
  ApiClient._();

  static final _http = http.Client();
  static const _storage = FlutterSecureStorage();
  static const _timeout = Duration(seconds: 15);
  static const _keyAccessToken = 'access_token';
  static const _keyRefreshToken = 'refresh_token';

  static String? _accessToken;
  static String? _refreshToken;
  static Future<bool>? _refreshFuture;

  /// Invoked when token refresh fails after a 401 so auth state can sign out.
  static VoidCallback? onSessionExpired;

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

  static Future<void> _loadTokens() async {
    _accessToken ??= await _storage.read(key: _keyAccessToken);
    _refreshToken ??= await _storage.read(key: _keyRefreshToken);
  }

  /// Refreshes the access token using the stored refresh token.
  ///
  /// Concurrent callers coalesce onto a single in-flight request. Only expires
  /// the local session when the server explicitly rejects the refresh token
  /// with HTTP 401/403 (or when no refresh token is stored); transient network
  /// or 5xx errors return `false` without signing the user out.
  static Future<bool> refreshAccessToken() => _refreshAccessToken();

  static Future<bool> _refreshAccessToken() {
    final inFlight = _refreshFuture;
    if (inFlight != null) return inFlight;
    final future = _doRefreshAccessToken().whenComplete(() {
      _refreshFuture = null;
    });
    _refreshFuture = future;
    return future;
  }

  static Map<String, String> _baseHeaders({String? bearerToken}) {
    return <String, String>{
      'Content-Type': 'application/json',
      if (AppConfig.useNgrok) ...{
        'ngrok-skip-browser-warning': '69420',
        'User-Agent': 'FastGo-App/1.0',
      },
      if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
    };
  }

  static Future<bool> _doRefreshAccessToken() async {
    await _loadTokens();
    final refresh = _refreshToken;
    if (refresh == null || refresh.isEmpty) {
      await _expireSession();
      return false;
    }

    try {
      final response = await _http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/auth/refresh'),
            headers: _baseHeaders(),
            body: jsonEncode({'refresh_token': refresh}),
          )
          .timeout(_timeout);

      if (response.statusCode == 401 || response.statusCode == 403) {
        await _expireSession();
        return false;
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final data = decoded['data'] as Map<String, dynamic>? ?? decoded;
          final access = data['access_token'] as String?;
          final newRefresh = data['refresh_token'] as String?;
          if (access != null && access.isNotEmpty) {
            _accessToken = access;
            _refreshToken = newRefresh ?? refresh;
            await _storage.write(key: _keyAccessToken, value: access);
            if (newRefresh != null) {
              await _storage.write(key: _keyRefreshToken, value: newRefresh);
            }
            return true;
          }
        }
      }
    } catch (_) {
      // Preserve the local session on transient network, timeout, or parse errors.
    }
    return false;
  }

  static Future<void> _expireSession() async {
    clearTokens();
    try {
      await _storage.delete(key: _keyAccessToken);
      await _storage.delete(key: _keyRefreshToken);
    } catch (_) {}
    onSessionExpired?.call();
  }

  static Future<http.Response> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
  }) async {
    await _loadTokens();
    final uri = Uri.parse('${AppConfig.apiBaseUrl}$path');
    final encodedBody = body != null ? jsonEncode(body) : null;
    final usedToken = useAuth ? _accessToken : null;

    Future<http.Response> execute(String? token) {
      final headers = _baseHeaders(bearerToken: useAuth ? token : null);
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
      } else if (await _refreshAccessToken()) {
        response = await execute(_accessToken);
      }
    }

    return response;
  }

  /// Sends a GET request with optional bearer auth and 401 token refresh retry.
  static Future<http.Response> get(String path, {bool useAuth = false}) =>
      _send('GET', path, useAuth: useAuth);

  /// Sends a POST request with optional bearer auth and 401 token refresh retry.
  static Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
  }) => _send('POST', path, body: body, useAuth: useAuth);

  /// Sends a PATCH request with optional bearer auth and 401 token refresh retry.
  static Future<http.Response> patch(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
  }) => _send('PATCH', path, body: body, useAuth: useAuth);

  /// Sends a DELETE request with optional body, bearer auth, and 401 token refresh retry.
  static Future<http.Response> delete(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
  }) => _send('DELETE', path, body: body, useAuth: useAuth);

  static void setTokens(String? access, String? refresh) {
    _accessToken = access;
    _refreshToken = refresh;
  }

  static void clearTokens() {
    _accessToken = null;
    _refreshToken = null;
  }
}
