import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_session.dart';

/// Customer-app HTTP client: a static facade over [ApiSession.customer]
/// (app_backend, `/api` prefix) used by every customer service.
class ApiClient {
  ApiClient._();

  static ApiSession get _session => ApiSession.customer;

  /// Invoked when token refresh fails after a 401 so auth state can sign out.
  static VoidCallback? get onSessionExpired => _session.onSessionExpired;
  static set onSessionExpired(VoidCallback? callback) =>
      _session.onSessionExpired = callback;

  static String extractErrorMessage(String body, String fallback) =>
      ApiSession.extractErrorMessage(body, fallback);

  static Future<bool> refreshAccessToken() => _session.refreshAccessToken();

  static Future<http.Response> get(String path, {bool useAuth = false}) =>
      _session.get(path, useAuth: useAuth);

  static Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
  }) => _session.post(path, body: body, useAuth: useAuth);

  static Future<http.Response> patch(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
  }) => _session.patch(path, body: body, useAuth: useAuth);

  static Future<http.Response> delete(
    String path, {
    Map<String, dynamic>? body,
    bool useAuth = false,
  }) => _session.delete(path, body: body, useAuth: useAuth);
}
